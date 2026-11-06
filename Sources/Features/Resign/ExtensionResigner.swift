import Foundation
import Security
import CryptoKit
import AppKit

/// Re-signs converted Safari extension host apps with an Apple Development
/// identity. Mirrors scripts/re-sign.sh step for step: the same inside-out
/// order, the same entitlement rules, and the same checks before it reports
/// success.
enum ExtensionResigner {
    enum Health: String, Equatable {
        /// Team-signed, and every extension is sandboxed.
        case ok
        /// Ad-hoc signed: Safari turns the extension off every time it quits.
        case adHoc
        /// An extension lost com.apple.security.app-sandbox, so Safari hides it.
        case missingSandbox
        /// No readable signature at all.
        case unsigned
        /// The extension's signature is fine, but PlugInKit has no registration
        /// for it, so Safari doesn't list it at all.
        case notRegistered
    }

    enum ResignError: LocalizedError {
        case notConverted(String)
        case commandFailed(tool: String, detail: String)
        case missingSandbox(String)

        var errorDescription: String? {
            switch self {
            case .notConverted(let name):
                return String(localized: "\(name) is not a converted extension host app (no Contents/PlugIns).")
            case .commandFailed(let tool, let detail):
                return String(localized: "\(tool) failed: \(detail)")
            case .missingSandbox(let name):
                return String(localized: "\(name) is missing com.apple.security.app-sandbox after signing.")
            }
        }
    }

    private static let sandboxKey = "com.apple.security.app-sandbox"

    /// The entitlements Safari needs when a bundle has lost its own.
    private static let safariEntitlements: [String: Any] = [
        "com.apple.security.app-sandbox": true,
        "com.apple.security.files.user-selected.read-only": true,
        "com.apple.security.network.client": true,
    ]

    private static let codesign = "/usr/bin/codesign"
    private static let lsregister = "/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"

    // MARK: - Re-sign

    /// Signs the app and its extensions with the Apple Development identity, or
    /// ad-hoc when no such identity exists, and returns the signature read back
    /// from the extension Safari loads. Runs off the main thread.
    static func resign(appPath: String) async throws -> SigningAccount.ArtifactSignature? {
        try await Task.detached(priority: .userInitiated) {
            try ExtensionResigner.resignBlocking(appPath: appPath)
        }.value
    }

