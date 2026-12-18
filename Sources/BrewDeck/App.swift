import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var launchedAtLogin = false

    private var menuBarEnabled: Bool { UserDefaults.standard.bool(forKey: SettingsKey.menuBar) }

    func applicationWillFinishLaunching(_ notification: Notification) {
        SingleInstance.enforce()
        UpdateKey.registerDefaults()
        // 起動時の言語を覚えておく（設定画面で、再起動が要るかどうかの判断に使う）。
        _ = Language.atLaunch
        // 保存済みの言語を、macOSが用意するメニュー用の設定にも反映しておく（確認用の起動では触らない）。
        if ProcessInfo.processInfo.environment["BREWDECK_SNAPSHOT"] == nil {
            Language.apply(Language.current)
        }
        // ログイン項目として起動されたかどうかは、起動時のAppleイベントで分かる。
        let event = NSAppleEventManager.shared().currentAppleEvent
        launchedAtLogin = event?.eventID == kAEOpenApplication
            && event?.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // 確認用の起動では、常用しているBrewDeckの窓口を横取りしない。
        if ProcessInfo.processInfo.environment["BREWDECK_SNAPSHOT"] == nil { AskpassServer.shared.start() }
        // ログイン時の自動起動では、メニューバーに居るならウインドウは出さない。
        if launchedAtLogin && menuBarEnabled {
            DispatchQueue.main.async {
                NSApp.windows.filter { $0.canBecomeMain }.forEach { $0.close() }
            }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        if ProcessInfo.processInfo.environment["BREWDECK_SNAPSHOT"] == nil { AskpassServer.shared.stop() }
    }

    /// 常駐の設定がオンなら、ウインドウを閉じても終了しない（メニューバーのアイコンから開き直せる）。
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        !menuBarEnabled
    }
}

@main
struct BrewDeckApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @StateObject private var store = Store()
    @AppStorage(Language.key) private var languageCode = Language.en.rawValue

    var body: some Scene {
        Window("BrewDeck", id: "main") {
            RootView()
                .id(languageCode)
                .environmentObject(store)
                .frame(minWidth: 860, minHeight: 560)
        }
        .defaultSize(width: 1000, height: 680)

        MenuBarExtra {
            MenuBarContent()
                .id(languageCode)
                .environmentObject(store)
        } label: {
            MenuBarLabel(count: store.outdated.count, status: store.menuBarStatus)
        }

        Settings {
            SettingsView()
                .environmentObject(store)
        }
    }
}

struct RootView: View {
    @EnvironmentObject var store: Store

    var body: some View {
        Group {
            if store.brewPath == nil {
                InstallView()
            } else {
                MainView()
            }
        }
        .task {
            await Snapshot.runIfRequested(store)
        }
    }
}

struct MainView: View {
    @EnvironmentObject var store: Store

    var body: some View {
        NavigationSplitView {
            List(Pane.allCases, selection: $store.pane) { pane in
                Label(pane.title, systemImage: pane.icon)
                    .badge(store.badge(for: pane))
                    .tag(pane)
            }
            .navigationSplitViewColumnWidth(min: 170, ideal: 190, max: 240)
        } detail: {
            detail
                .navigationTitle((store.pane ?? .overview).title)
        }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                if store.isLoading {
                    ProgressView().controlSize(.small)
                } else {
                    Button {
                        Task { await store.fetchLatest() }
                    } label: {
                        Label(tr("Check for Updates"), systemImage: "arrow.clockwise")
                    }
                    .help(tr("Runs brew update and checks for updates again"))
                }
            }
            ToolbarItem(placement: .primaryAction) {
                SettingsLink {
                    Label(tr("Settings"), systemImage: "gearshape")
                }
                .help(tr("Open Settings"))
            }
        }
        .sheet(isPresented: Binding(
            get: { store.job != nil },
            set: { if !$0 { store.job = nil } }
        )) {
            JobView()
                .environmentObject(store)
        }
    }

    @ViewBuilder private var detail: some View {
        if !store.loadedOnce {
            ProgressView(tr("Loading Homebrew status…"))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            switch store.pane ?? .overview {
            case .overview: OverviewView()
            case .packages: PackagesView()
            case .search: SearchView()
            case .updates: UpdatesView()
            case .services: ServicesView()
            case .taps: TapsView()
            case .cleanup: CleanupView()
            case .tools: ToolsView()
            }
        }
    }
}

/// 実行中の操作のログを見せるシート。
struct JobView: View {
    @EnvironmentObject var store: Store

