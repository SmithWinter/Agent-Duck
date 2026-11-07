import AppKit

/// The question Vibeduck asks before a `vibeduck://` request changes anything.
/// A web page can open these URLs, so the answer comes from the user in the
/// app, never from the page.
@MainActor
enum ExternalRequestDialog {
    static func confirmInstall(chromeId: ChromeExtensionID, name: String) -> Bool {
        ask(message: T("confirm.install.title", name),
            detail: T("confirm.install.message", chromeId.rawValue),
            action: T("confirm.install.action"),
            destructive: false)
    }

    static func confirmRemove(name: String) -> Bool {
        ask(message: T("confirm.remove.title", name),
            detail: T("confirm.remove.message"),
            action: T("confirm.remove.action"),
            destructive: true)
    }

    /// True when the user chose the action. Cancel and Escape both return false.
    private static func ask(message: String, detail: String, action: String, destructive: Bool) -> Bool {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = message
        alert.informativeText = detail
        alert.addButton(withTitle: action)
        alert.addButton(withTitle: T("import.action.cancel"))
        alert.buttons[0].hasDestructiveAction = destructive
        return alert.runModal() == .alertFirstButtonReturn
    }
}