    private static func resignBlocking(appPath: String) throws -> SigningAccount.ArtifactSignature? {
        let fm = FileManager.default
        let name = URL(fileURLWithPath: appPath).lastPathComponent
        let plugIns = URL(fileURLWithPath: appPath).appendingPathComponent("Contents/PlugIns")
        guard fm.fileExists(atPath: plugIns.path) else { throw ResignError.notConverted(name) }

        // Ad-hoc is the fallback when no Apple Development certificate exists; the
        // returned signature says which way it went.
        let identity = try developmentIdentity() ?? "-"
        let workDir = fm.temporaryDirectory.appendingPathComponent("vibeduck-resign-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: workDir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: workDir) }

        // Extended attributes (quarantine, Finder info) make codesign refuse the bundle.
        try checked("/usr/bin/xattr", ["-cr", appPath])

        // Inside-out: each extension is signed before the app that contains it.
        let appexes = appexPaths(in: appPath)
        for appex in appexes {
            try signBundle(appex, identity: identity, workDir: workDir)
            // Makes Safari re-read the extension; not fatal when it fails.
            _ = try? run("/usr/bin/pluginkit", ["-a", appex])
        }
        try signBundle(appPath, identity: identity, workDir: workDir)

        try checked(codesign, ["--verify", "--deep", appPath])

        // Safari hides an extension that isn't sandboxed, so fail here rather than
        // hand back an app that looks signed but won't load.
        for appex in appexes {
            guard try entitlements(of: appex).contains(sandboxKey) else {
                throw ResignError.missingSandbox(URL(fileURLWithPath: appex).lastPathComponent)
            }
        }

        _ = try? run(lsregister, ["-f", appPath])
        return SigningAccount.installedSignature(appPath: appPath)
    }

    /// Signs one bundle (an extension or the app), keeping its entitlements when
    /// they already include the sandbox and restoring the Safari set otherwise.
    private static func signBundle(_ target: String, identity: String, workDir: URL) throws {
        let current = try entitlements(of: target)
        let file = workDir.appendingPathComponent("entitlements.plist")
        if current.contains(sandboxKey) {
            try current.write(to: file, atomically: true, encoding: .utf8)
        } else {
            let data = try PropertyListSerialization.data(fromPropertyList: safariEntitlements,
                                                          format: .xml, options: 0)
            try data.write(to: file)
        }
        try checked(codesign, ["--force", "--sign", identity, "--timestamp=none",
                               "--entitlements", file.path, target])
    }

    /// The bundle's entitlements as an XML plist. Empty when there are none:
    /// codesign prints nothing for an unsigned bundle, and that is not an error here.
    private static func entitlements(of bundle: String) throws -> String {
        let result = try run(codesign, ["-d", "--entitlements", ":-", bundle])
        return String(decoding: result.stdout, as: UTF8.self)
    }

    /// The Apple Development identity to sign with, or nil when there is none.
    /// Prefers a certificate whose team is the one the app signs with; otherwise
    /// the first identity codesign would accept, as the script does.
    private static func developmentIdentity() throws -> String? {
        let valid = try validIdentityHashes()
        guard !valid.isEmpty else { return nil }
        let preferredTeam = SigningAccount.signingTeam()?.id
        let teams = teamsByIdentityHash()
        if let preferredTeam, let match = valid.first(where: { teams[$0] == preferredTeam }) {
            return match
        }
        return valid[0]
    }

    /// SHA-1 hashes of the valid Apple Development identities, in `security` order.
    private static func validIdentityHashes() throws -> [String] {
        let listing = try run("/usr/bin/security", ["find-identity", "-v", "-p", "codesigning"])
        let text = String(decoding: listing.stdout, as: UTF8.self)
        let notHex = CharacterSet(charactersIn: "0123456789ABCDEF").inverted
        return text.split(separator: "\n")
            .filter { $0.contains("Apple Development") }
            .compactMap { line in line.components(separatedBy: notHex).first { $0.count == 40 } }
    }

    /// Team id per identity hash, read from each certificate's subject OU.
    private static func teamsByIdentityHash() -> [String: String] {
        let query: [String: Any] = [
            kSecClass as String: kSecClassIdentity,
            kSecMatchLimit as String: kSecMatchLimitAll,
            kSecReturnRef as String: true,
        ]
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let identities = result as? [SecIdentity] else { return [:] }

        var teams: [String: String] = [:]
        for identity in identities {
            var certRef: SecCertificate?
            guard SecIdentityCopyCertificate(identity, &certRef) == errSecSuccess,
                  let cert = certRef,
                  let team = SigningAccount.subjectOrganizationalUnit(cert) else { continue }
            // `security find-identity` names identities by the SHA-1 of the DER certificate.
            let der = SecCertificateCopyData(cert) as Data
            let hash = Insecure.SHA1.hash(data: der).map { String(format: "%02X", $0) }.joined()
            teams[hash] = team
        }
        return teams
    }

    /// Every extension in the app's PlugIns folder, in the same order the script's glob uses.
    private static func appexPaths(in appPath: String) -> [String] {
        let plugIns = URL(fileURLWithPath: appPath).appendingPathComponent("Contents/PlugIns", isDirectory: true)
        let names = (try? FileManager.default.contentsOfDirectory(atPath: plugIns.path)) ?? []
        return names.filter { $0.hasSuffix(".appex") }.sorted()
            .map { plugIns.appendingPathComponent($0).path }
    }

    // MARK: - Health

    /// The state of an installed app as Safari will see it. Reads the signatures
    /// in-process rather than spawning codesign, so it is cheap enough to call per row.
    /// Reads signatures in-process; the registration check spawns `pluginkit`, so
    /// call this off the main thread.
    static func health(appPath: String) -> Health {
        guard let appInfo = signingInfo(appPath) else { return .unsigned }
        var adHoc = isAdHoc(appInfo)
        var registered = true
        for appex in appexPaths(in: appPath) {
            guard let info = signingInfo(appex) else { return .unsigned }
            // Checked before ad-hoc: a missing sandbox is the failure Safari hides for.
            guard hasSandbox(info) else { return .missingSandbox }
            adHoc = adHoc || isAdHoc(info)
            registered = registered && isRegistered(appex)
        }
        // Unregistered is checked before ad-hoc: Safari can't list the extension at
        // all, which is the more basic problem, and registering doesn't depend on the signature.
        if !registered { return .notRegistered }
        return adHoc ? .adHoc : .ok
    }

    /// True when PlugInKit has a registration for the extension. `pluginkit -m -i`
    /// prints a line per registered copy and nothing for an unknown identifier. An
    /// extension that can't be identified or queried is reported as registered, so
    /// a tool failure never shows up as a problem.
    private static func isRegistered(_ appex: String) -> Bool {
        guard let identifier = Bundle(path: appex)?.bundleIdentifier,
              let listing = try? run("/usr/bin/pluginkit", ["-m", "-i", identifier]) else { return true }
        return !String(decoding: listing.stdout, as: UTF8.self)
            .trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// Registers the app's extensions with PlugInKit and re-reads the app in Launch
    /// Services, which is what "Fix" does for an extension Safari doesn't know about.
    /// Runs off the main thread.
    static func register(appPath: String) async throws {
        try await Task.detached(priority: .userInitiated) {
            try ExtensionResigner.registerBlocking(appPath: appPath)
        }.value
    }

    private static func registerBlocking(appPath: String) throws {
        for appex in appexPaths(in: appPath) {
            try checked("/usr/bin/pluginkit", ["-a", appex])
        }
        // Launch Services is best-effort, the same as after a re-sign.
        _ = try? run(lsregister, ["-f", appPath])
    }

    /// The signing dictionary for a bundle, or nil when it is unreadable or has no
    /// CodeDirectory (unsigned).
    private static func signingInfo(_ path: String) -> [String: Any]? {
        var code: SecStaticCode?
        guard SecStaticCodeCreateWithPath(URL(fileURLWithPath: path) as CFURL, [], &code) == errSecSuccess,
              let staticCode = code else { return nil }
        var infoRef: CFDictionary?
        guard SecCodeCopySigningInformation(staticCode, SecCSFlags(rawValue: kSecCSSigningInformation),
                                            &infoRef) == errSecSuccess,
              let info = infoRef as? [String: Any],
              info[kSecCodeInfoFlags as String] != nil else { return nil }
        return info
    }

    private static func isAdHoc(_ info: [String: Any]) -> Bool {
        guard let flags = info[kSecCodeInfoFlags as String] as? UInt32 else { return false }
        return flags & SecCodeSignatureFlags.adhoc.rawValue != 0
    }

    private static func hasSandbox(_ info: [String: Any]) -> Bool {
        let entitlements = info[kSecCodeInfoEntitlementsDict as String] as? [String: Any]
        return entitlements?[sandboxKey] != nil
    }

    // MARK: - Processes

    private struct CommandResult {
        let status: Int32
        let stdout: Data
        let stderr: String
    }

    /// Runs a tool and collects its output. Reads both pipes before waiting so a
    /// full buffer cannot stall the child.
    @discardableResult
    private static func run(_ tool: String, _ args: [String]) throws -> CommandResult {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: tool)
        process.arguments = args
        let stdout = Pipe()
        let stderr = Pipe()
        process.standardOutput = stdout
        process.standardError = stderr
        try process.run()
        let outData = stdout.fileHandleForReading.readDataToEndOfFile()
        let errData = stderr.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return CommandResult(status: process.terminationStatus,
                             stdout: outData,
                             stderr: String(decoding: errData, as: UTF8.self))
    }

    /// Runs a tool that must succeed; a non-zero exit becomes an error carrying its stderr.
    private static func checked(_ tool: String, _ args: [String]) throws {
        let result = try run(tool, args)
        guard result.status == 0 else {
            let detail = result.stderr.trimmingCharacters(in: .whitespacesAndNewlines)
            throw ResignError.commandFailed(
                tool: (tool as NSString).lastPathComponent,
                detail: detail.isEmpty ? "exit status \(result.status)" : detail)
        }
    }
}

/// Outcome alerts for re-signing, shown after the work has finished.
@MainActor
enum ResignReport {
    static let adHocNote = String(localized: "Signed ad-hoc: no Apple Development certificate found. Safari only loads it while Allow Unsigned Extensions is on.")

