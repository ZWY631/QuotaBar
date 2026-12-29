import Foundation
import Darwin

/// Talks only to the local app server, over stdin/stdout. Authentication stays in Codex.
struct CodexClient {
    static func executable() -> URL? {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let roots = ["/Applications", home + "/Applications"]
        var paths: [String] = []
        for root in roots {
            for app in ["ChatGPT", "Codex"] {
                let resources = "\(root)/\(app).app/Contents/Resources/"
                paths += ["codex-cli/CodexCLI.app/Contents/MacOS/codex", "codex-cli/bin/codex", "codex"].map { resources + $0 }
            }
        }
        paths += ["/opt/homebrew/bin/codex", "/usr/local/bin/codex", home + "/.local/bin/codex",
                  home + "/.npm-global/bin/codex", home + "/.volta/bin/codex"]
        let nvm = home + "/.nvm/versions/node/"
        let nodes = (try? FileManager.default.contentsOfDirectory(atPath: nvm)) ?? []
        paths += nodes.sorted { $0.localizedStandardCompare($1) == .orderedDescending }.map { nvm + $0 + "/bin/codex" }
        for path in paths where FileManager.default.isExecutableFile(atPath: path) {
            return URL(fileURLWithPath: path)
        }
        return nil
    }

    static func read(from binary: URL? = executable(), timeout: TimeInterval = 15) throws -> Report {
        guard let binary else { throw ReadFailure.missingCLI }
        let process = Process()
        process.executableURL = binary
        process.arguments = ["app-server", "--stdio"]
        process.currentDirectoryURL = FileManager.default.homeDirectoryForCurrentUser
        var env = ProcessInfo.processInfo.environment
        env["PATH"] = binary.deletingLastPathComponent().path + ":/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"
        process.environment = env
        let input = Pipe(), output = Pipe()
        process.standardInput = input
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        try process.run()
        let writer = input.fileHandleForWriting, reader = output.fileHandleForReading
        // A closing child must result in a recoverable write error, never a SIGPIPE.
        _ = fcntl(writer.fileDescriptor, F_SETNOSIGPIPE, 1)
        defer {
            try? writer.close()
            try? reader.close()
            // Give the server time to release resources on EOF. Bound cleanup for a hung CLI.
            DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 1) {
                if process.isRunning { process.terminate() }
            }
        }
        func send(_ string: String) throws {
            try writer.write(contentsOf: Data((string + "\n").utf8))
        }
        try send(#"{"method":"initialize","id":1,"params":{"clientInfo":{"name":"QuotaBar","version":"1.0.0"}}}"#)
        var buffer = Data()
        var bytes = [UInt8](repeating: 0, count: 16_384)
        let deadline = ProcessInfo.processInfo.systemUptime + timeout
        var initialized = false
        while true {
            let remaining = deadline - ProcessInfo.processInfo.systemUptime
            guard remaining > 0 else { throw ReadFailure.timeout }
            var event = pollfd(fd: reader.fileDescriptor, events: Int16(POLLIN), revents: 0)
            let count = poll(&event, 1, Int32(ceil(remaining * 1000)))
            if count == -1 && errno == EINTR { continue }
            guard count > 0 else { throw count == 0 ? ReadFailure.timeout : ReadFailure.invalid }
            let n = Darwin.read(reader.fileDescriptor, &bytes, bytes.count)
            if n == -1 && errno == EINTR { continue }
            guard n > 0 else { throw ReadFailure.invalid }
            buffer.append(bytes, count: n)
            guard buffer.count <= 4_194_304 else { throw ReadFailure.invalid }
            while let newline = buffer.firstIndex(of: 10) {
                let line = buffer.prefix(upTo: newline)
                buffer.removeSubrange(...newline)
                guard let packet = try? JSONSerialization.jsonObject(with: line) as? [String: Any],
                      let id = packet["id"] as? Int, packet["method"] == nil,
                      id == (initialized ? 2 : 1) else { continue }
                if let error = packet["error"] as? [String: Any] { throw ReadFailure.from(error) }
                guard let result = packet["result"] as? [String: Any] else { throw ReadFailure.invalid }
                if !initialized {
                    try send(#"{"method":"initialized"}"#)
                    try send(#"{"method":"account/rateLimits/read","id":2}"#)
                    initialized = true
                } else {
                    let data = try JSONSerialization.data(withJSONObject: result)
                    let report = try JSONDecoder().decode(Report.self, from: data)
                    guard !report.groups.isEmpty else { throw ReadFailure.empty }
                    return report
                }
            }
        }
    }
}
