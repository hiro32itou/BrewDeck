import AppKit
import SwiftUI

/// 定期の更新チェックに関する設定の保存先。
enum UpdateKey {
    static let enabled = "updateCheckEnabled"
    static let kind = "updateScheduleKind"        // daily / weekly / monthly
    static let weekday = "updateScheduleWeekday"  // 1 = 日曜 … 7 = 土曜
    static let day = "updateScheduleDay"          // 1 … 31
    static let minutes = "updateScheduleMinutes"  // 0時からの分
    static let action = "updateAction"            // check / upgrade
    static let notify = "updateNotify"            // false ならアイコンの表示だけで知らせる
    static let lastRun = "updateLastRun"
    static let lastSummary = "updateLastSummary"

    /// 既定値：有効、毎日0時、アップグレードはしない、通知する。
    static func registerDefaults() {
        UserDefaults.standard.register(defaults: [
            enabled: true, kind: "daily", weekday: 2, day: 1, minutes: 0, action: "check", notify: true,
        ])
    }
}

/// 「毎日／毎週○曜日／毎月○日 の ○時○分」という予定。
struct UpdateSchedule {
    var kind: String
    var weekday: Int
    var day: Int
    var minutes: Int

    static var current: UpdateSchedule {
        let defaults = UserDefaults.standard
        return UpdateSchedule(
            kind: defaults.string(forKey: UpdateKey.kind) ?? "daily",
            weekday: defaults.integer(forKey: UpdateKey.weekday),
            day: defaults.integer(forKey: UpdateKey.day),
            minutes: defaults.integer(forKey: UpdateKey.minutes)
        )
    }

    private func matches(_ date: Date, _ calendar: Calendar) -> Bool {
        switch kind {
        case "weekly":
            return calendar.component(.weekday, from: date) == weekday
        case "monthly":
            // 31日のない月などは、その月の末日に実行する。
            let lastDay = calendar.range(of: .day, in: .month, for: date)?.count ?? 31
            return calendar.component(.day, from: date) == min(max(day, 1), lastDay)
        default:
            return true
        }
    }

    /// 指定した日の、予定の時刻。
    private func fireDate(on date: Date, _ calendar: Calendar) -> Date? {
        calendar.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: date)
    }

    /// now 以前で、いちばん最近の予定時刻。
    func mostRecent(atOrBefore now: Date, calendar: Calendar = .current) -> Date? {
        for offset in 0...62 {
            guard let date = calendar.date(byAdding: .day, value: -offset, to: now),
                  matches(date, calendar), let fire = fireDate(on: date, calendar), fire <= now else { continue }
            return fire
        }
        return nil
    }

    /// now より後で、いちばん近い予定時刻。
    func next(after now: Date, calendar: Calendar = .current) -> Date? {
        for offset in 0...62 {
            guard let date = calendar.date(byAdding: .day, value: offset, to: now),
                  matches(date, calendar), let fire = fireDate(on: date, calendar), fire > now else { continue }
            return fire
        }
        return nil
    }
}

// MARK: - チェックの実行

extension Store {
    /// 予定の時刻を過ぎていて、まだ実行していなければチェックを走らせる。
    /// 予定の時刻にMacがスリープ中・アプリが終了中だった場合も、次に動いたときにここで拾う。
    func schedulerTick() async {
        let defaults = UserDefaults.standard
        guard defaults.bool(forKey: UpdateKey.enabled), brewPath != nil else { return }
        let last = defaults.double(forKey: UpdateKey.lastRun)
        if last == 0 {
            // 初回は基準の時刻だけ記録し、次の予定時刻から始める。
            defaults.set(Date().timeIntervalSince1970, forKey: UpdateKey.lastRun)
            return
        }
        guard let due = UpdateSchedule.current.mostRecent(atOrBefore: Date()),
              Date(timeIntervalSince1970: last) < due else { return }
        await runUpdateCheck(upgrade: defaults.string(forKey: UpdateKey.action) == "upgrade")
    }

