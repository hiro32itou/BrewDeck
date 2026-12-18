import SwiftUI
import ServiceManagement

enum SettingsKey {
    static let menuBar = "menuBarEnabled"
    static let menuBarCount = "menuBarShowCount"
}

struct SettingsView: View {
    @AppStorage(AskpassServer.rememberKey) private var rememberPassword = false
    @AppStorage(SettingsKey.menuBar) private var menuBarEnabled = false
    @AppStorage(SettingsKey.menuBarCount) private var menuBarShowCount = false
    @AppStorage(Language.key) private var languageCode = Language.en.rawValue
    @ObservedObject private var askpass = AskpassServer.shared
    @EnvironmentObject private var store: Store
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled
    @State private var loginError: String?

    var body: some View {
        Form {
            Section(tr("Language")) {
                Picker(tr("Language"), selection: Binding(
                    get: { languageCode },
                    set: { Language.apply(Language(rawValue: $0) ?? .en) }
                )) {
                    ForEach(Language.allCases) { Text($0.displayName).tag($0.rawValue) }
                }
                HStack {
                    Text(tr("BrewDeck’s own screens switch right away. Menus provided by macOS switch after a restart."))
                        .font(.callout)
                        .foregroundStyle(.secondary)
                    Spacer()
                    // 起動したときの言語から変わっている間だけ、再起動のボタンを出す。
                    if languageCode != Language.atLaunch.rawValue {
                        Button(tr("Restart Now")) { Relauncher.relaunch() }
                            .disabled(store.job?.running == true || store.isChecking)
                            .help(tr("Quits BrewDeck and opens it again"))
                    }
                }
            }

            UpdateSettingsSection()

            Section(tr("Administrator Password")) {
                Toggle(tr("Remember the password while the app is running"), isOn: $rememberPassword)
                    .onChange(of: rememberPassword) { _, isOn in
                        if !isOn { askpass.forget() }
                    }
                Text(tr("Once entered, you won't be asked again until you quit BrewDeck. The password is kept only in memory and never saved to a file. While it is remembered, other programs running under your account on this Mac have a higher chance of reading it than if it were not remembered."))
                    .font(.callout)
                    .foregroundStyle(.secondary)
                if askpass.hasCached {
                    Button(tr("Forget the Remembered Password Now")) { askpass.forget() }
                }
            }

            Section(tr("Startup")) {
                Toggle(tr("Open automatically at login"), isOn: Binding(
                    get: { launchAtLogin },
                    set: { setLaunchAtLogin($0) }
                ))
                Toggle(tr("Keep running after the window is closed"), isOn: $menuBarEnabled)
                Toggle(tr("Show the number of outdated packages in the menu bar"), isOn: $menuBarShowCount)
                Text(tr("The menu bar icon is always shown while BrewDeck is running. With this on, BrewDeck stays in the menu bar after its window is closed, and when opened automatically at login it starts without opening a window."))
                    .font(.callout)
                    .foregroundStyle(.secondary)
                if let loginError {
                    Text(loginError).font(.callout).foregroundStyle(.red)
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 540)
        .frame(minHeight: 480, idealHeight: 680, maxHeight: .infinity)
    }

    private func setLaunchAtLogin(_ enable: Bool) {
        do {
            if enable {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            loginError = nil
        } catch {
            loginError = tr("Could not change the login item: %@", error.localizedDescription)
        }
        launchAtLogin = SMAppService.mainApp.status == .enabled
    }
}

// MARK: - メニューバー

struct MenuBarLabel: View {
    let count: Int
    let status: MenuBarIcon.Status
    @Environment(\.openWindow) private var openWindow
    /// 件数の数字を添えるか。既定はオフで、更新の有無は赤丸だけで示す。
    @AppStorage(SettingsKey.menuBarCount) private var showCount = false

    var body: some View {
        HStack(spacing: 3) {
            Image(nsImage: MenuBarIcon.image(status))
            if showCount && count > 0 { Text("\(count)") }
        }
        // バナーをクリックしたとき、閉じてあるウインドウも開き直せるようにする。
        .onAppear { Notifier.shared.openMainWindow = { openWindow(id: "main") } }
    }
}

struct MenuBarContent: View {
    @EnvironmentObject var store: Store
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        if store.brewPath == nil {
            Text(tr("Homebrew is not installed"))
        } else if !store.loadedOnce {
            Text(tr("Loading…"))
        } else {
            Text(store.outdated.isEmpty ? tr("Everything is up to date") : tr("Outdated: %ld", store.outdated.count))
            Text(tr("Running services: %ld / %ld", store.runningServices, store.services.count))
            if !store.failedServices.isEmpty {
                Text(tr("Services with problems: %@", store.failedServices.map(\.name).joined(separator: tr(", "))))
            }
        }
        Divider()
        Button(tr("Open BrewDeck")) {
            openWindow(id: "main")
            NSApp.activate(ignoringOtherApps: true)
        }
        Button(tr("Check for Updates")) {
            Task { await store.silentUpdate() }
        }
        .disabled(store.brewPath == nil || store.isLoading)
        SettingsLink { Text(tr("Settings…")) }
        Divider()
        Button(tr("Quit BrewDeck")) { NSApp.terminate(nil) }
    }
}

/// BrewDeckを終了して、開き直す。
enum Relauncher {
    static func relaunch() {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        // いまのBrewDeckが終了するのを待ってから開き直す。パスはスクリプトに埋め込まず引数で渡す。
        process.arguments = [
            "-c", "while /bin/kill -0 \"$1\" 2>/dev/null; do /bin/sleep 0.2; done; /usr/bin/open \"$2\"",
            "sh", String(ProcessInfo.processInfo.processIdentifier), Bundle.main.bundlePath,
        ]
        do {
            try process.run()
            NSApp.terminate(nil)
        } catch {
            NSSound.beep()
        }
    }
}
