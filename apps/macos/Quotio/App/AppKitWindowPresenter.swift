import AppKit
import QuotioPresentation

@MainActor
final class AppKitWindowPresenter {
    func showMainWindow() {
        NSApplication.shared.activate(ignoringOtherApps: true)

        guard let window = NSApplication.shared.windows.first(where: { $0.title == "Quotio" }) else {
            return
        }
        window.makeKeyAndOrderFront(nil)
        if window.isMiniaturized {
            window.deminiaturize(nil)
        }
        window.orderFrontRegardless()
    }
}

@MainActor
enum AntigravitySwitchConfirmationPresenter {
    static func confirm(email: String, isIDERunning: Bool, usesBrowserSignIn: Bool = false) -> Bool {
        let alert = NSAlert()
        alert.messageText = "antigravity.switch.dialog.title".localized()
        alert.informativeText = String(
            format: "antigravity.switch.dialog.message".localized(),
            email
        )
        if usesBrowserSignIn {
            alert.informativeText += "\n\n" + "antigravity.switch.cliConfirm".localized()
        } else if isIDERunning {
            alert.informativeText += "\n\n⚠️ " + "antigravity.switch.dialog.warning".localized()
        }
        alert.alertStyle = isIDERunning && !usesBrowserSignIn ? .warning : .informational
        alert.addButton(withTitle: "antigravity.switch.title".localized())
        alert.addButton(withTitle: "action.cancel".localized())
        return alert.runModal() == .alertFirstButtonReturn
    }

    static func showFailure(_ message: String) {
        NSApplication.shared.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "antigravity.switch.failed".localized()
        alert.informativeText = message
        alert.addButton(withTitle: "action.done".localized())
        alert.runModal()
    }
}
