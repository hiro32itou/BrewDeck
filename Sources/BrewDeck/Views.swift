import SwiftUI

// MARK: - 概要

struct OverviewView: View {
    @EnvironmentObject var store: Store
    @State private var confirmShell = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if let message = store.errorMessage {
                    Notice(icon: "exclamationmark.triangle.fill", tint: .red, text: message)
                }

                LazyVGrid(columns: [GridItem(.adaptive(minimum: 180), spacing: 12)], spacing: 12) {
                    StatTile(title: tr("Outdated"), value: "\(store.outdated.count)", icon: "arrow.up.circle",
                             tint: store.outdated.isEmpty ? nil : .orange) { store.pane = .updates }
                    StatTile(title: tr("Your Formulae"), value: "\(store.requested.count)",
                             icon: "shippingbox") { store.pane = .packages }
                    StatTile(title: tr("Dependency Formulae"),
                             value: "\(store.formulae.count - store.requested.count)",
                             icon: "point.3.connected.trianglepath.dotted") { store.pane = .packages }
                    StatTile(title: tr("Casks (Apps)"), value: "\(store.casks.count)",
                             icon: "macwindow") { store.pane = .packages }
                    StatTile(title: tr("Running Services"),
                             value: "\(store.runningServices) / \(store.services.count)",
                             icon: "gearshape.2",
                             tint: store.failedServices.isEmpty ? nil : .red) { store.pane = .services }
                    StatTile(title: tr("Cache"), value: formatBytes(store.cacheBytes),
                             icon: "internaldrive") { store.pane = .cleanup }
                }

                VStack(alignment: .leading, spacing: 10) {
                    Text(tr("Needs Attention")).font(.headline)
                    if attentionIsEmpty {
                        Notice(icon: "checkmark.circle.fill", tint: .green, text: tr("Nothing needs your attention."))
                    }
                    if !store.outdated.isEmpty {
                        Notice(icon: "arrow.up.circle.fill", tint: .orange,
                               text: tr("Packages with a newer version: %ld.", store.outdated.count),
                               actionTitle: tr("View Updates")) { store.pane = .updates }
                    }
                    ForEach(store.failedServices) { service in
                        Notice(icon: "xmark.octagon.fill", tint: .red,
                               text: tr("Service %@ is in an abnormal state (%@).", service.name, service.statusLabel),
                               actionTitle: tr("View Services")) { store.pane = .services }
                    }
                    if !store.cleanupSummary.isEmpty {
                        Notice(icon: "trash.fill", tint: .blue,
                               text: tr("Cleanup can free about %@.", store.cleanupSummary),
                               actionTitle: tr("View Cleanup")) { store.pane = .cleanup }
                    }
                    if !store.unneeded.isEmpty {
                        Notice(icon: "shippingbox.fill", tint: .blue,
                               text: tr("Dependencies no longer used by anything: %ld.", store.unneeded.count),
                               actionTitle: tr("View Cleanup")) { store.pane = .cleanup }
                    }
                    if !store.shellConfigured {
                        Notice(icon: "terminal.fill", tint: .orange,
                               text: tr("The shell setup for using the brew command in Terminal was not found."),
                               actionTitle: tr("Add Setup…")) { confirmShell = true }
                    }
                }

                Text("Homebrew \(store.version)  ·  \(store.brewPath ?? "")")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .confirmationDialog(tr("Add the setup to ~/.zprofile?"), isPresented: $confirmShell) {
            Button(tr("Add")) { store.addShellConfig() }
            Button(tr("Cancel"), role: .cancel) {}
        } message: {
            Text(tr("The following line will be appended to ~/.zprofile.") + "\n\n" + Store.shellLine)
        }
    }

    private var attentionIsEmpty: Bool {
        store.outdated.isEmpty && store.failedServices.isEmpty
            && store.cleanupSummary.isEmpty && store.unneeded.isEmpty && store.shellConfigured
    }
}

