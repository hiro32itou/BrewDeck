import SwiftUI

enum Pane: String, CaseIterable, Identifiable {
    case overview, packages, search, updates, services, taps, cleanup, tools
    var id: String { rawValue }

    var title: String {
        switch self {
        case .overview: return tr("Overview")
        case .packages: return tr("Packages")
        case .search: return tr("Discover")
        case .updates: return tr("Updates")
        case .services: return tr("Services")
        case .taps: return tr("Taps")
        case .cleanup: return tr("Cleanup")
        case .tools: return tr("Backup and Diagnosis")
        }
    }
    var icon: String {
        switch self {
        case .overview: return "square.grid.2x2"
        case .packages: return "shippingbox"
        case .search: return "magnifyingglass"
        case .updates: return "arrow.up.circle"
        case .services: return "gearshape.2"
        case .taps: return "tray.2"
        case .cleanup: return "trash"
        case .tools: return "stethoscope"
        }
    }
}

/// 実行中（または実行済み）の操作と、そのログ。
struct Job {
    var title: String
    var log = ""
    var running = true
    var failed = false
}

enum DoctorState {
    case idle, running, healthy, warnings
}

@MainActor
final class Store: ObservableObject {
    @Published var brewPath: String? = Brew.path
    @Published var pane: Pane? = .overview

    @Published var packages: [Package] = []
    @Published var outdated: [OutdatedItem] = []
    @Published var services: [ServiceItem] = []
    @Published var cleanupTargets: [String] = []
    @Published var cleanupSummary = ""
    /// どのパッケージからも必要とされなくなった依存フォーミュラ。
    @Published var unneeded: [String] = []
    @Published var taps: [TapItem] = []
    /// `brew doctor` の結果。
    @Published var doctorOutput = ""
    @Published var doctorState: DoctorState = .idle
    @Published var searchResults: [SearchResult] = []
    @Published var isSearching = false
    @Published var searchMessage = ""
    @Published var version = ""
    @Published var cacheBytes: Int64 = 0
    @Published var shellConfigured = true

    @Published var isLoading = false
    /// 定期（または手動）の更新チェックが動いている間は true。
    @Published var isChecking = false
    @Published var loadedOnce = false
    @Published var errorMessage: String?
    @Published var job: Job?

    init() {
        Task {
            await refresh()
            // 確認用の起動では、定期チェックを動かさない。
            guard ProcessInfo.processInfo.environment["BREWDECK_SNAPSHOT"] == nil else { return }
            // 1分ごとに、予定の時刻を過ぎていないかを見る（スリープ明けでも取りこぼさない）。
            while true {
                await schedulerTick()
                try? await Task.sleep(for: .seconds(60))
            }
        }
    }

    /// ログ画面を出さずに brew update を実行し、状態を読み直す。
    func silentUpdate() async {
        guard let brew = brewPath, !isLoading, !isChecking, job?.running != true else { return }
        isLoading = true
        _ = await Brew.run(brew, ["update"])
        isLoading = false
        await refresh()
    }

    static let shellLine = #"eval "$(/opt/homebrew/bin/brew shellenv)""#

    // MARK: 集計

    var formulae: [Package] { packages.filter { $0.kind == .formula } }
    var casks: [Package] { packages.filter { $0.kind == .cask } }
    var requested: [Package] { formulae.filter(\.onRequest) }
    var runningServices: Int { services.filter(\.isRunning).count }
    var failedServices: [ServiceItem] { services.filter(\.isError) }

    /// メニューバーのアイコンに付ける丸の色を決める。
    var menuBarStatus: MenuBarIcon.Status {
        guard brewPath != nil, loadedOnce else { return .unknown }
        let hasProblem = !outdated.isEmpty || !failedServices.isEmpty || errorMessage != nil
        return hasProblem ? .attention : .ok
    }

    func badge(for pane: Pane) -> Int {
        switch pane {
        case .updates: return outdated.count
        case .services: return failedServices.count
        default: return 0
        }
    }

    /// 指定したフォーミュラを必要としている、インストール済みのパッケージ。
    func dependents(of package: Package) -> [String] {
        guard package.kind == .formula else { return [] }
        return packages.filter { $0.dependencies.contains(package.name) }.map(\.name).sorted()
    }

    // MARK: 読み込み

