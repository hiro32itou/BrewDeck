import SwiftUI

/// Homebrew公式の .pkg を取得し、署名を確かめてから macOS 標準のインストーラーで開く。
/// 管理者パスワードは標準インストーラーが扱うので、このアプリは触れない。
@MainActor
final class Installer: ObservableObject {
    enum Phase: Equatable {
        case idle
        case downloading(Double)
        case verifying
        case waiting(signer: String)
        case failed(String)
    }

    static let pkgURL = URL(string: "https://github.com/Homebrew/brew/releases/latest/download/Homebrew.pkg")!

    @Published var phase: Phase = .idle
    private var observation: NSKeyValueObservation?

    var isBusy: Bool {
        switch phase {
        case .downloading, .verifying: return true
        default: return false
        }
    }

    func start() async {
        phase = .downloading(0)
        do {
            let file = try await download()
            phase = .verifying
            let check = await Brew.run("/usr/sbin/pkgutil", ["--check-signature", file.path])
            let signer = check.stdout.split(separator: "\n")
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .first { $0.contains("Developer ID Installer") }
            guard check.ok, let signer else {
                try? FileManager.default.removeItem(at: file)
                phase = .failed(tr("Stopped because the installer's signature could not be verified.") + "\n" + check.stdout.trimmed)
                return
            }
            guard NSWorkspace.shared.open(file) else {
                phase = .failed(tr("Could not open the installer. Open %@ manually.", file.path))
                return
            }
            phase = .waiting(signer: signer.replacingOccurrences(of: "1. ", with: ""))
        } catch {
            phase = .failed(tr("Download failed: %@", error.localizedDescription))
        }
    }

    private func download() async throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("BrewDeck", isDirectory: true)
        let destination = folder.appendingPathComponent("Homebrew.pkg")
        defer { observation = nil }

        return try await withCheckedThrowingContinuation { continuation in
            let task = URLSession.shared.downloadTask(with: Self.pkgURL) { temp, response, error in
                if let error {
                    continuation.resume(throwing: error)
                    return
                }
                guard let temp, (response as? HTTPURLResponse)?.statusCode == 200 else {
                    continuation.resume(throwing: URLError(.badServerResponse))
                    return
                }
                do {
                    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                    try? FileManager.default.removeItem(at: destination)
                    try FileManager.default.moveItem(at: temp, to: destination)
                    continuation.resume(returning: destination)
                } catch {
                    continuation.resume(throwing: error)
                }
            }
            observation = task.progress.observe(\.fractionCompleted) { progress, _ in
                let fraction = progress.fractionCompleted
                DispatchQueue.main.async {
                    MainActor.assumeIsolated {
                        if case .downloading = self.phase { self.phase = .downloading(fraction) }
                    }
                }
            }
            task.resume()
        }
    }
}

struct InstallView: View {
    @EnvironmentObject var store: Store
    @StateObject private var installer = Installer()

    var body: some View {
        VStack(spacing: 18) {
            Image(systemName: "shippingbox")
                .font(.system(size: 52))
                .foregroundStyle(.secondary)
            Text(tr("Homebrew Is Not Installed Yet"))
                .font(.title2.weight(.semibold))
            Text(tr("The official installer will be downloaded and opened. macOS will ask for your administrator password along the way.\nThis screen switches automatically once installation finishes."))
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)

            status

            Button(buttonTitle) {
                Task { await installer.start() }
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(installer.isBusy)

            Text(tr("Source: %@ (about 160 MB)\nInstall location: /opt/homebrew (Apple Silicon only)", Installer.pkgURL.absoluteString))
                .font(.footnote)
                .multilineTextAlignment(.center)
                .foregroundStyle(.tertiary)
                .textSelection(.enabled)
        }
        .padding(40)
        .frame(maxWidth: 560)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task {
            // インストーラーの完了を検知する（手動で入れた場合も拾える）。
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(2))
                store.detectBrew()
            }
        }
    }

    private var buttonTitle: String {
        switch installer.phase {
        case .idle: return tr("Install Homebrew")
        case .downloading, .verifying: return tr("Preparing…")
        case .waiting: return tr("Open the Installer Again")
        case .failed: return tr("Try Again")
        }
    }

    @ViewBuilder private var status: some View {
        switch installer.phase {
        case .idle:
            EmptyView()
        case .downloading(let fraction):
            ProgressView(value: fraction) {
                Text(tr("Downloading the installer… %ld%%", Int(fraction * 100)))
            }
            .frame(width: 360)
        case .verifying:
            ProgressView(tr("Verifying the signature…"))
        case .waiting(let signer):
            VStack(spacing: 6) {
                Label(tr("The installer is open. Follow the on-screen instructions."), systemImage: "arrow.up.forward.app")
                Text(tr("Signed by: %@", signer))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
            }
        case .failed(let message):
            Label(message, systemImage: "xmark.octagon.fill")
                .foregroundStyle(.red)
                .textSelection(.enabled)
        }
    }
}