struct StatTile: View {
    let title: String
    let value: String
    let icon: String
    var tint: Color?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 8) {
                Label(title, systemImage: icon)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Text(value)
                    .font(.system(size: 30, weight: .semibold, design: .rounded))
                    .foregroundStyle(tint ?? .primary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .background(.background.secondary, in: RoundedRectangle(cornerRadius: 10))
            .contentShape(RoundedRectangle(cornerRadius: 10))
        }
        .buttonStyle(.plain)
    }
}

struct Notice: View {
    let icon: String
    let tint: Color
    let text: String
    var actionTitle: String?
    var action: (() -> Void)?

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: icon).foregroundStyle(tint)
            Text(text).textSelection(.enabled)
            Spacer(minLength: 12)
            if let actionTitle, let action {
                Button(actionTitle, action: action)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 8))
    }
}

// MARK: - パッケージ

struct PackagesView: View {
    enum Filter: String, CaseIterable, Identifiable {
        case all, requested, dependency, cask
        var id: String { rawValue }
        var title: String {
            switch self {
            case .all: return tr("All")
            case .requested: return tr("Installed by You")
            case .dependency: return tr("Dependency")
            case .cask: return "Cask"
            }
        }
    }

    @EnvironmentObject var store: Store
    @State private var query = ""
    @State private var filter: Filter = .all
    @State private var selection: Package.ID?
    @State private var sortOrder = [KeyPathComparator(\Package.name)]

    private var rows: [Package] {
        store.packages.filter { package in
            switch filter {
            case .all: return true
            case .requested: return package.kind == .formula && package.onRequest
            case .dependency: return package.kind == .formula && !package.onRequest
            case .cask: return package.kind == .cask
            }
        }
        .filter { package in
            query.isEmpty
                || package.name.localizedCaseInsensitiveContains(query)
                || package.desc.localizedCaseInsensitiveContains(query)
        }
        .sorted(using: sortOrder)
    }

