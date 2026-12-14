import Foundation

/// The argv for one engine conversion. A user conversion and an auto-update
/// rebuild both build it here, so the two cannot drift apart again.
///
/// Settings carry-over is not a field of the request. It decides what `inputPath`
/// points at (a seeded copy of the source, for a user run only), so the request
/// itself stays the same for both callers.
struct ConversionRequest: Equatable {
    /// What the engine converts: the source, or a seeded copy of it.
    var inputPath: String
    var appName: String
    /// Apple team id to sign with, "auto" to let the engine detect one, or
    /// "adhoc" when the user chose ad-hoc signing.
    var team: String
    var force: Bool
    var advanced: AdvancedConversionSettings
    /// Ask the engine to launch the host app hidden. Only sent to an engine that
    /// knows the flag, because older engines reject unknown flags outright.
    var backgroundLaunch: Bool

    /// The `--team` value for an optional team id. Naming the team is what stops a
    /// Mac with two accounts from signing with whichever team Xcode cached first.
    static func teamArgument(for teamID: String?) -> String {
        guard let teamID, !teamID.isEmpty else { return "auto" }
        return teamID
    }

    /// The reverse-DNS prefix this app gives a converted app. The engine defaults
    /// to `com.agentduck.<slug>` itself, so the prefix is mostly how a converted
    /// app is recognised on disk — except that apps converted before the rename
    /// carry `com.vibeduck.` or `com.viaduct.`, which `ExtensionRecovery` accepts
    /// as converted too.
    static let bundleIDPrefix = "com.agentduck."

    /// A stable id for `appName`: the same name always gets the same id, so
    /// re-converting an extension updates the app Safari already has instead of
    /// registering a second one. A name that does not survive the slug intact
    /// gets a digest suffix, because two distinct names can slug to the same
    /// string and LaunchServices would let one shadow the other.
    static func bundleID(for appName: String) -> String {
        let name = SafeName.fileName(appName)
        var slug = String(name.filter { $0.isASCII && ($0.isLetter || $0.isNumber) })
        // Apple rejects a segment that starts with a digit.
        while let first = slug.first, first.isNumber { slug.removeFirst() }
        guard slug != name else { return bundleIDPrefix + slug }
        return bundleIDPrefix + (slug.isEmpty ? "ext" : slug) + digest(name)
    }

    /// A short, stable digest of `name`. FNV-1a: no dependency, and the same
    /// string gives the same number on every launch.
    private static func digest(_ name: String) -> String {
        var hash: UInt32 = 2_166_136_261
        for byte in name.utf8 {
            hash ^= UInt32(byte)
            hash = hash &* 16_777_619
        }
        return String(format: "%08x", hash)
    }

    /// The request that rebuilds a record from its archived source. A rebuild keeps
    /// the advanced settings and launches hidden like a conversion does. It never
    /// carries Chrome settings over, so the changes made on the Safari side survive.
    static func rebuild(sourcePath: String, appName: String, teamID: String?,
                        advanced: AdvancedConversionSettings) -> ConversionRequest {
        ConversionRequest(inputPath: sourcePath, appName: appName,
                          team: teamArgument(for: teamID), force: true,
                          advanced: advanced, backgroundLaunch: true)
    }

    /// Argv for the native engine, `vibeduck-engine`. It rejects unknown flags
    /// outright, so only the flags it implements are sent: the settings it has no
    /// flag for (`force`, `backgroundLaunch`, the advanced page-script/panel/debug
    /// options) are left to the engine's own defaults until it grows them.
    func nativeArguments() -> [String] {
        var args = [inputPath, "--install", "--team", team]
        if !appName.isEmpty {
            args += ["--app-name", SafeName.fileName(appName),
                     "--bundle-id", Self.bundleID(for: appName)]
        }
        return args
    }

    // MARK: - Legacy argv (the node engine)

    /// Argv for the node engine the app no longer ships, kept because
    /// `ConversionPipeline`'s prose path is still covered against it (ADR-0003).
    /// No live run reaches this: `nativeArguments()` is what a conversion and a
    /// rebuild both send. `cliVersion` is the installed engine: a flag it predates
    /// is left out rather than sent. The app name is cleaned with `SafeName` here,
    /// the one place it reaches the engine. The display name kept in history is not
    /// changed.
    func arguments(cliVersion: String?) -> [String] {
        var args = [inputPath, "--install", "--team", team]
        if !appName.isEmpty {
            args += ["--app-name", SafeName.fileName(appName)]
            // The engine would name the app after itself; the id is ours.
            if CLIRunner.cliAtLeast(CLIRunner.Feature.bundleID, version: cliVersion) {
                args += ["--bundle-id", Self.bundleID(for: appName)]
            }
        }
        if force { args.append("--force") }
        args += advancedArguments(cliVersion: cliVersion)
        if backgroundLaunch,
           CLIRunner.cliAtLeast(CLIRunner.Feature.backgroundLaunch, version: cliVersion) {
            args.append("--background-launch")
        }
        return args
    }

    private func advancedArguments(cliVersion: String?) -> [String] {
        var args: [String] = []
        if advanced.debugBuild,
           CLIRunner.cliAtLeast(CLIRunner.Feature.debugBuild, version: cliVersion) {
            args.append("--debug")
        }
        // The empty string is a real value: it opens the side panel bare.
        if advanced.overridePanelQuery,
           CLIRunner.cliAtLeast(CLIRunner.Feature.panelQuery, version: cliVersion) {
            args += ["--panel-query", advanced.panelQuery]
        }
        // A script that was moved or deleted since it was chosen is skipped, not
        // handed to the engine to fail on.
        let script = advanced.pageScriptPath
        if !script.isEmpty, FileManager.default.fileExists(atPath: script),
           CLIRunner.cliAtLeast(CLIRunner.Feature.pageScript, version: cliVersion) {
            args += ["--page-script", script]
        }
        return args
    }
}

/// Reads what the engine prints about the outcome of a conversion.
enum ConversionOutput {
    /// `line` without the CSI escape sequences the engine prints for colour.
    static func stripANSI(_ line: String) -> String {
        guard line.contains("\u{1B}[") else { return line }
        var out = ""
        var i = line.startIndex
        while i < line.endIndex {
            if line[i] == "\u{1B}",
               let next = line.index(i, offsetBy: 1, limitedBy: line.endIndex),
               next < line.endIndex, line[next] == "[" {
                var j = line.index(after: next)
                while j < line.endIndex, !("@"..."~").contains(line[j]) {
                    j = line.index(after: j)
                }
                if j < line.endIndex { j = line.index(after: j) }
                i = j
            } else {
                out.append(line[i])
                i = line.index(after: i)
            }
        }
        return out
    }

    /// The installed .app path from an "Installed → /path" or "Installed: /path"
    /// line, or nil for any other line.
    static func installedPath(from line: String) -> String? {
        for marker in ["Installed → ", "Installed: "] {
            if let r = line.range(of: marker) {
                let p = String(line[r.upperBound...]).trimmingCharacters(in: .whitespaces)
                if !p.isEmpty { return p }
            }
        }
        return nil
    }
}
