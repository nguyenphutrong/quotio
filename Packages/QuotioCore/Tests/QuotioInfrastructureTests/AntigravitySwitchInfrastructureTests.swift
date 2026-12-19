import QuotioApplication
import SQLite3
import XCTest
@testable import QuotioInfrastructure

final class AntigravitySwitchInfrastructureTests: XCTestCase {
    func testVersionTwoUsesBrowserSignIn() {
        XCTAssertTrue(AntigravityVersionDetection.usesBrowserSignIn("2.42.0"))
        XCTAssertTrue(AntigravityVersionDetection.usesBrowserSignIn("2"))
        XCTAssertFalse(AntigravityVersionDetection.usesBrowserSignIn("1.16.5"))
    }

    func testBrowserSignInVerifiesSelectedAccountWithoutProxyAuthFile() async throws {
        let script = try makeCLI(status: "Signed in as PERSON@example.com (Google OAuth).")
        defer { try? FileManager.default.removeItem(at: script.deletingLastPathComponent()) }
        let switcher = AntigravityAccountSwitcher(
            logger: RecordingAntigravityLogger(),
            cli: AntigravityCLI(executable: script),
            browserSignIn: { true }
        )

        await switcher.switchAccount(email: "person@example.com", authDirectory: "/nonexistent", restartIDE: true)

        let snapshot = await switcher.snapshot()
        XCTAssertEqual(snapshot.state, .success(accountID: "person@example.com"))
        XCTAssertTrue(snapshot.activeAccount?.matches(email: "person@example.com") == true)
    }

    func testBrowserSignInRejectsWrongAccountAndReportsActualAccount() async throws {
        let script = try makeCLI(status: "Signed in as other@example.com (Google OAuth).")
        defer { try? FileManager.default.removeItem(at: script.deletingLastPathComponent()) }
        let switcher = AntigravityAccountSwitcher(
            logger: RecordingAntigravityLogger(),
            cli: AntigravityCLI(executable: script),
            browserSignIn: { true }
        )

        await switcher.switchAccount(email: "person@example.com", authDirectory: "/nonexistent", restartIDE: true)

        let snapshot = await switcher.snapshot()
        XCTAssertEqual(snapshot.state, .failed(.cliAccountMismatch))
        XCTAssertEqual(snapshot.activeAccount?.email, "other@example.com")
    }

    func testBrowserSignInDoesNotFallBackWhenCLIIsMissing() async {
        let switcher = AntigravityAccountSwitcher(
            logger: RecordingAntigravityLogger(),
            cli: AntigravityCLI(executable: nil),
            browserSignIn: { true }
        )

        await switcher.switchAccount(email: "person@example.com", authDirectory: "/nonexistent", restartIDE: false)

        let snapshot = await switcher.snapshot()
        XCTAssertEqual(snapshot.state, .failed(.cliNotInstalled))
    }

    func testBrowserSignInDoesNotClaimSuccessWithoutVerifiableAccount() async throws {
        let script = try makeCLI(status: "Not signed in.")
        defer { try? FileManager.default.removeItem(at: script.deletingLastPathComponent()) }
        let switcher = AntigravityAccountSwitcher(
            logger: RecordingAntigravityLogger(),
            cli: AntigravityCLI(executable: script),
            browserSignIn: { true }
        )

        await switcher.switchAccount(email: "person@example.com", authDirectory: "/nonexistent", restartIDE: true)

        let snapshot = await switcher.snapshot()
        XCTAssertEqual(snapshot.state, .failed(.cliAccountVerificationFailed))
        XCTAssertNil(snapshot.activeAccount)
    }

    func testColdSwitchChecksCLIStatusBeforeLogin() async throws {
        let script = try makeCLIScript("""
            root="$(dirname "$0")"
            if [ "$2" = "--status" ]; then
              touch "$root/checked"
              if [ -f "$root/switched" ]; then
                echo 'Signed in as person@example.com (Google OAuth).'
              else
                echo 'Signed in as old@example.com (Google OAuth).'
              fi
            else
              test -f "$root/checked" || exit 5
              touch "$root/switched"
            fi
            """)
        defer { try? FileManager.default.removeItem(at: script.deletingLastPathComponent()) }
        let switcher = AntigravityAccountSwitcher(
            logger: RecordingAntigravityLogger(),
            cli: AntigravityCLI(executable: script),
            browserSignIn: { true }
        )

        await switcher.switchAccount(email: "person@example.com", authDirectory: "/nonexistent", restartIDE: true)

        let snapshot = await switcher.snapshot()
        XCTAssertEqual(snapshot.state, .success(accountID: "person@example.com"))
        XCTAssertEqual(snapshot.activeAccount?.email, "person@example.com")
    }

