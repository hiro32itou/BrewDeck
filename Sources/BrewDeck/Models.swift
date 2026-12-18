import Foundation

struct Package: Identifiable, Hashable {
    enum Kind: String { case formula, cask }

    let kind: Kind
    let name: String
    let desc: String
    let homepage: String
    let installedVersion: String
    /// 自分で指定して入れたもの（依存で入ったものは false）。Caskは常に true。
    let onRequest: Bool
    let installedAt: Date?
    let pinned: Bool
    /// このパッケージが動作に必要としているフォーミュラ。
    let dependencies: [String]
    var outdated: Bool

    var id: String { "\(kind.rawValue):\(name)" }
    var kindLabel: String {
        switch kind {
        case .cask: return "Cask"
        case .formula: return onRequest ? tr("Formula") : tr("Dependency")
        }
    }
    var installedAtSort: Date { installedAt ?? .distantPast }
    var installedAtText: String {
        installedAt.map { L10n.formatDate($0) } ?? "—"
    }
}

struct OutdatedItem: Identifiable, Hashable {
    let kind: Package.Kind
    let name: String
    let installed: String
    let current: String
    let pinned: Bool
    var id: String { "\(kind.rawValue):\(name)" }
}

/// 検索で見つかった、インストール候補のパッケージ。
struct SearchResult: Identifiable, Hashable {
    let kind: Package.Kind
    let name: String
    var desc = ""
    var version = ""
    var installed = false
    var id: String { "\(kind.rawValue):\(name)" }
}

struct ServiceItem: Identifiable, Hashable {
    let name: String
    let status: String
    let user: String?
    var id: String { name }

    var isRunning: Bool { status == "started" || status == "scheduled" }
    var isError: Bool { status == "error" || status == "unknown" }
    var statusLabel: String {
        switch status {
        case "started": return tr("Running")
        case "scheduled": return tr("Scheduled")
        case "stopped", "none": return tr("Stopped")
        case "error": return tr("Error")
        default: return status
        }
    }
}

/// 追加のパッケージ置き場（tap）。
struct TapItem: Identifiable, Hashable {
    let name: String
    let remote: String
    let formulae: Int
    let casks: Int
    var id: String { name }
}

/// brew のJSON出力を読む。バージョンによって項目が増減するので、必要な項目だけを緩く取り出す。
enum BrewParser {
    /// 出力の先頭に案内文が混ざっても読めるよう、最初の { か [ から後ろをJSONとして扱う。
    private static func json(_ text: String) -> Any? {
        guard let start = text.firstIndex(where: { $0 == "{" || $0 == "[" }) else { return nil }
        return try? JSONSerialization.jsonObject(with: Data(text[start...].utf8))
    }

    private static func date(_ value: Any?) -> Date? {
        guard let seconds = value as? Double, seconds > 0 else { return nil }
        return Date(timeIntervalSince1970: seconds)
    }

    static func packages(_ text: String) -> [Package]? {
        guard let root = json(text) as? [String: Any] else { return nil }
        var result: [Package] = []

        for f in root["formulae"] as? [[String: Any]] ?? [] {
            guard let name = f["name"] as? String,
                  let installed = (f["installed"] as? [[String: Any]])?.last else { continue }
            let runtime = (installed["runtime_dependencies"] as? [[String: Any]] ?? [])
                .compactMap { $0["full_name"] as? String }
            result.append(Package(
                kind: .formula,
                name: name,
                desc: f["desc"] as? String ?? "",
                homepage: f["homepage"] as? String ?? "",
                installedVersion: installed["version"] as? String ?? "",
                onRequest: installed["installed_on_request"] as? Bool ?? false,
                installedAt: date(installed["time"]),
                pinned: f["pinned"] as? Bool ?? false,
                dependencies: runtime.isEmpty ? (f["dependencies"] as? [String] ?? []) : runtime,
                outdated: f["outdated"] as? Bool ?? false
            ))
        }

        for c in root["casks"] as? [[String: Any]] ?? [] {
            guard let token = c["token"] as? String else { continue }
            let formulaDeps = (c["depends_on"] as? [String: Any])?["formula"] as? [String] ?? []
            result.append(Package(
                kind: .cask,
                name: token,
                desc: c["desc"] as? String ?? "",
                homepage: c["homepage"] as? String ?? "",
                installedVersion: c["installed"] as? String ?? "",
                onRequest: true,
                installedAt: date(c["installed_time"]),
                pinned: c["pinned"] as? Bool ?? false,
                dependencies: formulaDeps,
                outdated: c["outdated"] as? Bool ?? false
            ))
        }
        return result
    }