    var body: some View {
        let rows = rows
        VStack(spacing: 0) {
            HStack {
                Picker(tr("Filter"), selection: $filter) {
                    ForEach(Filter.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
                Spacer()
                Text(tr("%ld items", rows.count)).foregroundStyle(.secondary)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)

            Table(rows, selection: $selection, sortOrder: $sortOrder) {
                TableColumn(tr("Name"), value: \.name) { package in
                    HStack(spacing: 6) {
                        Text(package.name)
                        if package.outdated {
                            Image(systemName: "arrow.up.circle.fill")
                                .foregroundStyle(.orange)
                                .help(tr("A newer version is available"))
                        }
                        if package.pinned {
                            Image(systemName: "pin.fill")
                                .foregroundStyle(.secondary)
                                .help(tr("Version is pinned"))
                        }
                    }
                }
                .width(min: 140, ideal: 170)
                TableColumn(tr("Type"), value: \.kindLabel).width(90)
                TableColumn(tr("Version"), value: \.installedVersion).width(min: 80, ideal: 110)
                TableColumn(tr("Description"), value: \.desc).width(min: 160, ideal: 260)
                TableColumn(tr("Install Date"), value: \.installedAtSort) { package in
                    Text(package.installedAtText)
                }
                .width(min: 100, ideal: 120)
            }

            if let package = store.packages.first(where: { $0.id == selection }) {
                Divider()
                PackageDetail(package: package)
            }
        }
        .searchable(text: $query, prompt: tr("Search by name or description"))
    }
}

struct PackageDetail: View {
    @EnvironmentObject var store: Store
    let package: Package
    @State private var confirmUninstall = false

    var body: some View {
        let dependents = store.dependents(of: package)
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(package.name).font(.title3.weight(.semibold))
                Text(package.installedVersion).foregroundStyle(.secondary)
                if package.pinned {
                    Label(tr("Pinned"), systemImage: "pin.fill").font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                if let url = URL(string: package.homepage), !package.homepage.isEmpty {
                    Link(tr("Homepage"), destination: url)
                }
                if package.kind == .formula {
                    Button(package.pinned ? tr("Unpin") : tr("Pin Version")) {
                        Task { await store.setPinned(package, !package.pinned) }
                    }
                    .help(tr("A pinned package is skipped when upgrading"))
                }
                Button(tr("Uninstall…"), role: .destructive) { confirmUninstall = true }
                    .disabled(!dependents.isEmpty)
                    .help(dependents.isEmpty
                          ? tr("Remove this package")
                          : tr("Cannot be removed because other packages depend on it"))
            }
            if !package.desc.isEmpty { Text(package.desc) }
            DetailRow(label: tr("Depends on"), names: package.dependencies, empty: tr("None"))
            if package.kind == .formula {
                DetailRow(label: tr("Required by"), names: dependents,
                          empty: tr("None (not used by any other package)"))
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .textSelection(.enabled)
        .confirmationDialog(tr("Uninstall %@?", package.name), isPresented: $confirmUninstall) {
            Button(tr("Uninstall"), role: .destructive) { Task { await store.uninstall(package) } }
            if package.kind == .cask {
                Button(tr("Uninstall and Remove Data"), role: .destructive) { Task { await store.zap(package) } }
            }
            Button(tr("Cancel"), role: .cancel) {}
        } message: {
            Text(package.kind == .cask
                 ? tr("“Uninstall” removes the app and keeps its settings and data. “Uninstall and Remove Data” also deletes the settings and data files the cask lists, which cannot be undone.")
                 : tr("Only this package will be removed. Dependencies installed for it will remain and can be removed together from the Cleanup screen."))
        }
    }
}

struct DetailRow: View {
    let label: String
    let names: [String]
    let empty: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(label).foregroundStyle(.secondary).frame(width: 170, alignment: .leading)
            Text(names.isEmpty ? empty : names.joined(separator: tr(", ")))
                .lineLimit(3)
        }
        .font(.callout)
    }
}

// MARK: - 更新

struct UpdatesView: View {
    @EnvironmentObject var store: Store
    @State private var selected: Set<String> = []
    @State private var confirmAll = false
    @State private var confirmSelected = false

    private var selectedItems: [OutdatedItem] { store.outdated.filter { selected.contains($0.id) } }
    /// 固定中のものはアップグレードされないので、選択の対象から外す。
    private var selectableIDs: Set<String> { Set(store.outdated.filter { !$0.pinned }.map(\.id)) }

    var body: some View {
        if store.outdated.isEmpty {
            ContentUnavailableView {
                Label(tr("Everything is up to date"), systemImage: "checkmark.circle")
            } description: {
                Text(tr("Use Check for Updates in the toolbar to look for new versions again."))
            }
        } else {
            VStack(spacing: 0) {
                HStack {
                    Button(tr("Select All")) { selected = selectableIDs }
                        .disabled(selectableIDs.isSubset(of: selected))
                    Button(tr("Deselect All")) { selected = [] }
                        .disabled(selectedItems.isEmpty)
                    Text(tr("%ld of %ld selected", selectedItems.count, store.outdated.count))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button(tr("Upgrade Selected (%ld)", selectedItems.count)) { confirmSelected = true }
                        .disabled(selectedItems.isEmpty)
                    Button(tr("Upgrade All")) { confirmAll = true }
                        .buttonStyle(.borderedProminent)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)

                List(store.outdated) { item in
                    HStack(spacing: 10) {
                        Toggle("", isOn: Binding(
                            get: { selected.contains(item.id) },
                            set: { isOn in
                                if isOn { selected.insert(item.id) } else { selected.remove(item.id) }
                            }
                        ))
                        .labelsHidden()
                        .disabled(item.pinned)

                        Text(item.name).fontWeight(.medium)
                        if item.kind == .cask {
                            Text("Cask").font(.caption).foregroundStyle(.secondary)
                        }
                        if item.pinned {
                            Label(tr("Pinned"), systemImage: "pin.fill").font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text(item.installed).foregroundStyle(.secondary)
                        Image(systemName: "arrow.right").foregroundStyle(.tertiary)
                        Text(item.current)
                    }
                    .padding(.vertical, 3)
                }
            }
            .confirmationDialog(tr("Upgrade all %ld packages?", store.outdated.count), isPresented: $confirmAll) {
                Button(tr("Upgrade All")) { Task { await store.upgradeAll() } }
                Button(tr("Cancel"), role: .cancel) {}
            } message: {
                Text(tr("Other packages that depend on them may be upgraded as well. Pinned packages are skipped."))
            }
            .confirmationDialog(tr("Upgrade the %ld selected packages?", selectedItems.count), isPresented: $confirmSelected) {
                Button(tr("Upgrade")) {
                    let items = selectedItems
                    selected = []
                    Task { await store.upgrade(items) }
                }
                Button(tr("Cancel"), role: .cancel) {}
            } message: {
                Text(selectedItems.map(\.name).joined(separator: tr(", ")))
            }
        }
    }
}

// MARK: - サービス

struct ServicesView: View {
    @EnvironmentObject var store: Store

