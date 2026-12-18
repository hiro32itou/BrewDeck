import AppKit
import Darwin

/// sudo からのパスワード要求に応える窓口。
///
/// brew が sudo を必要とすると、同梱の askpass スクリプトがこのソケットに問い合わせてくる。
/// アプリは入力ダイアログを出し、設定が有効ならアプリを終了するまでメモリ上にだけ記憶する。
/// ディスクには書かない。
final class AskpassServer: ObservableObject {
    static let shared = AskpassServer()
    static let rememberKey = "rememberPassword"

    /// 記憶したパスワードがあるか（設定画面の表示用）。
    @Published private(set) var hasCached = false

    /// メインスレッドからのみ触る。
    private var cached: String?
    private var listenFD: Int32 = -1
    private var source: DispatchSourceRead?
    /// 直列キュー。要求を1件ずつ処理するので、ダイアログが重なって出ることはない。
    private let queue = DispatchQueue(label: "brewdeck.askpass")

    static var socketPath: String {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("BrewDeck/askpass.sock").path
    }

    // MARK: 起動と終了

    func start() {
        let path = Self.socketPath
        let folder = (path as NSString).deletingLastPathComponent
        try? FileManager.default.createDirectory(
            atPath: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        chmod(folder, 0o700)
        unlink(path)

        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { return }
        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)
        let capacity = MemoryLayout.size(ofValue: address.sun_path)
        guard path.utf8.count < capacity else { close(fd); return }
        withUnsafeMutableBytes(of: &address.sun_path) { buffer in
            buffer.copyBytes(from: path.utf8)
        }
        let bound = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                bind(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }
        guard bound == 0, chmod(path, 0o600) == 0, listen(fd, 4) == 0 else { close(fd); return }

        listenFD = fd
        let source = DispatchSource.makeReadSource(fileDescriptor: fd, queue: queue)
        source.setEventHandler { [weak self] in
            let client = accept(fd, nil, nil)
            guard client >= 0 else { return }
            self?.handle(client)
            close(client)
        }
        source.resume()
        self.source = source
    }

    func stop() {
        source?.cancel()
        if listenFD >= 0 { close(listenFD) }
        unlink(Self.socketPath)
        forget()
    }

    func forget() {
        cached = nil
        hasCached = false
    }

    // MARK: 要求の処理（直列キュー上）

    private func handle(_ client: Int32) {
        // このアプリが起動した brew の子孫からの要求だけに応える。
        guard Self.isDescendantOfThisApp(peerOf: client) else { return }

        var buffer = [UInt8](repeating: 0, count: 1024)
        _ = read(client, &buffer, buffer.count)

        let remember = UserDefaults.standard.bool(forKey: Self.rememberKey)
        if remember, let saved = DispatchQueue.main.sync(execute: { self.cached }) {
            Self.send(saved, to: client)
            return
        }

        var errorText: String?
        while true {
            guard let entered = DispatchQueue.main.sync(execute: {
                Self.prompt(error: errorText, remember: remember)
            }) else { return }  // キャンセル：何も返さずに閉じると、sudo 側が失敗して操作が中止される

            // 間違ったパスワードを記憶したり sudo に渡したりしないよう、先に確かめる。
            if !entered.isEmpty, Self.validate(entered) {
                if remember {
                    DispatchQueue.main.sync {
                        self.cached = entered
                        self.hasCached = true
                    }
                }
                Self.send(entered, to: client)
                return
            }
            errorText = tr("The password is incorrect, or this user does not have administrator privileges.")
        }
    }

    private static func send(_ text: String, to client: Int32) {
        let bytes = Array(text.utf8)
        _ = bytes.withUnsafeBytes { write(client, $0.baseAddress, $0.count) }
    }

    /// 入力ダイアログを出す（メインスレッド上）。キャンセルなら nil。
    private static func prompt(error: String?, remember: Bool) -> String? {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = tr("Administrator Password Required")
        var lines: [String] = []
        if let error { lines.append(error) }
        lines.append(tr("This Homebrew operation needs administrator privileges. Enter the login password for this Mac."))
        lines.append(remember
            ? tr("The password you enter is kept in memory until you quit BrewDeck.")
            : tr("The password you enter is not remembered."))
        alert.informativeText = lines.joined(separator: "\n\n")
        let field = NSSecureTextField(frame: NSRect(x: 0, y: 0, width: 260, height: 24))
        alert.accessoryView = field
        alert.addButton(withTitle: "OK")
        alert.addButton(withTitle: tr("Cancel"))
        alert.window.initialFirstResponder = field
        return alert.runModal() == .alertFirstButtonReturn ? field.stringValue : nil
    }

    /// sudo に実際に通るパスワードかを確かめる（何も実行しない -v を使う）。
    private static func validate(_ password: String) -> Bool {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/sudo")
        process.arguments = ["-S", "-k", "-v", "-p", ""]
        let input = Pipe()
        process.standardInput = input
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        do { try process.run() } catch { return false }
        input.fileHandleForWriting.write(Data((password + "\n").utf8))
        try? input.fileHandleForWriting.close()
        process.waitUntilExit()
        return process.terminationStatus == 0
    }

    // MARK: 接続元の確認

    /// 接続してきたプロセスの親をたどり、このアプリに行き着くかを調べる。
    private static func isDescendantOfThisApp(peerOf client: Int32) -> Bool {
        var pid: pid_t = 0
        var length = socklen_t(MemoryLayout<pid_t>.size)
        guard getsockopt(client, SOL_LOCAL, LOCAL_PEERPID, &pid, &length) == 0 else { return false }
        let me = getpid()
        for _ in 0..<32 {
            if pid == me { return true }
            guard pid > 1, let parent = parentPID(of: pid) else { return false }
            pid = parent
        }
        return false
    }

    private static func parentPID(of pid: pid_t) -> pid_t? {
        var info = kinfo_proc()
        var size = MemoryLayout<kinfo_proc>.stride
        var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, pid]
        guard sysctl(&mib, UInt32(mib.count), &info, &size, nil, 0) == 0, size > 0 else { return nil }
        return info.kp_eproc.e_ppid
    }
}
