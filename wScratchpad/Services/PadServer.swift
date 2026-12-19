import Foundation
import Darwin

/// Serveur local (socket Unix, sans réseau) qui reçoit les commandes de la CLI `pad`.
final class PadServer {
    static let shared = PadServer()
    static var socketPath: String { SheetStore.directory.appendingPathComponent("pad.sock").path }

    private var listenFD: Int32 = -1

    func start() {
        let path = Self.socketPath
        unlink(path)
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { return }
        var addr = sockaddr_un()
        addr.sun_family = sa_family_t(AF_UNIX)
        let cap = MemoryLayout.size(ofValue: addr.sun_path)
        guard path.utf8.count < cap else { close(fd); return }
        withUnsafeMutablePointer(to: &addr.sun_path) {
            $0.withMemoryRebound(to: CChar.self, capacity: cap) { _ = strlcpy($0, path, cap) }
        }
        let len = socklen_t(MemoryLayout<sockaddr_un>.size)
        let ok = withUnsafePointer(to: &addr) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(fd, $0, len) } }
        guard ok == 0 else { close(fd); return }
        chmod(path, 0o600)
        listen(fd, 16)
        listenFD = fd
        Thread.detachNewThread { [weak self] in self?.acceptLoop(fd) }
    }

    private func acceptLoop(_ fd: Int32) {
        while true {
            let client = accept(fd, nil, nil)
            if client < 0 { if errno == EINTR { continue } else { return } }
            var one: Int32 = 1
            setsockopt(client, SOL_SOCKET, SO_NOSIGPIPE, &one, socklen_t(MemoryLayout<Int32>.size))
            DispatchQueue.global(qos: .userInitiated).async { Self.handle(client) }
        }
    }

    private final class Box: @unchecked Sendable { var value: [String: Any] = [:] }

    private static func handle(_ fd: Int32) {
        defer { close(fd) }
        var data = Data()
        var buf = [UInt8](repeating: 0, count: 65536)
        while true {
            let n = read(fd, &buf, buf.count)
            if n <= 0 { break }
            data.append(buf, count: n)
        }
        guard let req = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return }
        let sem = DispatchSemaphore(value: 0)
        let box = Box()
        Task { @MainActor in
            box.value = await process(req)
            sem.signal()
        }
        sem.wait()
        guard let out = try? JSONSerialization.data(withJSONObject: box.value) else { return }
        out.withUnsafeBytes { raw in
            var off = 0
            while off < raw.count {
                let n = write(fd, raw.baseAddress! + off, raw.count - off)
                if n <= 0 { break }
                off += n
            }
        }
    }

    @MainActor
    private static func process(_ req: [String: Any]) async -> [String: Any] {
        let state = AppState.shared
        switch req["cmd"] as? String {
        case "write":
            let text = req["text"] as? String ?? ""
            if req["append"] as? Bool == true, let cur = state.current, !cur.isTrashed {
                cur.text += (cur.text.isEmpty || cur.text.hasSuffix("\n") ? "" : "\n") + text
                state.textChanged(cur)
            } else {
                state.newSheet(text: text)
            }
            if req["quiet"] as? Bool != true { DrawerController.shared.show() }
            return ["ok": true]
        case "read":
            state.restoreCurrent()
            return ["ok": true, "text": state.current?.text ?? ""]
        case "open":
            guard let path = req["path"] as? String else { return ["ok": false, "error": "chemin manquant"] }
            switch state.openFile(path) {
            case .failure(let e): return ["ok": false, "error": e.localizedDescription]
            case .success(let sheet):
                DrawerController.shared.show()
                if req["wait"] as? Bool == true {
                    let aborted = await state.waitForFile(sheet)
                    return ["ok": true, "aborted": aborted]
                }
                return ["ok": true]
            }
        case "new":
            state.newSheet()
            DrawerController.shared.show()
            return ["ok": true]
        case "toggle":
            DrawerController.shared.toggle()
            return ["ok": true]
        case "list":
            let items = state.recent(20).map { s in
                "\(s.id.uuidString.prefix(8))  \(s.updatedAt.formatted(date: .abbreviated, time: .shortened))  \(s.title)"
            }
            return ["ok": true, "items": items]
        default:
            return ["ok": false, "error": "commande inconnue"]
        }
    }
}
