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
        // Every step waits on a tool, so the run blocks on a thread of its own
        // rather than a cooperative-pool thread. A cancelled caller gets an empty
        // report, which it reads only after it has stopped waiting.
        await (try? ProcessSupervisor.offPool { reinstallBlocking(appPath: appPath) }) ?? []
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
            failures.append(String(localized: "Agent Duck.app doesn't contain a Safari extension."))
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
            failures.append(String(localized: "Launch Services couldn't re-read Agent Duck.app: \(launchServices.problem)"))
        }

        // Best-effort cleanup: a stale entry that refuses to unregister is no
        // reason to report the reinstall as failed. `pluginkit -r` removes by
        // path, and a legacy registration can point at the very appex just
        // registered above (an app renamed in place, or a Dev and a release
        // build sharing a path), so those paths are skipped or the cleanup would
        // undo the add.
        let current = Set(appexes)
        let legacy = run(pluginkit, ["-mAvvv", "-i", legacyIdentifier])
        for path in registeredPaths(in: legacy.output) where !current.contains(path) {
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
    /// Seconds one registration tool may run. Launch Services can be slow to dump
    /// its database, but a tool still running after this is stuck.
    private static let commandTimeout: TimeInterval = 60

    private static func run(_ tool: String, _ args: [String]) -> Command {
        let result: ProcessResult
        do {
            result = try ProcessSupervisor.shared.runSync(URL(fileURLWithPath: tool),
                                                          args: args,
                                                          timeout: commandTimeout)
        } catch {
            return Command(status: -1, output: "", error: error.localizedDescription)
        }
        return Command(status: result.exitCode,
                       output: result.stdoutText,
                       error: result.stderrText.trimmingCharacters(in: .whitespacesAndNewlines))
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
