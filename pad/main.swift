// pad — client en ligne de commande de wScratchpad.
// Parle à l'app via un socket Unix local (aucun réseau) ; lance l'app si elle est fermée.
import Foundation
import Darwin

let appBundleID = "com.epalzeolithe.wScratchpad"
let version = "1.0"

func socketPath() -> String {
    let home = FileManager.default.homeDirectoryForCurrentUser.path
    return home + "/Library/Application Support/wScratchpad/pad.sock"
}

func err(_ s: String) { FileHandle.standardError.write(Data((s + "\n").utf8)) }

let usage = """
pad — tiroir texte ultra-rapide (wScratchpad)

Usage :
  echo foo | pad          envoie le texte de l'entrée standard dans un nouveau tiroir
  pad -a                  (avec une entrée) ajoute à la feuille courante au lieu d'en créer une
  pad -o                  écrit le contenu de la feuille courante sur la sortie standard
  pad open FICHIER        ouvre un fichier dans un tiroir
  pad -w FICHIER          ouvre le fichier et attend la fin (Cmd+Entrée) : usage $EDITOR
  pad new                 crée une feuille vierge et ouvre le tiroir
  pad list                liste les dernières feuilles
  pad                     ouvre ou ferme le tiroir
  pad -q                  n'affiche pas le tiroir (avec une entrée)

Exemples :
  export EDITOR="pad -w"      # git commit, crontab -e, visudo…
  git diff | pad
  pad -o | jq .

Codes de sortie : 0 succès, 1 abandon ou erreur (Cmd+Maj+W abandonne l'édition).
"""

// MARK: - Socket

func connectSocket() -> Int32? {
    let fd = socket(AF_UNIX, SOCK_STREAM, 0)
    if fd < 0 { return nil }
    var addr = sockaddr_un()
    addr.sun_family = sa_family_t(AF_UNIX)
    let path = socketPath()
    let cap = MemoryLayout.size(ofValue: addr.sun_path)
    guard path.utf8.count < cap else { close(fd); return nil }
    withUnsafeMutablePointer(to: &addr.sun_path) {
        $0.withMemoryRebound(to: CChar.self, capacity: cap) { _ = strlcpy($0, path, cap) }
    }
    let len = socklen_t(MemoryLayout<sockaddr_un>.size)
    let ok = withUnsafePointer(to: &addr) {
        $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { connect(fd, $0, len) }
    }
    if ok != 0 { close(fd); return nil }
    return fd
}

func launchApp() {
    let p = Process()
    p.executableURL = URL(fileURLWithPath: "/usr/bin/open")
    p.arguments = ["-g", "-b", appBundleID]
    try? p.run()
    p.waitUntilExit()
}

func connectLaunchingIfNeeded() -> Int32? {
    if let fd = connectSocket() { return fd }
    launchApp()
    for _ in 0..<100 {
        usleep(100_000)
        if let fd = connectSocket() { return fd }
    }
    return nil
}

func writeAll(_ fd: Int32, _ data: Data) {
    data.withUnsafeBytes { raw in
        var off = 0
        while off < raw.count {
            let n = write(fd, raw.baseAddress! + off, raw.count - off)
            if n <= 0 { break }
            off += n
        }
    }
}

func readAll(_ fd: Int32) -> Data {
    var out = Data()
    var buf = [UInt8](repeating: 0, count: 65536)
    while true {
        let n = read(fd, &buf, buf.count)
        if n <= 0 { break }
        out.append(buf, count: n)
    }
    return out
}

func send(_ request: [String: Any]) -> [String: Any]? {
    guard let fd = connectLaunchingIfNeeded() else {
        err("pad : impossible de joindre wScratchpad (app introuvable ?)")
        return nil
    }
    defer { close(fd) }
    guard let data = try? JSONSerialization.data(withJSONObject: request) else { return nil }
    writeAll(fd, data)
    shutdown(fd, SHUT_WR)
    let reply = readAll(fd)
    guard let obj = try? JSONSerialization.jsonObject(with: reply) as? [String: Any] else {
        err("pad : réponse invalide de l'app")
        return nil
    }
    return obj
}

func fail(_ reply: [String: Any]?) -> Never {
    if let e = reply?["error"] as? String { err("pad : \(e)") }
    exit(1)
}

// MARK: - Arguments

var args = Array(CommandLine.arguments.dropFirst())
var append = false, output = false, quiet = false, wait = false
var positional: [String] = []
for a in args {
    switch a {
    case "-a", "--append": append = true
    case "-o", "--output": output = true
    case "-q", "--quiet": quiet = true
    case "-w", "--wait": wait = true
    case "-h", "--help", "help": print(usage); exit(0)
    case "-v", "--version", "version": print("pad \(version)"); exit(0)
    default: positional.append(a)
    }
}

func absolute(_ path: String) -> String {
    URL(fileURLWithPath: path, relativeTo: URL(fileURLWithPath: FileManager.default.currentDirectoryPath)).standardizedFileURL.path
}

let stdinIsTTY = isatty(STDIN_FILENO) != 0
let command = positional.first

if output {
    guard let r = send(["cmd": "read"]), r["ok"] as? Bool == true else { fail(nil) }
    FileHandle.standardOutput.write(Data((r["text"] as? String ?? "").utf8))
    exit(0)
}

switch command {
case "list":
    guard let r = send(["cmd": "list"]), r["ok"] as? Bool == true else { fail(nil) }
    for item in r["items"] as? [String] ?? [] { print(item) }
    exit(0)
case "new":
    guard let r = send(["cmd": "new"]), r["ok"] as? Bool == true else { fail(nil) }
    exit(0)
case "open", "edit":
    guard positional.count >= 2 else { err("pad : fichier manquant"); exit(1) }
    let wantsWait = wait || command == "edit"
    let r = send(["cmd": "open", "path": absolute(positional[1]), "wait": wantsWait])
    guard r?["ok"] as? Bool == true else { fail(r) }
    exit(r?["aborted"] as? Bool == true ? 1 : 0)
case .some(let path) where !path.isEmpty:
    // `pad fichier` / `pad -w fichier` (usage $EDITOR)
    let r = send(["cmd": "open", "path": absolute(path), "wait": wait])
    guard r?["ok"] as? Bool == true else { fail(r) }
    exit(r?["aborted"] as? Bool == true ? 1 : 0)
default:
    break
}

if !stdinIsTTY {
    let data = FileHandle.standardInput.readDataToEndOfFile()
    let text = String(decoding: data, as: UTF8.self)
    let r = send(["cmd": "write", "text": text, "append": append, "quiet": quiet])
    guard r?["ok"] as? Bool == true else { fail(r) }
    exit(0)
}

let r = send(["cmd": "toggle"])
guard r?["ok"] as? Bool == true else { fail(r) }
exit(0)
