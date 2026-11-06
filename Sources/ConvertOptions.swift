import Foundation

/// The CLI flags a conversion passes. Every conversion builds, signs and
/// installs, so only what differs between runs lives here.
struct ConvertOptions {
    var inputPath: String = ""
    var appName: String = ""
    /// Apple team id to sign with, or "auto" to let the CLI detect one.
    var team: String = "auto"
    var force: Bool = false              // --force
    /// Advanced flags from Settings. Defaults are all off, so a caller that
    /// never sets them builds exactly the plain conversion.
    var advanced = AdvancedConversionSettings()

    /// Build argv (excluding the leading cli.js path) for a conversion.
    /// `cliVersion` is the installed engine; a flag it predates is left out
    /// rather than sent, since the engine would reject it.
    func conversionArgs(cliVersion: String?) -> [String] {
        var args = [inputPath, "--install", "--team", team]
        if !appName.isEmpty { args += ["--app-name", appName] }
        if force { args.append("--force") }
        args += advancedArgs(cliVersion: cliVersion)
        return args
    }

    private func advancedArgs(cliVersion: String?) -> [String] {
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

    /// Sign with a named Apple team, or let the CLI detect one when there is
    /// nothing to name. Naming it is what stops a Mac with two accounts from
    /// signing with whichever team Xcode cached first.
    mutating func useTeam(_ id: String?) {
        if let id, !id.isEmpty { team = id } else { team = "auto" }
    }

    /// Validation message, or nil if OK to run a conversion.
    func validationError() -> String? {
        if inputPath.isEmpty { return String(localized: "Choose an input (.zip, .crx, or extension folder).") }
        if !FileManager.default.fileExists(atPath: inputPath) {
            return String(localized: "Input path does not exist: \(inputPath)")
        }
        return nil
    }
}
