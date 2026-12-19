import QuotioDomain

public protocol AntigravityAccountSwitching: Sendable {
    func snapshots() async -> AsyncStream<AntigravitySwitchSnapshot>
    func snapshot() async -> AntigravitySwitchSnapshot
    func isAvailable() async -> Bool
    func usesBrowserSignIn() async -> Bool
    func isIDERunning() async -> Bool
    func detectActiveAccount() async -> AntigravityActiveAccount?
    func switchAccount(authFilePath: String, restartIDE: Bool) async
    func switchAccount(email: String, authDirectory: String, restartIDE: Bool) async
    func cancelSwitch() async
}

public extension AntigravityAccountSwitching {
    func usesBrowserSignIn() async -> Bool { false }

    func switchAccount(authFilePath: String) async {
        await switchAccount(authFilePath: authFilePath, restartIDE: true)
    }

    func switchAccount(email: String, authDirectory: String = "~/.cli-proxy-api") async {
        await switchAccount(email: email, authDirectory: authDirectory, restartIDE: true)
    }
}