    var body: some View {
        if store.services.isEmpty {
            ContentUnavailableView {
                Label(tr("No Services"), systemImage: "gearshape.2")
            } description: {
                Text(tr("Packages that run in the background, such as databases, appear here once installed."))
            }
        } else {
            List(store.services) { service in
                HStack(spacing: 10) {
                    Circle()
                        .fill(service.isError ? Color.red : service.isRunning ? Color.green : Color.secondary.opacity(0.5))
                        .frame(width: 9, height: 9)
                    Text(service.name).fontWeight(.medium)
                    Text(service.statusLabel).foregroundStyle(.secondary)
                    if let user = service.user {
                        Text(tr("User: %@", user)).font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    if service.isRunning || service.isError {
                        Button(tr("Restart")) { Task { await store.service("restart", service) } }
                        Button(tr("Stop")) { Task { await store.service("stop", service) } }
                    } else {
                        Button(tr("Start")) { Task { await store.service("start", service) } }
                    }
                }
                .padding(.vertical, 4)
            }
        }
    }
}

// MARK: - 掃除

struct CleanupView: View {
    @EnvironmentObject var store: Store
    @State private var confirmCleanup = false
    @State private var confirmAutoremove = false

    var body: some View {
        if store.cleanupTargets.isEmpty && store.unneeded.isEmpty {
            ContentUnavailableView {
                Label(tr("Nothing to Clean Up"), systemImage: "sparkles")
            } description: {
                Text(tr("The cache is currently %@.", formatBytes(store.cacheBytes)))
            }
        } else {
            List {
                if !store.unneeded.isEmpty {
                    Section {
                        ForEach(store.unneeded, id: \.self) { name in
                            Text(name)
                        }
                    } header: {
                        CleanupHeader(
                            title: tr("Unused Dependencies (%ld)", store.unneeded.count),
                            detail: tr("Formulae that were installed for other packages and are no longer needed by anything."),
                            buttonTitle: tr("Remove Dependencies…")
                        ) { confirmAutoremove = true }
                    }
                }
                if !store.cleanupTargets.isEmpty {
                    Section {
                        ForEach(store.cleanupTargets, id: \.self) { target in
                            Text(target)
                                .font(.system(.callout, design: .monospaced))
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }
                    } header: {
                        CleanupHeader(
                            title: store.cleanupSummary.isEmpty
                                ? tr("Old Versions and Cache (%ld)", store.cleanupTargets.count)
                                : tr("Old Versions and Cache — about %@", store.cleanupSummary),
                            detail: tr("Currently installed versions are not removed."),
                            buttonTitle: tr("Run Cleanup…")
                        ) { confirmCleanup = true }
                    }
                }
            }
            .textSelection(.enabled)
            .confirmationDialog(tr("Run cleanup?"), isPresented: $confirmCleanup) {
                Button(tr("Delete"), role: .destructive) { Task { await store.cleanup() } }
                Button(tr("Cancel"), role: .cancel) {}
            } message: {
                Text(tr("%ld old versions and cache items will be deleted. This cannot be undone.", store.cleanupTargets.count))
            }
            .confirmationDialog(tr("Remove unused dependencies?"), isPresented: $confirmAutoremove) {
                Button(tr("Delete"), role: .destructive) { Task { await store.autoremove() } }
                Button(tr("Cancel"), role: .cancel) {}
            } message: {
                Text(store.unneeded.joined(separator: tr(", ")))
            }
        }
    }
}

struct CleanupHeader: View {
    let title: String
    let detail: String
    let buttonTitle: String
    let action: () -> Void

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline).foregroundStyle(.primary)
                Text(detail).font(.callout).foregroundStyle(.secondary)
            }
            Spacer()
            Button(buttonTitle, action: action)
        }
        .textCase(nil)
        .padding(.vertical, 6)
    }
}