    var body: some View {
        let job = store.job ?? Job(title: "")
        VStack(alignment: .leading, spacing: 12) {
            Text(job.title).font(.headline)

            ScrollViewReader { proxy in
                ScrollView {
                    Text(job.log.isEmpty ? " " : job.log)
                        .font(.system(.callout, design: .monospaced))
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(10)
                    Color.clear.frame(height: 1).id("end")
                }
                .background(.background.secondary, in: RoundedRectangle(cornerRadius: 8))
                .onChange(of: job.log) {
                    proxy.scrollTo("end", anchor: .bottom)
                }
            }

            HStack {
                if job.running {
                    ProgressView().controlSize(.small)
                    Text(tr("Running…")).foregroundStyle(.secondary)
                } else if job.failed {
                    Label(tr("Failed. Check the log."), systemImage: "xmark.octagon.fill")
                        .foregroundStyle(.red)
                } else {
                    Label(tr("Done"), systemImage: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                }
                Spacer()
                Button(tr("Close")) { store.job = nil }
                    .keyboardShortcut(.defaultAction)
                    .disabled(job.running)
            }
        }
        .padding(20)
        .frame(width: 640, height: 420)
        .interactiveDismissDisabled(job.running)
    }
}

/// 動作確認用：環境変数 BREWDECK_SNAPSHOT にフォルダを指定すると、各画面をPNGに保存して終了する。
enum Snapshot {
    @MainActor
    static func runIfRequested(_ store: Store) async {
        guard let dir = ProcessInfo.processInfo.environment["BREWDECK_SNAPSHOT"] else { return }
        let folder = URL(fileURLWithPath: dir)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

        if store.brewPath == nil {
            await capture(to: folder.appendingPathComponent("install.png"))
        } else {
            while !store.loadedOnce {
                try? await Task.sleep(for: .milliseconds(200))
            }
            for pane in Pane.allCases {
                store.pane = pane
                if pane == .search { await store.search("ripgrep") }
                if pane == .tools { await store.runDoctor() }
                await capture(to: folder.appendingPathComponent("\(pane.rawValue).png"))
            }
        }
        // 設定画面も保存する。
        let settings = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 540, height: 1180),
                                styleMask: [.titled], backing: .buffered, defer: false)
        settings.contentView = NSHostingView(rootView: SettingsView().environmentObject(store))
        // メニューバー用のアイコンも、状態ごとに拡大して保存する（背景はメニューバーに近い濃い灰色）。
        let icons: [(MenuBarIcon.Status, String)] = [(.attention, "attention"), (.ok, "ok"), (.unknown, "unknown")]
        for (status, name) in icons {
            let icon = MenuBarIcon.image(status)
            let scale = 8
            guard let rep = NSBitmapImageRep(
                bitmapDataPlanes: nil, pixelsWide: Int(icon.size.width) * scale, pixelsHigh: Int(icon.size.height) * scale,
                bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { continue }
            rep.size = icon.size
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
            let area = NSRect(origin: .zero, size: icon.size)
            NSColor(white: 0.25, alpha: 1).setFill()
            area.fill()
            icon.draw(in: area)
            NSGraphicsContext.restoreGraphicsState()
            try? rep.representation(using: .png, properties: [:])?
                .write(to: folder.appendingPathComponent("menubar-\(name).png"))
        }
        // 更新を知らせるバナーも保存する。
        Notifier.shared.send(title: tr("Homebrew Updates"),
                             body: tr("Updates available for %ld packages: %@", 8, "gh、sqlite、krb5"))
        try? await Task.sleep(nanoseconds: 600_000_000)
        try? Notifier.shared.snapshotImage()?.representation(using: .png, properties: [:])?
            .write(to: folder.appendingPathComponent("banner.png"))
        Notifier.shared.dismiss()
        settings.makeKeyAndOrderFront(nil)
        await capture(settings, to: folder.appendingPathComponent("settings.png"))
        NSApp.terminate(nil)
    }

    @MainActor
    private static func capture(_ window: NSWindow? = nil, to url: URL) async {
        try? await Task.sleep(for: .milliseconds(900))
        guard let content = (window ?? NSApp.windows.first(where: { $0.isVisible && $0.canBecomeMain }))?.contentView,
              let view = Optional(content.superview ?? content),
              let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
        view.cacheDisplay(in: view.bounds, to: rep)
        try? rep.representation(using: .png, properties: [:])?.write(to: url)
    }
}

/// BrewDeckが二重に起動しないようにする。
enum SingleInstance {
    private static let showWindow = Notification.Name("local.brewdeck.showMainWindow")

    /// すでに別のBrewDeckが動いていたら、そちらを前面に出して、こちらは終了する。
    /// そうでなければ、後から起動されたBrewDeckからの「ウインドウを出して」の合図を受け付ける。
    static func enforce() {
        // 画面を書き出す確認用の起動は、常用中のBrewDeckと並んで動かす。
        guard ProcessInfo.processInfo.environment["BREWDECK_SNAPSHOT"] == nil else { return }

        let me = NSRunningApplication.current
        let others = NSRunningApplication.runningApplications(withBundleIdentifier: Bundle.main.bundleIdentifier ?? "")
            .filter { $0.processIdentifier != me.processIdentifier && !$0.isTerminated }
        if let existing = others.first {
            DistributedNotificationCenter.default().postNotificationName(
                showWindow, object: nil, userInfo: nil, deliverImmediately: true)
            existing.activate()
            exit(0)
        }

        DistributedNotificationCenter.default().addObserver(
            forName: showWindow, object: nil, queue: .main
        ) { _ in
            MainActor.assumeIsolated {
                // ウインドウを閉じて常駐している場合も、開き直す。
                if let open = Notifier.shared.openMainWindow {
                    open()
                } else {
                    NSApp.windows.first { $0.canBecomeMain }?.makeKeyAndOrderFront(nil)
                }
                NSApp.activate(ignoringOtherApps: true)
            }
        }
    }
}
