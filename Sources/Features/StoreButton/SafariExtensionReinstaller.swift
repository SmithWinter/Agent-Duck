import AppKit

/// Re-registers Vibeduck's bundled Safari extension with PlugInKit and Launch
/// Services, so Safari can find it again after its bundle id changed or it lost
/// track of the embedded appex. The caller then opens Safari's Extensions settings
/// so the user can turn the extension back on.
enum SafariExtensionReinstaller {
    private static let pluginkit = "/usr/bin/pluginkit"
    private static let lsregister = "/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"

    /// The extension's id before the rebrand. Registrations under it point at
    /// older copies of the app, so they are removed rather than left to show up
    /// in Safari as a second, stale Vibeduck.
    private static let legacyIdentifier = "com.magicelk235.viaduct.Extension"

    /// Runs the re-registration off the main thread. Returns one line per step
    /// that failed; an empty array means everything registered.
    static func reinstall(appPath: String) async -> [String] {
        await Task.detached(priority: .userInitiated) {
            SafariExtensionReinstaller.reinstallBlocking(appPath: appPath)
        }.value
    }

    private static func reinstallBlocking(appPath: String) -> [String] {
        var failures: [String] = []

        let plugIns = URL(fileURLWithPath: appPath)
            .appendingPathComponent("Contents/PlugIns", isDirectory: true)
        let appexes = ((try? FileManager.default.contentsOfDirectory(atPath: plugIns.path)) ?? [])
            .filter { $0.hasSuffix(".appex") }
            .sorted()
            .map { plugIns.appendingPathComponent($0).path }
        if appexes.isEmpty {
            failures.append(String(localized: "Vibeduck.app doesn't contain a Safari extension."))
        }

        for appex in appexes {
            // Removing a registration that doesn't exist fails, which is the normal
            // state before the first registration, so only the add can fail here.
            _ = run(pluginkit, ["-r", appex])
            let added = run(pluginkit, ["-a", appex])
            if added.status != 0 {
                failures.append(String(localized: "PlugInKit couldn't register \(URL(fileURLWithPath: appex).lastPathComponent): \(added.problem)"))
            }
        }

        // Only records the enabled state. Safari still needs the user's switch,
        // which the settings page opened afterwards is for, so a failure is not fatal.
        _ = run(pluginkit, ["-e", "use", "-i", StoreButton.identifier])

        let launchServices = run(lsregister, ["-f", "-R", "-trusted", appPath])
        if launchServices.status != 0 {
            failures.append(String(localized: "Launch Services couldn't re-read Vibeduck.app: \(launchServices.problem)"))
        }

        // Best-effort cleanup: a stale entry that refuses to unregister is no
        // reason to report the reinstall as failed.
        let legacy = run(pluginkit, ["-mAvvv", "-i", legacyIdentifier])
        for path in registeredPaths(in: legacy.output) {
            _ = run(pluginkit, ["-r", path])
        }

        return failures
    }

    /// The `Path = …` values from `pluginkit -mAvvv`, one per registered copy.
    private static func registeredPaths(in output: String) -> [String] {
        let prefix = "Path = "
        return output.split(separator: "\n").compactMap { line in
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard trimmed.hasPrefix(prefix) else { return nil }
            return String(trimmed.dropFirst(prefix.count))
        }
    }

    private struct Command {
        let status: Int32
        let output: String
        let error: String

        var problem: String {
            error.isEmpty ? String(localized: "exit status \(status)") : error
        }
    }

    /// Runs a tool and collects its output. A tool that cannot be launched comes
    /// back with status -1 so every caller handles it the same way as a failure.
    private static func run(_ tool: String, _ args: [String]) -> Command {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: tool)
        process.arguments = args
        let stdout = Pipe()
        let stderr = Pipe()
        process.standardOutput = stdout
        process.standardError = stderr
        do {
            try process.run()
        } catch {
            return Command(status: -1, output: "", error: error.localizedDescription)
        }
        let outData = stdout.fileHandleForReading.readDataToEndOfFile()
        let errData = stderr.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return Command(status: process.terminationStatus,
                       output: String(decoding: outData, as: UTF8.self),
                       error: String(decoding: errData, as: UTF8.self)
                           .trimmingCharacters(in: .whitespacesAndNewlines))
    }

    /// Reports which steps failed. Success shows nothing: Safari's settings
    /// opening is the feedback there.
    @MainActor
    static func showFailures(_ failures: [String]) {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = String(localized: "Couldn't reinstall the Safari extension")
        alert.informativeText = failures.joined(separator: "\n\n")
        alert.runModal()
    }
}