    /// brewが入ったかを調べ直す。入っていれば読み込みを始める。
    func detectBrew() {
        guard brewPath == nil, let found = Brew.path else { return }
        brewPath = found
        Task { await refresh() }
    }

    func refresh() async {
        guard let brew = brewPath else { return }
        isLoading = true
        defer { isLoading = false }

        async let infoResult = Brew.run(brew, ["info", "--json=v2", "--installed"])
        async let outdatedResult = Brew.run(brew, ["outdated", "--json=v2"])
        async let servicesResult = Brew.run(brew, ["services", "list", "--json"])
        async let cleanupResult = Brew.run(brew, ["cleanup", "-n"])
        async let versionResult = Brew.run(brew, ["--version"])
        async let cacheResult = Brew.run(brew, ["--cache"])
        async let unneededResult = Brew.run(brew, ["autoremove", "--dry-run"])
        async let tapsResult = Brew.run(brew, ["tap-info", "--json", "--installed"])
        let (info, out, svc, clean, ver, cache, unused, tapInfo) = await (
            infoResult, outdatedResult, servicesResult, cleanupResult, versionResult, cacheResult, unneededResult,
            tapsResult
        )

        var problems: [String] = []
        if let parsed = BrewParser.packages(info.stdout) {
            packages = parsed
        } else {
            problems.append(tr("Could not read the package list. %@", info.stderr.trimmed))
        }
        if let parsed = BrewParser.outdated(out.stdout) {
            outdated = parsed
            let names = Set(parsed.map(\.id))
            packages = packages.map { var p = $0; p.outdated = names.contains(p.id); return p }
        } else {
            problems.append(tr("Could not read update information. %@", out.stderr.trimmed))
        }
        // サービスが1つも無いと brew はJSONではなく案内文を返すので、その場合は空として扱う。
        services = BrewParser.services(svc.stdout) ?? []
        let cleanup = BrewParser.cleanup(clean.stdout + "\n" + clean.stderr)
        cleanupTargets = cleanup.targets
        cleanupSummary = cleanup.summary
        unneeded = unused.ok ? BrewParser.names(unused.stdout) : []
        taps = BrewParser.taps(tapInfo.stdout) ?? []
        let installedIDs = Set(packages.map(\.id))
        searchResults = searchResults.map { var r = $0; r.installed = installedIDs.contains(r.id); return r }
        version = ver.stdout.split(separator: "\n").first.map(String.init)?
            .replacingOccurrences(of: "Homebrew ", with: "") ?? ""

        let cachePath = cache.stdout.trimmed
        if !cachePath.isEmpty, FileManager.default.fileExists(atPath: cachePath) {
            let du = await Brew.run("/usr/bin/du", ["-sk", cachePath])
            let kilobytes = Int64(du.stdout.split(whereSeparator: \.isWhitespace).first ?? "") ?? 0
            cacheBytes = kilobytes * 1024
        } else {
            cacheBytes = 0
        }

        shellConfigured = Self.checkShellConfigured()
        errorMessage = problems.isEmpty ? nil : problems.joined(separator: "\n")
        loadedOnce = true
        // 更新待ちの件数を、Dockのアイコンにも出す。
        NSApp?.dockTile.badgeLabel = outdated.isEmpty ? nil : "\(outdated.count)"
    }

    // MARK: 操作

    /// brewコマンドを順に実行し、ログを画面に流す。終わったら状態を読み直す。
    func perform(_ title: String, _ commands: [[String]], autoUpdate: Bool = true) async {
        guard let brew = brewPath, job?.running != true else { return }
        job = Job(title: title)
        // 更新チェックが裏で動いていたら、brew が同時に走らないよう終わるのを待つ。
        while isChecking {
            try? await Task.sleep(for: .milliseconds(300))
        }
        var failed = false
        for args in commands {
            appendLog("$ brew \(args.joined(separator: " "))\n")
            let result = await Brew.run(brew, args, autoUpdate: autoUpdate) { chunk in
                DispatchQueue.main.async {
                    MainActor.assumeIsolated { self.appendLog(chunk) }
                }
            }
            if !result.ok {
                failed = true
                appendLog("\n" + tr("Failed with exit code %ld.", Int(result.status)) + "\n")
                break
            }
            appendLog("\n")
        }
        job?.running = false
        job?.failed = failed
        await refresh()
    }