    func testSwitchWaitsForStartupStatusAndDoesNotRunConcurrentStatusDuringLogin() async throws {
        let script = try makeCLIScript("""
            root="$(dirname "$0")"
            if [ "$2" = "--status" ]; then
              if [ -f "$root/login-running" ] || [ -f "$root/status-running" ]; then
                touch "$root/overlap"
                exit 6
              fi
              touch "$root/status-running"
              sleep 0.4
              rm "$root/status-running"
              if [ -f "$root/switched" ]; then
                echo 'Signed in as person@example.com (Google OAuth).'
              else
                echo 'Signed in as old@example.com (Google OAuth).'
              fi
            else
              if [ -f "$root/status-running" ]; then
                touch "$root/overlap"
                exit 8
              fi
              touch "$root/login-running"
              sleep 0.4
              touch "$root/switched"
              rm "$root/login-running"
            fi
            """)
        let directory = script.deletingLastPathComponent()
        defer { try? FileManager.default.removeItem(at: directory) }
        let switcher = AntigravityAccountSwitcher(
            logger: RecordingAntigravityLogger(),
            cli: AntigravityCLI(executable: script),
            browserSignIn: { true }
        )
        let startup = Task { await switcher.detectActiveAccount() }
        try await waitForFixture(directory.appendingPathComponent("status-running"))
        let operation = Task {
            await switcher.switchAccount(email: "person@example.com", authDirectory: "/nonexistent", restartIDE: true)
        }
        try await waitForFixture(directory.appendingPathComponent("login-running"))
        _ = await switcher.detectActiveAccount()
        await operation.value
        _ = await startup.value
        XCTAssertFalse(FileManager.default.fileExists(atPath: directory.appendingPathComponent("overlap").path))

        let snapshot = await switcher.snapshot()
        XCTAssertEqual(snapshot.state, .success(accountID: "person@example.com"))
        XCTAssertEqual(snapshot.activeAccount?.email, "person@example.com")
    }

    func testCLINetworkFailureIsReportedWithoutUntrustedOutput() async throws {
        let script = try makeCLIScript("""
            if [ "$2" = "--status" ]; then
              echo 'Signed in as old@example.com (Google OAuth).'
            else
              echo 'Error: Post https://example.invalid/path?state=private-fixture: EOF' >&2
              exit 1
            fi
            """)
        defer { try? FileManager.default.removeItem(at: script.deletingLastPathComponent()) }
        let switcher = AntigravityAccountSwitcher(
            logger: RecordingAntigravityLogger(),
            cli: AntigravityCLI(executable: script),
            browserSignIn: { true }
        )

        await switcher.switchAccount(email: "person@example.com", authDirectory: "/nonexistent", restartIDE: true)

        let snapshot = await switcher.snapshot()
        XCTAssertEqual(snapshot.state, .failed(.cliNetworkFailed))
        XCTAssertEqual(snapshot.activeAccount?.email, "old@example.com")
    }

    func testCLIFailureClassification() {
        XCTAssertEqual(AntigravityCLIFailureReason.classify("access_denied"), .authorizationDenied)
        XCTAssertEqual(AntigravityCLIFailureReason.classify("keychain access failed"), .credentialStorage)
        XCTAssertEqual(AntigravityCLIFailureReason.classify("TLS handshake: EOF"), .network)
        XCTAssertEqual(AntigravityCLIFailureReason.classify("unexpected error"), .other)
    }