// MARK: - 探す

struct SearchView: View {
    @EnvironmentObject var store: Store
    @State private var query = ""
    @State private var target: SearchResult?

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                TextField(tr("Search by package name (e.g. ripgrep)"), text: $query)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit(run)
                Button(tr("Search"), action: run)
                    .disabled(query.trimmed.isEmpty || store.isSearching)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)

            if store.isSearching {
                ProgressView(tr("Searching…"))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if store.searchResults.isEmpty {
                ContentUnavailableView {
                    Label(tr("Find Packages"), systemImage: "magnifyingglass")
                } description: {
                    Text(store.searchMessage.isEmpty
                         ? tr("Enter part of a name and search to see the formulae and casks you can install.")
                         : store.searchMessage)
                }
            } else {
                HStack {
                    Text(store.searchMessage).foregroundStyle(.secondary)
                    Spacer()
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 8)

                List(store.searchResults) { item in
                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text(item.name).fontWeight(.medium)
                                if item.kind == .cask {
                                    Text("Cask").font(.caption).foregroundStyle(.secondary)
                                }
                                Text(item.version).foregroundStyle(.secondary)
                            }
                            if !item.desc.isEmpty {
                                Text(item.desc).font(.callout).foregroundStyle(.secondary).lineLimit(1)
                            }
                        }
                        Spacer()
                        if item.installed {
                            Label(tr("Installed"), systemImage: "checkmark.circle.fill")
                                .foregroundStyle(.green)
                        } else {
                            Button(tr("Install…")) { target = item }
                        }
                    }
                    .padding(.vertical, 3)
                }
            }
        }
        .confirmationDialog(
            tr("Install %@?", target?.name ?? ""),
            isPresented: Binding(get: { target != nil }, set: { if !$0 { target = nil } }),
            presenting: target
        ) { item in
            Button(tr("Install")) { Task { await store.install(item) } }
            Button(tr("Cancel"), role: .cancel) {}
        } message: { item in
            Text(item.kind == .cask
                 ? tr("The app will be installed. For casks that need administrator privileges, a password prompt appears during installation.")
                 : tr("Required dependencies will be installed as well."))
        }
    }

    private func run() {
        let text = query
        Task { await store.search(text) }
    }
}

// MARK: - タップ

struct TapsView: View {
    @EnvironmentObject var store: Store
    @State private var name = ""
    @State private var url = ""
    @State private var removing: TapItem?

