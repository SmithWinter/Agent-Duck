import Foundation

/// The CLI flags a conversion passes. Every conversion builds, signs and
/// installs, so only what differs between runs lives here.
struct ConvertOptions {
    var inputPath: String = ""
    var appName: String = ""
    /// Apple team id to sign with, "auto" to let the CLI detect one, or
    /// "adhoc" when the user chose ad-hoc signing.
    var team: String = "auto"
    var force: Bool = false              // --force
    /// Advanced flags from Settings. Defaults are all off, so a caller that
    /// never sets them builds exactly the plain conversion.
    var advanced = AdvancedConversionSettings()

    /// The engine request this form describes. `inputPath` replaces the form's
    /// input when a seeded copy of it is what the engine converts.
    func request(inputPath: String? = nil, backgroundLaunch: Bool) -> ConversionRequest {
        ConversionRequest(inputPath: inputPath ?? self.inputPath, appName: appName,
                          team: team, force: force, advanced: advanced,
                          backgroundLaunch: backgroundLaunch)
    }

    /// Sign with a named Apple team or "adhoc", or let the CLI detect a team when
    /// there is nothing to name.
    mutating func useTeam(_ id: String?) {
        team = ConversionRequest.teamArgument(for: id)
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