    /// brew update で最新情報を取り、更新があれば通知する。upgrade が true ならフォーミュラをアップグレードする。
    func runUpdateCheck(upgrade: Bool) async {
        guard let brew = brewPath, !isChecking, job?.running != true else { return }
        isChecking = true
        defer { isChecking = false }
        let defaults = UserDefaults.standard
        defaults.set(Date().timeIntervalSince1970, forKey: UpdateKey.lastRun)

        let versionBefore = version
        let update = await Brew.run(brew, ["update"])
        await refresh()
        guard update.ok else {
            defaults.set(tr("The update check failed."), forKey: UpdateKey.lastSummary)
            return
        }

        var lines: [String] = []
        if !versionBefore.isEmpty, !version.isEmpty, versionBefore != version {
            lines.append(tr("Homebrew was updated from %@ to %@.", versionBefore, version))
        }

        if upgrade {
            // 無人で動くので、管理者パスワードを求めることがあるCaskは対象にしない。
            let targets = outdated.filter { $0.kind == .formula && !$0.pinned }.map(\.name)
            if !targets.isEmpty {
                let result = await Brew.run(brew, ["upgrade", "--formula"] + targets)
                await refresh()
                let remaining = Set(outdated.filter { $0.kind == .formula }.map(\.name))
                let done = targets.filter { !remaining.contains($0) }
                if !done.isEmpty {
                    lines.append(tr("Upgraded %ld packages: %@", done.count, Self.nameList(done)))
                }
                if !result.ok {
                    lines.append(tr("Some upgrades failed. Open BrewDeck to try again."))
                }
            }
        }

        if !outdated.isEmpty {
            lines.append(tr("Updates available for %ld packages: %@",
                            outdated.count, Self.nameList(outdated.map(\.name))))
        }

        if lines.isEmpty {
            defaults.set(tr("No updates found."), forKey: UpdateKey.lastSummary)
        } else {
            // 通知を切っている場合は、メニューバーとDockのアイコンの表示だけで知らせる。
            if defaults.bool(forKey: UpdateKey.notify) {
                Notifier.shared.send(title: tr("Homebrew Updates"), body: lines.joined(separator: "\n")) { [weak self] in
                    self?.pane = .updates
                }
            }
            defaults.set(lines.joined(separator: " "), forKey: UpdateKey.lastSummary)
        }
    }

    /// 名前を並べる。多いときは先頭の数件だけにする。
    private static func nameList(_ names: [String], limit: Int = 6) -> String {
        let head = names.prefix(limit).joined(separator: tr(", "))
        return names.count > limit ? tr("%@ and %ld more", head, names.count - limit) : head
    }
}

// MARK: - 通知

/// 更新の知らせを、BrewDeck自身のバナーとして画面の右上に出す。
/// macOSの通知は、このアプリからは受け付けられないことがあるので使わない。
@MainActor
final class Notifier {
    static let shared = Notifier()
    /// バナーを表示しておく秒数。
    static let duration: TimeInterval = 10

    /// メインウインドウを開く処理。SwiftUI側（メニューバーの項目）から渡される。
    var openMainWindow: (() -> Void)?

    private var panel: NSPanel?
    private var dismissTask: Task<Void, Never>?

    func send(title: String, body: String, onClick: @escaping () -> Void = {}) {
        dismiss()

        let view = BannerView(title: title, message: body, onOpen: { [weak self] in
            self?.dismiss()
            self?.showMainWindow()
            onClick()
        }, onClose: { [weak self] in
            self?.dismiss()
        })
        let hosting = NSHostingView(rootView: view)
        let size = hosting.fittingSize

        // 操作中のアプリからキーボードの入力先を奪わないパネルにする。
        let panel = NSPanel(contentRect: NSRect(origin: .zero, size: size),
                            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.contentView = hosting
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .statusBar
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]

        if let area = (NSScreen.main ?? NSScreen.screens.first)?.visibleFrame {
            panel.setFrameOrigin(NSPoint(x: area.maxX - size.width - 16, y: area.maxY - size.height - 12))
        }
        panel.alphaValue = 0
        panel.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.2
            panel.animator().alphaValue = 1
        }
        self.panel = panel

        dismissTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(Self.duration * 1_000_000_000))
            guard !Task.isCancelled else { return }
            self?.dismiss()
        }
    }

    func dismiss() {
        dismissTask?.cancel()
        dismissTask = nil
        panel?.orderOut(nil)
        panel = nil
    }

    /// 確認用：いま出ているバナーを画像にする。
    func snapshotImage() -> NSBitmapImageRep? {
        guard let view = panel?.contentView,
              let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return nil }
        view.cacheDisplay(in: view.bounds, to: rep)
        return rep
    }

    private func showMainWindow() {
        if let openMainWindow {
            openMainWindow()
        } else {
            NSApp.windows.first { $0.canBecomeMain }?.makeKeyAndOrderFront(nil)
        }
        NSApp.activate(ignoringOtherApps: true)
    }
}

/// バナーの見た目。全体をクリックするとBrewDeckが開き、右上の×で閉じる。
struct BannerView: View {
    let title: String
    let message: String
    let onOpen: () -> Void
    let onClose: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 36, height: 36)
            VStack(alignment: .leading, spacing: 2) {
                Text("BrewDeck")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(title)
                    .font(.headline)
                Text(message)
                    .font(.callout)
                    .lineLimit(5)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .padding(4)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(tr("Close"))
        }
        .padding(12)
        .frame(width: 360, alignment: .leading)
        .background(Color(nsColor: .windowBackgroundColor), in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Color.primary.opacity(0.12)))
        .contentShape(RoundedRectangle(cornerRadius: 14))
        .onTapGesture(perform: onOpen)
    }
}

// MARK: - メニューバーのアイコン

enum MenuBarIcon {
    enum Status {
        /// まだ分からない（読み込み中、Homebrew未導入）。丸は付けない。
        case unknown
        /// 更新もエラーもない。緑の丸。
        case ok
        /// 更新待ちがある、またはエラーがある。赤の丸。
        case attention
    }

    /// 箱のアイコンの右上に、状態を示す小さな丸を付ける。
    static func image(_ status: Status) -> NSImage {
        // この大きさの記号は 19×20pt。メニューバーの高さ（22pt）に上下1ptずつの余白で収まる。
        // これより大きくすると、メニューバーで上下が切れる。
        let configuration = NSImage.SymbolConfiguration(pointSize: 15, weight: .regular)
        guard let symbol = NSImage(systemSymbolName: "shippingbox", accessibilityDescription: "BrewDeck")?
            .withSymbolConfiguration(configuration) else { return NSImage() }

        let canvas = NSSize(width: symbol.size.width + 3, height: 22)
        let box = NSRect(x: 0, y: (canvas.height - symbol.size.height) / 2,
                         width: symbol.size.width, height: symbol.size.height)

        let image = NSImage(size: canvas, flipped: false) { _ in
            symbol.draw(in: box)
            guard status != .unknown else { return true }
            // 色つきの画像はメニューバーの明暗に自動では合わないので、文字色で塗り直す。
            NSColor.labelColor.set()
            box.fill(using: .sourceAtop)
            // 丸は箱の右上の角に重ねる。
            (status == .ok ? NSColor.systemGreen : NSColor.systemRed).setFill()
            NSBezierPath(ovalIn: NSRect(x: canvas.width - 7.5, y: canvas.height - 8, width: 7, height: 7)).fill()
            return true
        }
        // 丸がないときは単色のままにして、明暗の切り替えをmacOSに任せる。
        image.isTemplate = status == .unknown
        return image
    }
}

// MARK: - 設定画面の項目

struct UpdateSettingsSection: View {
    @EnvironmentObject var store: Store
    @AppStorage(UpdateKey.enabled) private var enabled = true
    @AppStorage(UpdateKey.kind) private var kind = "daily"
    @AppStorage(UpdateKey.weekday) private var weekday = 2
    @AppStorage(UpdateKey.day) private var day = 1
    @AppStorage(UpdateKey.minutes) private var minutes = 0
    @AppStorage(UpdateKey.action) private var action = "check"
    @AppStorage(UpdateKey.notify) private var notify = true
    @AppStorage(UpdateKey.lastRun) private var lastRun = 0.0
    @AppStorage(UpdateKey.lastSummary) private var lastSummary = ""