    private var trimmedName: String { name.trimmed }
    private var trimmedURL: String { url.trimmed }
    private var canAdd: Bool { Store.isValidTapName(trimmedName) && Store.isValidTapURL(trimmedURL) }

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    TextField(tr("user/repository"), text: $name)
                        .frame(maxWidth: 220)
                    TextField(tr("Repository URL (optional)"), text: $url)
                    Button(tr("Add Tap")) {
                        let (tapName, tapURL) = (trimmedName, trimmedURL)
                        name = ""
                        url = ""
                        Task { await store.addTap(tapName, url: tapURL) }
                    }
                    .disabled(!canAdd)
                }
                .textFieldStyle(.roundedBorder)
                Text(tr("A tap is an extra source of packages. Adding one downloads and trusts package definitions from that repository, so add only taps you trust."))
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            .padding(12)
            Divider()

            if store.taps.isEmpty {
                ContentUnavailableView {
                    Label(tr("No Taps"), systemImage: "tray.2")
                } description: {
                    Text(tr("Only the standard Homebrew packages are in use."))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List(store.taps) { tap in
                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(tap.name).fontWeight(.medium)
                            if !tap.remote.isEmpty {
                                Text(tap.remote).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        Spacer()
                        Text(tr("Formulae: %ld, Casks: %ld", tap.formulae, tap.casks))
                            .font(.callout)
                            .foregroundStyle(.secondary)
                        Button(tr("Remove…"), role: .destructive) { removing = tap }
                    }
                    .padding(.vertical, 4)
                    .textSelection(.enabled)
                }
            }
        }
        .confirmationDialog(
            tr("Remove tap %@?", removing?.name ?? ""),
            isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }),
            presenting: removing
        ) { tap in
            Button(tr("Remove"), role: .destructive) { Task { await store.removeTap(tap) } }
            Button(tr("Cancel"), role: .cancel) {}
        } message: { _ in
            Text(tr("Packages from this tap can no longer be installed or upgraded. A tap that still has installed packages cannot be removed."))
        }
    }
}

// MARK: - バックアップと診断

struct ToolsView: View {
    @EnvironmentObject var store: Store
    @State private var importURL: URL?

    var body: some View {
        Form {
            Section(tr("Brewfile")) {
                Text(tr("A Brewfile is a list of everything installed through Homebrew. Export it to carry your setup to another Mac, and install from it there to get the same packages."))
                    .font(.callout)
                    .foregroundStyle(.secondary)
                HStack {
                    Button(tr("Export…")) { chooseExport() }
                    Button(tr("Install from File…")) { chooseImport() }
                }
                Text(tr("Installing adds what is missing and does not upgrade what is already installed. The list can also include items managed by other tools, such as global npm packages."))
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }

            Section(tr("Diagnosis")) {
                Text(tr("Checks the Homebrew installation for common problems (brew doctor). Nothing is changed."))
                    .font(.callout)
                    .foregroundStyle(.secondary)
                HStack {
                    Button(tr("Run Diagnosis")) { Task { await store.runDoctor() } }
                        .disabled(store.doctorState == .running)
                    switch store.doctorState {
                    case .idle:
                        EmptyView()
                    case .running:
                        ProgressView().controlSize(.small)
                    case .healthy:
                        Label(tr("No problems found"), systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                    case .warnings:
                        Label(tr("Homebrew reported items to review"), systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange)
                    }
                }
                if !store.doctorOutput.isEmpty && store.doctorState != .running {
                    Text(store.doctorOutput)
                        .font(.system(.callout, design: .monospaced))
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if store.doctorState == .warnings {
                        Text(tr("These messages come from Homebrew and are shown in English. Warnings are advice, and Homebrew often keeps working without acting on them."))
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .formStyle(.grouped)
        .confirmationDialog(
            tr("Install from this Brewfile?"),
            isPresented: Binding(get: { importURL != nil }, set: { if !$0 { importURL = nil } }),
            presenting: importURL
        ) { url in
            Button(tr("Install")) { Task { await store.installBrewfile(from: url) } }
            Button(tr("Cancel"), role: .cancel) {}
        } message: { url in
            Text(tr("%@\n\nEverything listed in the file that is not yet installed will be installed. A Brewfile is a program that Homebrew runs, so use only a file you created or trust.", url.path))
        }
    }

    private func chooseExport() {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "Brewfile"
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let url = panel.url else { return }
        Task { await store.exportBrewfile(to: url) }
    }

    private func chooseImport() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        importURL = url
    }
}