    private func appendLog(_ text: String) {
        job?.log += text
    }

    func fetchLatest() async {
        await perform(tr("Check for Updates"), [["update"]])
    }

    func upgrade(_ items: [OutdatedItem]) async {
        let formulae = items.filter { $0.kind == .formula }.map(\.name)
        let casks = items.filter { $0.kind == .cask }.map(\.name)
        var commands: [[String]] = []
        if !formulae.isEmpty { commands.append(["upgrade", "--formula"] + formulae) }
        if !casks.isEmpty { commands.append(["upgrade", "--cask"] + casks) }
        guard !commands.isEmpty else { return }
        await perform(tr("Upgrade %ld packages", items.count), commands)
    }

    func upgradeAll() async {
        await perform(tr("Upgrade All"), [["upgrade"]])
    }

    func service(_ action: String, _ item: ServiceItem) async {
        let titles = [
            "start": tr("Start %@", item.name),
            "stop": tr("Stop %@", item.name),
            "restart": tr("Restart %@", item.name),
        ]
        await perform(titles[action] ?? action, [["services", action, item.name]], autoUpdate: false)
    }

    // MARK: 検索・インストール・アンインストール

    static let searchLimit = 40

    /// 名前でフォーミュラとCaskを探し、説明とバージョンを添える。
    func search(_ rawQuery: String) async {
        // 先頭のハイフンはbrewにオプションとして解釈されるので取り除く。
        let query = String(rawQuery.trimmed.drop(while: { $0 == "-" }))
        guard let brew = brewPath, !query.isEmpty, !isSearching else { return }
        isSearching = true
        defer { isSearching = false }

        async let formulaSearch = Brew.run(brew, ["search", "--formula", query])
        async let caskSearch = Brew.run(brew, ["search", "--cask", query])
        let (f, c) = await (formulaSearch, caskSearch)
        let allFormulae = BrewParser.names(f.stdout), allCasks = BrewParser.names(c.stdout)
        let formulae = Array(allFormulae.prefix(Self.searchLimit))
        let casks = Array(allCasks.prefix(Self.searchLimit))

        var details: [String: SearchResult] = [:]
        async let formulaInfo: Brew.Result? = formulae.isEmpty
            ? nil : Brew.run(brew, ["info", "--json=v2", "--formula"] + formulae)
        async let caskInfo: Brew.Result? = casks.isEmpty
            ? nil : Brew.run(brew, ["info", "--json=v2", "--cask"] + casks)
        for info in await [formulaInfo, caskInfo] {
            if let info { details.merge(BrewParser.searchDetails(info.stdout)) { a, _ in a } }
        }

        let plain = formulae.map { SearchResult(kind: .formula, name: $0) }
            + casks.map { SearchResult(kind: .cask, name: $0) }
        let installedIDs = Set(packages.map(\.id))
        searchResults = plain.map { item in
            var result = details[item.id] ?? item
            result.installed = result.installed || installedIDs.contains(item.id)
            return result
        }

        let total = allFormulae.count + allCasks.count
        if searchResults.isEmpty {
            searchMessage = tr("No packages match “%@”.", query)
        } else if total > searchResults.count {
            searchMessage = tr("Showing %ld of %ld results. Add more words to narrow the search.", searchResults.count, total)
        } else {
            searchMessage = tr("Results found: %ld.", total)
        }
    }

    func install(_ item: SearchResult) async {
        let flag = item.kind == .cask ? "--cask" : "--formula"
        await perform(tr("Install %@", item.name), [["install", flag, item.name]])
    }

    func uninstall(_ package: Package) async {
        let flag = package.kind == .cask ? "--cask" : "--formula"
        await perform(tr("Uninstall %@", package.name), [["uninstall", flag, package.name]], autoUpdate: false)
    }

    /// Caskを、その設定やデータのファイルごと取り除く。
    func zap(_ package: Package) async {
        guard package.kind == .cask else { return }
        await perform(tr("Uninstall %@ and remove its data", package.name),
                      [["uninstall", "--zap", "--cask", package.name]], autoUpdate: false)
    }

    // MARK: バージョンの固定