    static func outdated(_ text: String) -> [OutdatedItem]? {
        guard let root = json(text) as? [String: Any] else { return nil }
        func items(_ key: String, _ kind: Package.Kind) -> [OutdatedItem] {
            (root[key] as? [[String: Any]] ?? []).compactMap { d in
                guard let name = d["name"] as? String else { return nil }
                let installed = (d["installed_versions"] as? [String])?.joined(separator: ", ")
                    ?? (d["installed_versions"] as? String) ?? ""
                return OutdatedItem(
                    kind: kind,
                    name: name,
                    installed: installed,
                    current: d["current_version"] as? String ?? "",
                    pinned: d["pinned"] as? Bool ?? false
                )
            }
        }
        return items("formulae", .formula) + items("casks", .cask)
    }

    static func services(_ text: String) -> [ServiceItem]? {
        guard let root = json(text) as? [[String: Any]] else { return nil }
        return root.compactMap { d in
            guard let name = d["name"] as? String else { return nil }
            return ServiceItem(name: name, status: d["status"] as? String ?? "unknown", user: d["user"] as? String)
        }
    }

    /// `brew tap-info --json --installed` の出力を読む。
    static func taps(_ text: String) -> [TapItem]? {
        guard let root = json(text) as? [[String: Any]] else { return nil }
        return root.compactMap { d in
            guard let name = d["name"] as? String else { return nil }
            return TapItem(
                name: name,
                remote: d["remote"] as? String ?? "",
                formulae: (d["formula_names"] as? [Any])?.count ?? 0,
                casks: (d["cask_tokens"] as? [Any])?.count ?? 0
            )
        }
    }

    /// `brew search` や `brew autoremove --dry-run` の、1行に1つ名前が並ぶ出力を読む。
    static func names(_ text: String) -> [String] {
        text.split(separator: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty && !$0.hasPrefix("==>") && !$0.hasPrefix("Error") && !$0.hasPrefix("Warning") }
    }

    /// `brew info --json=v2` の出力から、検索結果に添える説明・バージョン・導入済みかを取り出す。
    static func searchDetails(_ text: String) -> [String: SearchResult] {
        guard let root = json(text) as? [String: Any] else { return [:] }
        var result: [String: SearchResult] = [:]
        for f in root["formulae"] as? [[String: Any]] ?? [] {
            guard let name = f["name"] as? String else { continue }
            let item = SearchResult(
                kind: .formula,
                name: name,
                desc: f["desc"] as? String ?? "",
                version: (f["versions"] as? [String: Any])?["stable"] as? String ?? "",
                installed: !((f["installed"] as? [[String: Any]])?.isEmpty ?? true)
            )
            result[item.id] = item
        }
        for c in root["casks"] as? [[String: Any]] ?? [] {
            guard let token = c["token"] as? String else { continue }
            let item = SearchResult(
                kind: .cask,
                name: token,
                desc: c["desc"] as? String ?? "",
                version: c["version"] as? String ?? "",
                installed: c["installed"] is String
            )
            result[item.id] = item
        }
        return result
    }

    /// `brew cleanup -n` の出力から、消える対象の一覧と「約○○空く」の要約を取り出す。
    static func cleanup(_ text: String) -> (targets: [String], summary: String) {
        var targets: [String] = []
        var summary = ""
        for line in text.split(separator: "\n").map(String.init) {
            if line.hasPrefix("Would remove") {
                let target = line.split(separator: ":", maxSplits: 1).dropFirst().first.map(String.init) ?? line
                targets.append(target.trimmingCharacters(in: .whitespaces))
            } else if let range = line.range(of: "free approximately ") {
                summary = line[range.upperBound...]
                    .replacingOccurrences(of: " of disk space.", with: "")
            }
        }
        return (targets, summary)
    }
}
