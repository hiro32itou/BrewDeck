import Foundation

/// brew などの外部コマンドを実行する層。
enum Brew {
    /// Apple Silicon の標準インストール先のみを対象にする。
    static let standardPath = "/opt/homebrew/bin/brew"

    static var path: String? {
        if ProcessInfo.processInfo.environment["BREWDECK_FAKE_NO_BREW"] == "1" { return nil }
        return FileManager.default.isExecutableFile(atPath: standardPath) ? standardPath : nil
    }

    struct Result {
        let status: Int32
        let stdout: String
        let stderr: String
        var ok: Bool { status == 0 }
    }

    /// GUIアプリはPATHが最小限なので、brewが必要とする場所を明示する。
    private static func environment(autoUpdate: Bool) -> [String: String] {
        var env = ProcessInfo.processInfo.environment
        env["PATH"] = "/opt/homebrew/bin:/opt/homebrew/sbin:/usr/bin:/bin:/usr/sbin:/sbin"
        env["HOMEBREW_NO_ENV_HINTS"] = "1"
        env["HOMEBREW_NO_COLOR"] = "1"
        env["HOMEBREW_NO_EMOJI"] = "1"
        if !autoUpdate { env["HOMEBREW_NO_AUTO_UPDATE"] = "1" }
        // 端末が無いので、sudo が必要になったら同梱の入力ダイアログを使わせる。
        if let askpass = Bundle.main.path(forResource: "askpass", ofType: nil) {
            env["SUDO_ASKPASS"] = askpass
        }
        return env
    }

    /// コマンドを実行して結果を返す。onOutput には出力が届くたびに断片が渡る（バックグラウンドスレッドから呼ばれる）。
    static func run(
        _ executable: String,
        _ args: [String],
        autoUpdate: Bool = false,
        onOutput: ((String) -> Void)? = nil
    ) async -> Result {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let process = Process()
                process.executableURL = URL(fileURLWithPath: executable)
                process.arguments = args
                process.environment = environment(autoUpdate: autoUpdate)
                let outPipe = Pipe(), errPipe = Pipe()
                process.standardOutput = outPipe
                process.standardError = errPipe
                process.standardInput = FileHandle.nullDevice

                do {
                    try process.run()
                } catch {
                    continuation.resume(returning: Result(status: -1, stdout: "", stderr: error.localizedDescription))
                    return
                }

                let lock = NSLock()
                var outData = Data(), errData = Data()
                let group = DispatchGroup()

                func pump(_ pipe: Pipe, isError: Bool) {
                    group.enter()
                    DispatchQueue.global(qos: .userInitiated).async {
                        let handle = pipe.fileHandleForReading
                        while true {
                            let chunk = handle.availableData
                            if chunk.isEmpty { break }
                            lock.lock()
                            if isError { errData.append(chunk) } else { outData.append(chunk) }
                            lock.unlock()
                            onOutput?(String(decoding: chunk, as: UTF8.self))
                        }
                        group.leave()
                    }
                }
                pump(outPipe, isError: false)
                pump(errPipe, isError: true)

                process.waitUntilExit()
                group.wait()
                continuation.resume(returning: Result(
                    status: process.terminationStatus,
                    stdout: String(decoding: outData, as: UTF8.self),
                    stderr: String(decoding: errData, as: UTF8.self)
                ))
            }
        }
    }
}