    private func waitForFixture(_ url: URL) async throws {
        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: .seconds(5))
        while !FileManager.default.fileExists(atPath: url.path) {
            if clock.now >= deadline { throw CocoaError(.fileReadUnknown) }
            try await Task.sleep(for: .milliseconds(20))
        }
    }

    private func makeCLIScript(_ body: String) throws -> URL {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let script = directory.appendingPathComponent("agy")
        try Data(("#!/bin/sh\n" + body + "\n").utf8).write(to: script)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: script.path)
        return script
    }

    private func makeCLI(status: String) throws -> URL {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let script = directory.appendingPathComponent("agy")
        let source = """
            #!/bin/sh
            if [ "$2" = "--status" ]; then
              printf '%s\\n' '\(status)'
            fi
            """
        try Data(source.utf8).write(to: script)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: script.path)
        return script
    }

    func testMissingAuthFilePublishesSemanticFailure() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let switcher = AntigravityAccountSwitcher(logger: RecordingAntigravityLogger(), browserSignIn: { false })

        await switcher.switchAccount(
            email: "person@example.com",
            authDirectory: directory.path,
            restartIDE: false
        )

        let snapshot = await switcher.snapshot()
        XCTAssertEqual(
            snapshot.state,
            .failed(.authFileNotFound(accountEmail: "person@example.com"))
        )
    }

    func testUnreadableAuthFilePublishesSemanticFailure() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let authFile = directory.appendingPathComponent("antigravity-person.json")
        try Data("not-json".utf8).write(to: authFile)
        let switcher = AntigravityAccountSwitcher(logger: RecordingAntigravityLogger(), browserSignIn: { false })

        await switcher.switchAccount(authFilePath: authFile.path, restartIDE: false)

        let snapshot = await switcher.snapshot()
        XCTAssertEqual(snapshot.state, .failed(.authFileUnreadable))
    }

    func testMachineIdentitySyncFailureIsLoggedAsNonfatalWarning() async {
        let logger = RecordingAntigravityLogger()
        let switcher = AntigravityAccountSwitcher(
            logger: logger,
            machineIdentitySync: { _ in throw CocoaError(.fileWriteNoPermission) }
        )

        await switcher.synchronizeMachineIdentity(for: "person@example.com")

        let warnings = await logger.warnings
        XCTAssertEqual(warnings.count, 1)
        XCTAssertTrue(warnings[0].contains("machine identity synchronization failed"))
    }

    func testTokenExpirySupportsFractionalDatesAndRefreshesUnknownExpiry() throws {
        let now = try XCTUnwrap(
            ISO8601DateFormatter().date(from: "2030-01-01T00:00:00Z"))

        XCTAssertTrue(
            AntigravityAccountSwitcher.isExpired("2029-12-31T23:59:59.500Z", now: now))
        XCTAssertFalse(
            AntigravityAccountSwitcher.isExpired("2030-01-01T00:00:00.500Z", now: now))
        XCTAssertTrue(AntigravityAccountSwitcher.isExpired(nil, now: now))
        XCTAssertTrue(AntigravityAccountSwitcher.isExpired("not-a-date", now: now))
    }

    func testVersionComponentsSupportThresholdAndShortVersions() {
        XCTAssertEqual(AntigravityVersionDetection.components("1.16.5"), [1, 16, 5])
        XCTAssertEqual(AntigravityVersionDetection.components("2"), [2, 0, 0])
    }

    func testDatabaseRetriesOnlyBusyAndLockedResults() {
        XCTAssertTrue(AntigravitySwitchDatabase.isRetryableSQLiteResult(SQLITE_BUSY))
        XCTAssertTrue(AntigravitySwitchDatabase.isRetryableSQLiteResult(SQLITE_LOCKED))
        XCTAssertFalse(AntigravitySwitchDatabase.isRetryableSQLiteResult(SQLITE_ERROR))
        XCTAssertFalse(AntigravitySwitchDatabase.isRetryableSQLiteResult(SQLITE_CONSTRAINT))
    }

    func testLegacyInjectionReplacesIdentityAndTokenFieldsButPreservesOthers() throws {
        var original = AntigravityProtobuf.stringField(1, "old-user")
        original.append(AntigravityProtobuf.stringField(2, "old@example.com"))
        original.append(AntigravityProtobuf.stringField(5, "preserved"))
        original.append(AntigravityProtobuf.field(6, AntigravityProtobuf.oauth("old", "old-r", 1)))

        let encoded = try AntigravityProtobuf.injectLegacy(
            original.base64EncodedString(), "new", "new-r", 42, "new@example.com")
        let decoded = try XCTUnwrap(Data(base64Encoded: encoded))

        XCTAssertTrue(decoded.contains(AntigravityProtobuf.stringField(5, "preserved")))
        XCTAssertTrue(decoded.contains(AntigravityProtobuf.stringField(2, "new@example.com")))
        XCTAssertFalse(decoded.contains(Data("old@example.com".utf8)))
    }

    func testUnifiedPayloadIsBase64EncodedProtobuf() throws {
        let payload = AntigravityProtobuf.createUnified("token", "refresh", 123)
        XCTAssertFalse(try XCTUnwrap(Data(base64Encoded: payload)).isEmpty)
    }
}

private actor RecordingAntigravityLogger: ApplicationLogging {
    private(set) var warnings: [String] = []

    func write(_ level: ApplicationLogLevel, message: String) {
        guard case .warning = level else { return }
        warnings.append(message)
    }
}
