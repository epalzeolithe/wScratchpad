import Foundation

struct ShellResult {
    var output: String
    var error: String
    var status: Int32
    var timedOut: Bool
}

/// Exécute une commande shell avec le texte en entrée standard ; limite de 5 s.
enum ShellRunner {
    static let timeout: TimeInterval = 5

    static func run(_ command: String, input: String) async -> ShellResult {
        await withCheckedContinuation { cont in
            DispatchQueue.global(qos: .userInitiated).async {
                cont.resume(returning: runSync(command, input: input))
            }
        }
    }

    private static func runSync(_ command: String, input: String) -> ShellResult {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/zsh")
        p.arguments = ["-c", command]
        var env = ProcessInfo.processInfo.environment
        let extra = "/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"
        env["PATH"] = extra + ":" + (env["PATH"] ?? "")
        p.environment = env
        p.currentDirectoryURL = FileManager.default.homeDirectoryForCurrentUser
        let inPipe = Pipe(), outPipe = Pipe(), errPipe = Pipe()
        p.standardInput = inPipe; p.standardOutput = outPipe; p.standardError = errPipe

        var outData = Data(), errData = Data()
        let group = DispatchGroup()
        do { try p.run() } catch {
            return ShellResult(output: "", error: error.localizedDescription, status: 127, timedOut: false)
        }
        group.enter()
        DispatchQueue.global().async { outData = outPipe.fileHandleForReading.readDataToEndOfFile(); group.leave() }
        group.enter()
        DispatchQueue.global().async { errData = errPipe.fileHandleForReading.readDataToEndOfFile(); group.leave() }
        DispatchQueue.global().async {
            try? inPipe.fileHandleForWriting.write(contentsOf: Data(input.utf8))
            try? inPipe.fileHandleForWriting.close()
        }
        var timedOut = false
        let killer = DispatchWorkItem { if p.isRunning { timedOut = true; p.terminate() } }
        DispatchQueue.global().asyncAfter(deadline: .now() + timeout, execute: killer)
        p.waitUntilExit()
        killer.cancel()
        if timedOut { // libère les lecteurs si un processus fils garde les tubes ouverts
            try? outPipe.fileHandleForReading.close(); try? errPipe.fileHandleForReading.close()
        }
        _ = group.wait(timeout: .now() + 1)
        return ShellResult(output: String(decoding: outData, as: UTF8.self),
                           error: String(decoding: errData, as: UTF8.self),
                           status: p.terminationStatus, timedOut: timedOut)
    }
}
