import AppKit
import SafariServices

/// Opens Safari's extension settings. A converted extension stays off until it is
/// ticked there, so every "turn it on" action in the app goes through this type.
enum SafariSettings {
    /// Opens Safari's extension preferences with `extensionId` selected. The lookup
    /// can fail without saying why, so on error Safari itself is brought up and the
    /// UI next to the button names the path.
    static func open(extensionId: String) {
        SFSafariApplication.showPreferencesForExtension(withIdentifier: extensionId) { error in
            guard error != nil else { return }
            DispatchQueue.main.async { openSafari() }
        }
    }

    /// Opens the preferences for the Safari extension inside a converted app. When
    /// the app has no extension to select, or Safari can't find it, the converted
    /// app is opened instead: its first launch registers the extension with Safari.
    static func open(hostAppAt path: String?) {
        guard let path else {
            openSafari()
            return
        }
        guard let extensionId = extensionId(inHostApp: path) else {
            openHostApp(path)
            return
        }
        SFSafariApplication.showPreferencesForExtension(withIdentifier: extensionId) { error in
            guard error != nil else { return }
            DispatchQueue.main.async { openHostApp(path) }
        }
    }

    /// Brings Safari to the front, with no extension selected.
    static func openSafari() {
        guard let safari = NSWorkspace.shared
            .urlForApplication(withBundleIdentifier: "com.apple.Safari") else { return }
        NSWorkspace.shared.openApplication(at: safari, configuration: NSWorkspace.OpenConfiguration())
    }

    /// The bundle id of the Safari extension (`.appex`) inside a converted app, or
    /// nil when the app bundles none.
    static func extensionId(inHostApp path: String) -> String? {
        let plugins = URL(fileURLWithPath: path).appendingPathComponent("Contents/PlugIns")
        let appex = (try? FileManager.default.contentsOfDirectory(at: plugins, includingPropertiesForKeys: nil))?
            .first { $0.pathExtension == "appex" }
        return appex.flatMap { Bundle(url: $0)?.bundleIdentifier }
    }

    private static func openHostApp(_ path: String) {
        NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: path),
                                           configuration: NSWorkspace.OpenConfiguration())
    }
}