    static func failure(name: String, error: Error) {
        show(style: .warning, title: String(localized: "Couldn't re-sign \(name)"),
             text: error.localizedDescription)
    }

    static func adHocNotice(name: String) {
        show(style: .warning, title: String(localized: "Re-signed \(name)"), text: adHocNote)
    }

    /// Only shown when a fix failed; a clean fix pass is confirmed by the banner going away.
    static func fixFailures(_ failures: [(name: String, error: Error)]) {
        guard !failures.isEmpty else { return }
        let lines = failures.map { "\($0.name): \($0.error.localizedDescription)" }
        let title = failures.count == 1
            ? String(localized: "Couldn't fix 1 extension")
            : String(localized: "Couldn't fix \(failures.count) extensions")
        show(style: .warning,
             title: title,
             text: lines.joined(separator: "\n\n"))
    }

    static func summary(signed: Int, adHoc: Int, failures: [(name: String, error: Error)]) {
        var lines = [String(localized: "\(signed) signed with Apple Development, \(adHoc) signed ad-hoc, \(failures.count) failed")]
        if adHoc > 0 { lines.append(adHocNote) }
        lines += failures.map { "\($0.name): \($0.error.localizedDescription)" }
        show(style: failures.isEmpty ? .informational : .warning,
             title: String(localized: "Re-signing finished"),
             text: lines.joined(separator: "\n\n"))
    }

    private static func show(style: NSAlert.Style, title: String, text: String) {
        let alert = NSAlert()
        alert.alertStyle = style
        alert.messageText = title
        alert.informativeText = text
        alert.runModal()
    }
}
