import Darwin
import Foundation

enum AntigravityCLIFailureReason: Equatable, Sendable {
    case authorizationDenied
    case network
    case credentialStorage
    case other

    // Classify in memory. Never expose the original CLI output: it may contain OAuth data.
    static func classify(_ output: String) -> Self {
        let value = output.lowercased()
        if ["access_denied", "sign-in was denied", "authorization denied"].contains(where: value.contains) {
            return .authorizationDenied
        }
        if ["keychain", "credential storage", "credential store"].contains(where: value.contains) {
            return .credentialStorage
        }
        if ["eof", "dial tcp", "tls", "ssl", "connection refused", "connection reset",
            "no such host", "network is unreachable", "i/o timeout", "context deadline exceeded"]
            .contains(where: value.contains) {
            return .network
        }
        return .other
    }
}

enum AntigravityCLIError: Error {
    case notInstalled
    case commandFailed(exitCode: Int32, reason: AntigravityCLIFailureReason)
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
        // OAuth URLs are written to stdout; discard them. Only classify stderr in memory.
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
            process.standardError = FileHandle.nullDevice
        } else {
            process.standardOutput = FileHandle.nullDevice
            process.standardError = output
        }
        let handle = output.fileHandleForReading
        let descriptor = handle.fileDescriptor
        let flags = fcntl(descriptor, F_GETFL)
        guard flags >= 0, fcntl(descriptor, F_SETFL, flags | O_NONBLOCK) >= 0 else {
            throw CocoaError(.fileReadUnknown)
        }

        try process.run()
        var captured = Data()
        defer {
            if process.isRunning { process.terminate() }
            try? handle.close()
        }

        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: timeout)
        while process.isRunning {
            Self.drainAvailableOutput(descriptor, into: &captured)
            try Task.checkCancellation()
            guard clock.now < deadline else { throw AntigravityCLIError.timedOut }
            try await Task.sleep(for: .milliseconds(100))
        }

        try Task.checkCancellation()
        Self.drainAvailableOutput(descriptor, into: &captured)
        let outputText = String(decoding: captured, as: UTF8.self)
        guard process.terminationStatus == 0 else {
            throw AntigravityCLIError.commandFailed(
                exitCode: process.terminationStatus,
                reason: captureOutput ? .other : AntigravityCLIFailureReason.classify(outputText)
            )
        }
        return captureOutput ? outputText : ""
    }

    // Read without waiting for EOF: subprocesses may inherit a pipe descriptor.
    // Bound both work per poll and retained bytes, and never persist the output.
    private static func drainAvailableOutput(_ descriptor: Int32, into data: inout Data) {
        var buffer = [UInt8](repeating: 0, count: 4096)
        for _ in 0..<32 {
            let count = buffer.withUnsafeMutableBytes { bytes in
                Darwin.read(descriptor, bytes.baseAddress, bytes.count)
            }
            if count < 0 && errno == EINTR { continue }
            guard count > 0 else { break }
            data.append(contentsOf: buffer.prefix(count))
            if data.count > 16_384 { data.removeFirst(data.count - 16_384) }
        }
    }
}