    /// 固定したフォーミュラは、アップグレードの対象から外れる。
    func setPinned(_ package: Package, _ pinned: Bool) async {
        guard package.kind == .formula else { return }
        await perform(pinned ? tr("Pin %@", package.name) : tr("Unpin %@", package.name),
                      [[pinned ? "pin" : "unpin", package.name]], autoUpdate: false)
    }

    // MARK: タップ

    /// 「利用者名/リポジトリ名」の形だけを受け付ける（先頭のハイフンなど、オプションと解釈されるものを通さない）。
    static func isValidTapName(_ name: String) -> Bool {
        name.range(of: #"^[A-Za-z0-9][A-Za-z0-9_.-]*/[A-Za-z0-9][A-Za-z0-9_.-]*$"#, options: .regularExpression) != nil
    }

    static func isValidTapURL(_ url: String) -> Bool {
        url.isEmpty || ["https://", "ssh://", "git@"].contains { url.hasPrefix($0) }
    }

    func addTap(_ name: String, url: String) async {
        guard Self.isValidTapName(name), Self.isValidTapURL(url) else { return }
        await perform(tr("Add tap %@", name), [["tap", name] + (url.isEmpty ? [] : [url])])
    }

    func removeTap(_ tap: TapItem) async {
        await perform(tr("Remove tap %@", tap.name), [["untap", tap.name]], autoUpdate: false)
    }

    // MARK: Brewfile

    /// 入っているパッケージの一覧を、Brewfileとして書き出す。
    func exportBrewfile(to url: URL) async {
        await perform(tr("Export Brewfile"), [["bundle", "dump", "--force", "--file=\(url.path)"]], autoUpdate: false)
    }

    /// Brewfileに書かれたもののうち、まだ入っていないものを入れる（入っているものは更新しない）。
    func installBrewfile(from url: URL) async {
        await perform(tr("Install from Brewfile"), [["bundle", "install", "--no-upgrade", "--file=\(url.path)"]])
    }

    // MARK: 診断

    func runDoctor() async {
        guard let brew = brewPath, doctorState != .running, job?.running != true else { return }
        doctorState = .running
        while isChecking {
            try? await Task.sleep(for: .milliseconds(300))
        }
        let result = await Brew.run(brew, ["doctor"])
        doctorOutput = (result.stdout + "\n" + result.stderr).trimmed
        // brew doctor は、指摘が1つでもあると失敗の終了コードを返す。
        doctorState = result.ok ? .healthy : .warnings
    }

    func autoremove() async {
        await perform(tr("Remove Unused Dependencies"), [["autoremove"]], autoUpdate: false)
    }

    func cleanup() async {
        await perform(tr("Run Cleanup"), [["cleanup"]], autoUpdate: false)
    }

    // MARK: シェル設定

    /// ターミナルで brew が使える設定になっているかを、よくある設定場所から判断する。
    static func checkShellConfigured() -> Bool {
        let home = FileManager.default.homeDirectoryForCurrentUser
        for name in [".zprofile", ".zshrc", ".zshenv"] {
            if let text = try? String(contentsOf: home.appendingPathComponent(name), encoding: .utf8),
               text.contains("brew shellenv") || text.contains("/opt/homebrew/bin") {
                return true
            }
        }
        var systemFiles = ["/etc/paths"]
        if let extra = try? FileManager.default.contentsOfDirectory(atPath: "/etc/paths.d") {
            systemFiles += extra.map { "/etc/paths.d/\($0)" }
        }
        return systemFiles.contains { path in
            (try? String(contentsOfFile: path, encoding: .utf8))?.contains("/opt/homebrew/bin") ?? false
        }
    }

    /// ~/.zprofile の末尾に brew shellenv の1行を足す。
    func addShellConfig() {
        let url = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".zprofile")
        let existing = (try? String(contentsOf: url, encoding: .utf8)) ?? ""
        let separator = existing.isEmpty || existing.hasSuffix("\n") ? "" : "\n"
        let updated = existing + separator + "\n# Homebrew\n" + Self.shellLine + "\n"
        do {
            try updated.write(to: url, atomically: true, encoding: .utf8)
            shellConfigured = true
        } catch {
            errorMessage = tr("Could not write to ~/.zprofile: %@", error.localizedDescription)
        }
    }
}

extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}

func formatBytes(_ bytes: Int64) -> String {
    ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
}
