import Foundation

enum AntigravityCLIError: Error {
    case notInstalled
    case commandFailed
    case timedOut
}

struct AntigravityCLI: Sendable {
    private let executable: URL?
    private let timeout: Duration

    init(executable: URL? = Self.findExecutable(), timeout: Duration = .seconds(300)) {
        self.executable = executable
        self.timeout = timeout
    }

    var isAvailable: Bool { executable != nil }

    func login() async throws {
        // Login output may contain an OAuth URL. Do not capture or log it.
        _ = try await run(["login"], captureOutput: false, timeout: timeout)
    }

    func activeEmail() async throws -> String? {
        let output = try await run(["login", "--status"], captureOutput: true, timeout: .seconds(10))
        return Self.parseActiveEmail(output)
    }

    static func parseActiveEmail(_ output: String) -> String? {
        for line in output.split(whereSeparator: \.isNewline) {
            let prefix = "Signed in as "
            guard line.hasPrefix(prefix) else { continue }
            let email = line.dropFirst(prefix.count).prefix(while: { !$0.isWhitespace })
            guard email.contains("@"), !email.isEmpty else { continue }
            return String(email)
        }
        return nil
    }

    static func findExecutable() -> URL? {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let candidates = [
            home.appendingPathComponent(".local/bin/agy"),
            URL(fileURLWithPath: "/opt/homebrew/bin/agy"),
            URL(fileURLWithPath: "/usr/local/bin/agy"),
        ]
        return candidates.first { FileManager.default.isExecutableFile(atPath: $0.path) }
    }

    private func run(_ arguments: [String], captureOutput: Bool, timeout: Duration) async throws -> String {
        guard let executable else { throw AntigravityCLIError.notInstalled }
        try Task.checkCancellation()
        let process = Process()
        let output = Pipe()
        process.executableURL = executable
        process.arguments = arguments
        process.standardInput = FileHandle.nullDevice
        if captureOutput {
            process.standardOutput = output
        } else {
            process.standardOutput = FileHandle.nullDevice
        }
        process.standardError = FileHandle.nullDevice
        try process.run()
        defer {
            if process.isRunning { process.terminate() }
        }

        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: timeout)
        while process.isRunning {
            try Task.checkCancellation()
            guard clock.now < deadline else { throw AntigravityCLIError.timedOut }
            try await Task.sleep(for: .milliseconds(100))
        }

        try Task.checkCancellation()
        guard process.terminationStatus == 0 else { throw AntigravityCLIError.commandFailed }
        guard captureOutput else { return "" }
        let data = try output.fileHandleForReading.readToEnd() ?? Data()
        return String(decoding: data, as: UTF8.self)
    }
}