    private var locale: Locale { Language.current.locale }

    private var weekdayNames: [String] {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = locale
        return calendar.weekdaySymbols
    }

    private var time: Binding<Date> {
        Binding(
            get: {
                Calendar.current.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: Date()) ?? Date()
            },
            set: {
                let parts = Calendar.current.dateComponents([.hour, .minute], from: $0)
                minutes = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
            }
        )
    }

    private func format(_ date: Date) -> String {
        date.formatted(Date.FormatStyle(date: .abbreviated, time: .shortened).locale(locale))
    }

    /// 予定を変えた直後に「過去の予定が未実行」と見なして走り出さないよう、基準の時刻を今にする。
    private func resetBaseline() {
        lastRun = Date().timeIntervalSince1970
    }

    var body: some View {
        Section(tr("Update Check")) {
            Toggle(tr("Check for updates on a schedule"), isOn: $enabled)
                .onChange(of: enabled) { _, isOn in
                    if isOn {
                        resetBaseline()
                    }
                }

            if enabled {
                Picker(tr("Frequency"), selection: $kind) {
                    Text(tr("Every Day")).tag("daily")
                    Text(tr("Every Week")).tag("weekly")
                    Text(tr("Every Month")).tag("monthly")
                }
                if kind == "weekly" {
                    Picker(tr("Day of Week"), selection: $weekday) {
                        ForEach(Array(weekdayNames.enumerated()), id: \.offset) { index, name in
                            Text(name).tag(index + 1)
                        }
                    }
                }
                if kind == "monthly" {
                    Picker(tr("Day of Month"), selection: $day) {
                        ForEach(1...31, id: \.self) { Text(tr("Day %ld", $0)).tag($0) }
                    }
                    if day > 28 {
                        Text(tr("In months with fewer days, the check runs on the last day of the month."))
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                }
                DatePicker(tr("Time"), selection: time, displayedComponents: .hourAndMinute)
                    .environment(\.locale, locale)
                Picker(tr("When updates are found"), selection: $action) {
                    Text(tr("Check Only")).tag("check")
                    Text(tr("Upgrade Automatically")).tag("upgrade")
                }
                Toggle(tr("Show a banner on screen"), isOn: $notify)
                    .onChange(of: notify) { _, isOn in
                        if !isOn { Notifier.shared.dismiss() }
                    }
                if notify {
                    HStack {
                        Text(tr("The banner appears at the top right of the screen for 10 seconds. Click it to open BrewDeck."))
                            .font(.callout)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button(tr("Show Test Banner")) {
                            Notifier.shared.send(title: tr("Homebrew Updates"), body: tr("This is a test banner.")) {
                                store.pane = .updates
                            }
                        }
                    }
                } else {
                    Text(tr("With the banner off, updates are shown only by the red dot on the menu bar icon and the badge on the Dock icon."))
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }

                if let next = UpdateSchedule(kind: kind, weekday: weekday, day: day, minutes: minutes).next(after: Date()) {
                    Text(tr("Next check: %@", format(next)))
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            }

            if !lastSummary.isEmpty, lastRun > 0 {
                Text(tr("Last check: %@", format(Date(timeIntervalSince1970: lastRun))) + "\n" + lastSummary)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
            }

            HStack {
                Button(store.isChecking ? tr("Checking…") : tr("Check Now")) {
                    Task { await store.runUpdateCheck(upgrade: false) }
                }
                .disabled(store.isChecking || store.brewPath == nil)
                if store.isChecking { ProgressView().controlSize(.small) }
            }

            Text(tr("The check runs while BrewDeck is open; turn on “Keep running after the window is closed” to have it run in the background. If the Mac is asleep or BrewDeck is closed at the scheduled time, the check runs the next time BrewDeck is running. Checking also brings Homebrew itself up to date, because that is how Homebrew fetches package information. Automatic upgrades cover formulae only; casks are left for you to upgrade."))
                .font(.callout)
                .foregroundStyle(.secondary)
        }
        .onChange(of: [kind, String(weekday), String(day), String(minutes)]) { _, _ in
            resetBaseline()
        }
    }
}
