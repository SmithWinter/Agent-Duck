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
        /// The signature is readable but no longer matches the bundle: something
        /// changed after it was signed, so the seal is broken.
        case invalidSignature
        /// No readable signature at all.
        case unsigned
        /// The extension's signature is fine, but PlugInKit has no registration
        /// for it, so Safari doesn't list it at all.
        case notRegistered
        /// Registered with PlugInKit at this path, but switched off in Safari's
        /// own extension settings, so it loads but does nothing until the user
        /// turns it on there.
        case disabledInSafari
        /// Safari's own extension: a host app this app didn't build, signed by
        /// its own developer. Nothing here is this app's to repair, so it never
        /// counts as a problem — the row reports it and a re-sign refuses it.
        case native
    }

    enum ResignError: LocalizedError {
        case notConverted(String)
        case commandFailed(tool: String, detail: String)
        case missingSandbox(String)
        case registrationUnconfirmed(String)

        var errorDescription: String? {
            switch self {
            case .notConverted(let name):
                return String(localized: "\(name) is not a converted extension host app, so Agent Duck can't re-sign it.")
            case .commandFailed(let tool, let detail):
                return String(localized: "\(tool) failed: \(detail)")
            case .missingSandbox(let name):
                return String(localized: "\(name) is missing com.apple.security.app-sandbox after signing.")
            case .registrationUnconfirmed(let name):
                return String(localized: "Safari didn't confirm the registration of \(name). Try Fix again.")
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

    /// Per-tool timeouts, mirroring the engine's watchdog. Without them a hung
    /// tool would block its supervisor thread forever and the re-sign would sit
    /// on one step with no loader movement, looking like a frozen UI.
    private static let signTimeout: TimeInterval = 300
    private static let verifyTimeout: TimeInterval = 300
    private static let copyTimeout: TimeInterval = 120
    private static let metadataTimeout: TimeInterval = 60
    private static let identityTimeout: TimeInterval = 30
    private static let registerTimeout: TimeInterval = 30

    /// Seconds the read-back of the swapped-in bundle may take. Every tool the
    /// re-sign runs is stopped when it overruns; that step is in-process Security
    /// API, which cannot be interrupted and has no timeout of its own, so it is
    /// given a deadline rather than trusted to return.
    private static let readBackTimeout: TimeInterval = 15

    // MARK: - Staging sweep

    /// Removes staging folders a killed run left beside the user's apps:
    /// `.vibeduck-resign-*` from a re-sign that died before its `defer`, and
    /// `.vibeduck-install-*` from an engine install that died mid-copy. Only this
    /// app's own dot-folders are touched; the installed apps stay as they are.
    /// `roots` defaults to the real install folders; tests pass temporary ones.
    static func removeStaleStagingFolders(in roots: [URL]? = nil) {
        let fm = FileManager.default
        let folders: [URL]
        if let roots {
            folders = roots
        } else {
            folders = [
                fm.homeDirectoryForCurrentUser.appendingPathComponent("Applications", isDirectory: true),
                URL(fileURLWithPath: "/Applications"),
            ]
        }
        for root in folders {
            guard let entries = try? fm.contentsOfDirectory(atPath: root.path) else { continue }
            for entry in entries where entry.hasPrefix(".vibeduck-resign-") || entry.hasPrefix(".vibeduck-install-") {
                try? fm.removeItem(at: root.appendingPathComponent(entry))
            }
        }
    }

    // MARK: - Re-sign

    /// Signs the app and its extensions with the Apple Development identity, or
    /// ad-hoc when no such identity exists, and returns the signature read back
    /// from the extension Safari loads. Runs off the main thread. `progress`
    /// receives 0…1 as the steps complete, for a percent loader on the sheet.
    static func resign(appPath: String,
                       progress: (@Sendable (Double) -> Void)? = nil) async throws -> SigningAccount.ArtifactSignature? {
        try await ProcessSupervisor.offPool {
            try ExtensionResigner.resignBlocking(appPath: appPath, progress: progress)
        }
    }

    private static func resignBlocking(appPath: String,
                                       progress: (@Sendable (Double) -> Void)? = nil) throws -> SigningAccount.ArtifactSignature? {
        let fm = FileManager.default
        let appURL = URL(fileURLWithPath: appPath)
        let name = appURL.lastPathComponent
        // A native host carries a PlugIns folder too, so its presence proves
        // nothing: an App Store extension used to pass this point and reach a
        // codesign pass that fails on its receipt. The bundle id decides, and it
        // decides before anything is copied, so a refused run leaves the app and
        // its folder exactly as they were.
        guard !ExtensionOrigin.isNative(appAt: appPath) else { throw ResignError.notConverted(name) }
        let plugIns = appURL.appendingPathComponent("Contents/PlugIns")
        guard fm.fileExists(atPath: plugIns.path) else { throw ResignError.notConverted(name) }

        // Ad-hoc is the fallback when no Apple Development certificate exists; the
        // returned signature says which way it went.
        let identity = try developmentIdentity() ?? "-"
        let workDir = fm.temporaryDirectory.appendingPathComponent("vibeduck-resign-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: workDir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: workDir) }

        // Sign a copy and swap it in at the end. Signing in place left a failure
        // halfway through with extensions carrying one signature and the app
        // another, which is worse than not signing at all. The copy sits beside
        // the app so the swap stays on one volume and can be atomic.
        let staging = appURL.deletingLastPathComponent()
            .appendingPathComponent(".vibeduck-resign-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: staging, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: staging) }
        let staged = staging.appendingPathComponent(name, isDirectory: true)
        try checked("/usr/bin/ditto", [appPath, staged.path], timeout: copyTimeout)

        // Extended attributes (quarantine, Finder info) make codesign refuse the bundle.
        try checked("/usr/bin/xattr", ["-cr", staged.path], timeout: metadataTimeout)
        progress?(0.15)

        // Inside-out: each extension is signed before the app that contains it.
        let appexes = appexPaths(in: staged.path)
        for (index, appex) in appexes.enumerated() {
            try signBundle(appex, identity: identity, workDir: workDir)
            progress?(0.15 + 0.35 * Double(index + 1) / Double(max(appexes.count, 1)))
        }
        try signBundle(staged.path, identity: identity, workDir: workDir)
        progress?(0.7)

        try checked(codesign, ["--verify", "--deep", staged.path], timeout: verifyTimeout)

        // Safari hides an extension that isn't sandboxed, so fail here rather than
        // hand back an app that looks signed but won't load.
        for appex in appexes {
            guard sandboxEnabled(in: try entitlementDictionary(of: appex)) else {
                throw ResignError.missingSandbox(URL(fileURLWithPath: appex).lastPathComponent)
            }
        }
        progress?(0.8)

        // Atomic at the filesystem level: either the old app or the new one is in
        // place, never a mix of the two.
        _ = try fm.replaceItemAt(appURL, withItemAt: staged)
        progress?(0.9)

        for appex in appexPaths(in: appPath) {
            // Makes Safari re-read the extension; not fatal when it fails.
            _ = try? run("/usr/bin/pluginkit", ["-a", appex], timeout: registerTimeout)
        }
        _ = try? run(lsregister, ["-f", appPath], timeout: metadataTimeout)
        progress?(1.0)
        return readBack(appPath: appPath)
    }

    /// What the app now installed is signed with, or nil when the read did not
    /// arrive in time. A re-sign whose last step is a call it cannot stop reports
    /// an unknown signature instead of holding a finished run open on it — the
    /// loader sitting at the last step of the first record.
    static func readBack(appPath: String,
                         timeout: TimeInterval = readBackTimeout) -> SigningAccount.ArtifactSignature? {
        let done = DispatchSemaphore(value: 0)
        let box = SignatureBox()
        // A dispatch queue, not a task: this wait must not land on the cooperative
        // pool, whose threads the rest of the app needs to resume its own work.
        DispatchQueue.global(qos: .userInitiated).async {
            box.value = SigningAccount.installedSignature(appPath: appPath)
            done.signal()
        }
        guard done.wait(timeout: .now() + timeout) == .success else { return nil }
        return box.value
    }

    /// Signs one bundle (an extension or the app), keeping its entitlements when
    /// they already switch the sandbox on and merging the Safari set in otherwise.
    private static func signBundle(_ target: String, identity: String, workDir: URL) throws {
        let current = try entitlementDictionary(of: target)
        // Merged, not replaced: a bundle that lost only the sandbox key keeps the
        // rest of its own entitlements.
        let entitlements = sandboxEnabled(in: current)
            ? current
            : current.merging(safariEntitlements) { _, safari in safari }
        let file = workDir.appendingPathComponent("entitlements.plist")
        let data = try PropertyListSerialization.data(fromPropertyList: entitlements,
                                                      format: .xml, options: 0)
        try data.write(to: file)
        try checked(codesign, ["--force", "--sign", identity, "--timestamp=none",
                               "--entitlements", file.path, target], timeout: signTimeout)
    }

    /// The bundle's entitlements as an XML plist. Empty when there are none:
    /// codesign prints nothing for an unsigned bundle, and that is not an error here.
    private static func entitlements(of bundle: String) throws -> String {
        let result = try run(codesign, ["-d", "--entitlements", ":-", bundle], timeout: metadataTimeout)
        return String(decoding: result.stdout, as: UTF8.self)
    }

    /// The bundle's entitlements as a dictionary. Empty when there are none.
    private static func entitlementDictionary(of bundle: String) throws -> [String: Any] {
        let xml = try entitlements(of: bundle)
        guard let data = xml.data(using: .utf8),
              let plist = try? PropertyListSerialization.propertyList(from: data, format: nil),
              let dictionary = plist as? [String: Any]
        else { return [:] }
        return dictionary
    }

    /// True only when the sandbox is switched on. A missing key and an explicit
    /// `false` both mean Safari hides the extension, and the XML text of both
    /// contains the key, which is why this reads the value and not the text.
    private static func sandboxEnabled(in entitlements: [String: Any]) -> Bool {
        (entitlements[sandboxKey] as? Bool) == true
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
        let listing = try run("/usr/bin/security", ["find-identity", "-v", "-p", "codesigning"], timeout: identityTimeout)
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
    /// Internal (not private) so tests can list a fixture app's appexes without
    /// re-deriving the layout.
    static func appexPaths(in appPath: String) -> [String] {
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
        // Whose app this is comes before anything the bundle's signature says. A
        // native host is signed by its own developer, so its signature describes
        // Apple's or an App Store developer's work, not this app's: reporting it
        // as ad-hoc, unsigned or unregistered would hand the user a row they
        // cannot act on, and a re-sign of it is refused anyway.
        if ExtensionOrigin.isNative(appAt: appPath) { return .native }
        guard let appInfo = signingInfo(appPath) else { return .unsigned }
        // A bundle whose contents changed after signing still has a readable
        // signature, so signingInfo alone calls it fine. Only the validity check
        // notices the broken seal.
        guard isSignatureValid(appPath) else { return .invalidSignature }
        var adHoc = isAdHoc(appInfo)
        var registered = true
        let appexes = appexPaths(in: appPath)
        for appex in appexes {
            guard let info = signingInfo(appex) else { return .unsigned }
            guard isSignatureValid(appex) else { return .invalidSignature }
            // Checked before ad-hoc: a missing sandbox is the failure Safari hides for.
            guard hasSandbox(info) else { return .missingSandbox }
            adHoc = adHoc || isAdHoc(info)
            registered = registered && isRegistered(appex)
        }
        // Unregistered is checked before ad-hoc: Safari can't list the extension at
        // all, which is the more basic problem, and registering doesn't depend on the signature.
        if !registered { return .notRegistered }
        // Registered but switched off in Safari's own settings: it loads, but does
        // nothing until the user turns it on there. Only an explicit "off" counts —
        // an unknown state (plist missing or key absent) is treated as on, so a
        // Safari version that stores the switch elsewhere never raises a false pill.
        // The plist is read once per health check, not once per appex: the read
        // sits behind the App Data TCC service, so a multi-extension app would
        // otherwise do one gated open per extension.
        if disabledAppex(in: appexes, plistData: readSafariWebExtensionsPlist()) != nil {
            return .disabledInSafari
        }
        return adHoc ? .adHoc : .ok
    }

    /// True when the bundle's seal still matches its contents. Checks this bundle
    /// only: nested code is signed separately and checked on its own, which is why
    /// `health` walks the extensions as well.
    private static func isSignatureValid(_ path: String) -> Bool {
        var code: SecStaticCode?
        guard SecStaticCodeCreateWithPath(URL(fileURLWithPath: path) as CFURL, [], &code) == errSecSuccess,
              let staticCode = code else { return false }
        return SecStaticCodeCheckValidity(staticCode,
                                          SecCSFlags(rawValue: kSecCSCheckAllArchitectures),
                                          nil) == errSecSuccess
    }

    /// Seconds to wait before re-asking PlugInKit after an empty listing: the plugin
    /// database is rebuilt asynchronously (after boot, an OS update, a rescan), so a
    /// single empty answer can be a rescan window rather than a missing registration.
    private static let registrationRetryDelay: TimeInterval = 2

    /// True when a `pluginkit -m -i` result proves the extension is NOT registered:
    /// a clean exit with an empty listing. A non-zero exit proves nothing — a tool
    /// failure must never show up as a problem — and a non-empty listing proves the
    /// extension is registered. Pure, so tests pin the decision without spawning
    /// pluginkit.
    static func isUnregisteredListing(status: Int32, stdout: Data) -> Bool {
        guard status == 0 else { return false }
        return String(decoding: stdout, as: UTF8.self)
            .trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// The `Path = …` lines of a `pluginkit -mAvvv -i` listing, one per registered
    /// copy. Pure, so tests pin the parsing without spawning pluginkit.
    static func registeredPaths(in output: String) -> [String] {
        registeredRecords(in: output).map(\.path)
    }

    /// One registered copy in a `pluginkit -mAvvv -i` listing: the path it lives at,
    /// and the UUID the daemon assigned that registration. The UUID is what tells
    /// this run's add from a record a previous conversion or re-sign left behind at
    /// the same path. Pure.
    static func registeredRecords(in output: String) -> [(path: String, uuid: String?)] {
        var records: [(path: String, uuid: String?)] = []
        for line in output.split(separator: "\n") {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("Path = ") {
                records.append((path: String(trimmed.dropFirst("Path = ".count)), uuid: nil))
            } else if trimmed.hasPrefix("UUID = "),
                      let last = records.indices.last, records[last].uuid == nil {
                records[last].uuid = String(trimmed.dropFirst("UUID = ".count))
            }
        }
        return records
    }

    /// True when the listing proves THIS copy is registered: the appex's own path
    /// must appear among the registered paths. Matching by path, not by bundle id
    /// alone, so a stale copy at another location can't mask the current install
    /// being unregistered. Symlinks are resolved on both sides (`/var` and
    /// `/private/var` are the same folder). A non-zero tool exit proves nothing and
    /// counts as registered, so a tool failure never shows up as a problem.
    static func isRegisteredCopy(appexPath: String, status: Int32, stdout: Data) -> Bool {
        provesRegistration(appexPath: appexPath, status: status, stdout: stdout)
    }

    /// True when the listing proves the registration **this run** made, rather than
    /// one that was already at the path: a record at the appex's own path whose
    /// UUID is not in `stale` — the records that were there before the run removed
    /// and re-added the appex. `pluginkit -a` answers exit 0 when the record already
    /// exists, without touching it, so a path alone proves nothing after an in-place
    /// swap: the daemon can hand back the record the old signature left behind,
    /// then drop it, and the extension Safari lost stays lost while Fix says it
    /// worked.
    ///
    /// A record the listing gives no UUID for only proves it when `stale` is empty:
    /// with nothing at the path to invalidate, that record is this run's. As
    /// everywhere in this file, a tool that cannot be asked proves nothing and
    /// counts as registered.
    static func provesRegistration(appexPath: String,
                                   status: Int32,
                                   stdout: Data,
                                   stale: Set<String> = []) -> Bool {
        guard status == 0 else { return true }
        let wanted = normalizedPath(appexPath)
        return registeredRecords(in: String(decoding: stdout, as: UTF8.self)).contains { record in
            guard normalizedPath(record.path) == wanted else { return false }
            guard let uuid = record.uuid else { return stale.isEmpty }
            return !stale.contains(uuid)
        }
    }

    /// The UUIDs of the records already registered at this appex's path, read once
    /// before the run re-adds it. A record at another path, or a listing that cannot
    /// be read, says nothing about this copy. Pure.
    static func staleUUIDs(listing: (status: Int32, stdout: Data), appexPath: String) -> Set<String> {
        guard listing.status == 0 else { return [] }
        let wanted = normalizedPath(appexPath)
        return Set(
            registeredRecords(in: String(decoding: listing.stdout, as: UTF8.self))
                .filter { normalizedPath($0.path) == wanted }
                .compactMap(\.uuid)
        )
    }

    private static func normalizedPath(_ path: String) -> String {
        // Decomposed (NFD) on top of symlink resolution: a non-ASCII app name can
        // reach this comparison spelled NFC (our own records) or NFD (pluginkit's
        // listing), and the bytes differ even though it is the same file.
        URL(fileURLWithPath: path).resolvingSymlinksInPath().path
            .decomposedStringWithCanonicalMapping
    }

    /// Where Safari keeps the per-extension on/off switch for web extensions
    /// (macOS 13+): one dictionary entry per extension bundle id. The `Enabled` key
    /// is absent for extensions Safari has never been asked about, so a missing key
    /// means "unknown", not "off".
    static let safariWebExtensionsPlist = NSHomeDirectory()
        + "/Library/Containers/com.apple.Safari/Data/Library/Safari/WebExtensions/Extensions.plist"

    /// Safari's own on/off switch for the extension, read from its plist: true,
    /// false, or nil when the state is unknown (file missing, key absent, or the
    /// plist unreadable). Unknown never counts as a problem. The parsing is pure
    /// when handed the plist bytes, so tests pin it without touching the disk.
    static func safariEnabled(bundleID: String, plistData: Data?) -> Bool? {
        guard let data = plistData,
              let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              let entry = plist[bundleID] as? [String: Any],
              let enabled = entry["Enabled"] as? Bool else { return nil }
        return enabled
    }

    /// Reads Safari's WebExtensions plist from disk, or nil when it can't be read
    /// (TCC denies the open for a process without the App Data grant). Called
    /// once per `health` check; the per-appex switch lookups share the bytes.
    static func readSafariWebExtensionsPlist() -> Data? {
        try? Data(contentsOf: URL(fileURLWithPath: safariWebExtensionsPlist))
    }

    /// The first appex whose Safari switch is explicitly off, or nil when none is.
    /// Takes the plist bytes read once per health check. Pure apart from the
    /// bundle-id lookup, so tests pin it with fixed bytes.
    static func disabledAppex(in appexes: [String], plistData: Data?) -> String? {
        for appex in appexes {
            if let id = Bundle(path: appex)?.bundleIdentifier,
               safariEnabled(bundleID: id, plistData: plistData) == false {
                return appex
            }
        }
        return nil
    }

    /// True when PlugInKit has a registration for THIS copy of the extension.
    /// `pluginkit -mAvvv -i` prints one `Path = …` line per registered copy and the
    /// appex's own path must be among them. A listing that doesn't match is
    /// re-checked once before it counts — the plugin database is rebuilt
    /// asynchronously, so one stale answer can be a rescan window — and an
    /// extension that can't be identified or queried is reported as registered, so
    /// a tool failure never shows up as a problem.
    private static func isRegistered(_ appex: String) -> Bool {
        confirmRegistration(appexPath: appex, attempts: 2, read: { listing(appex) })
    }

    /// One `pluginkit -mAvvv -i` answer for the appex. An appex with no readable
    /// identifier, or a tool that cannot be asked, answers with a failure, which
    /// every caller reads as "proves nothing".
    private static func listing(_ appex: String) -> (status: Int32, stdout: Data) {
        guard let identifier = Bundle(path: appex)?.bundleIdentifier,
              let result = try? run("/usr/bin/pluginkit", ["-mAvvv", "-i", identifier],
                                    timeout: registerTimeout)
        else { return (status: -1, stdout: Data()) }
        return (result.status, result.stdout)
    }

    /// How many read-backs a fix gives the plugin database before the extension
    /// counts as unregistered.
    private static let registrationConfirmAttempts = 3

    /// Polls the listing until it proves the appex's own path is registered,
    /// sleeping between attempts. A read that fails proves nothing and counts as
    /// registered, so a tool failure never reads as "unregistered". The reads are
    /// injected so a test can answer from a scripted list instead of spawning
    /// pluginkit and waiting out the real delays.
    ///
    /// `stale` is what the listing named at the path before this run re-added the
    /// appex, and it is what separates a registration from the record a swap left
    /// behind: see `provesRegistration`. The health check passes nothing, because it
    /// is asking whether the copy is known at all, not who registered it.
    static func confirmRegistration(
        appexPath: String,
        attempts: Int = registrationConfirmAttempts,
        delay: TimeInterval = registrationRetryDelay,
        sleep: (TimeInterval) -> Void = { Thread.sleep(forTimeInterval: $0) },
        stale: Set<String> = [],
        read: () -> (status: Int32, stdout: Data)
    ) -> Bool {
        let attempts = max(attempts, 1)
        for attempt in 0..<attempts {
            let listing = read()
            if provesRegistration(appexPath: appexPath,
                                  status: listing.status,
                                  stdout: listing.stdout,
                                  stale: stale) {
                return true
            }
            if attempt + 1 < attempts { sleep(delay) }
        }
        return false
    }

    /// Refreshes the app in Launch Services, registers its extensions with
    /// PlugInKit, and confirms every one of them, which is what "Fix" does for an
    /// extension Safari doesn't know about. Runs off the main thread.
    static func register(appPath: String) async throws {
        try await ProcessSupervisor.offPool {
            try ExtensionResigner.registerBlocking(appPath: appPath)
        }
    }

    private static func registerBlocking(appPath: String) throws {
        // Launch Services first: the daemon resolves an appex through the app's
        // own record, so an add announced before that record is refreshed sits in
        // the queue unresolved while every tool exits 0. Best-effort, the same as
        // after a re-sign — the appex adds below are what a Fix depends on.
        _ = try? run(lsregister, ["-f", appPath], timeout: metadataTimeout)
        let appexes = appexPaths(in: appPath)
        // A re-sign swaps the bundle in place, so the records the daemon holds for
        // these paths are the ones that signature invalidated — and `pluginkit -a`
        // is a no-op on a record that already exists. Each record is therefore read,
        // removed and remembered before the add, so the read-back below can only be
        // satisfied by a record this run created.
        var stale: [String: Set<String>] = [:]
        for appex in appexes {
            stale[appex] = staleUUIDs(listing: listing(appex), appexPath: appex)
            _ = try? run("/usr/bin/pluginkit", ["-r", appex], timeout: registerTimeout)
            try checked("/usr/bin/pluginkit", ["-a", appex], timeout: registerTimeout)
        }
        // Exit 0 only queues the add, so each appex is read back: a fix that
        // cannot be confirmed is a failure the user has to see, not a success the
        // row keeps claiming.
        for appex in appexes where !confirmRegistration(appexPath: appex,
                                                       stale: stale[appex] ?? [],
                                                       read: { listing(appex) }) {
            throw ResignError.registrationUnconfirmed(URL(fileURLWithPath: appex).lastPathComponent)
        }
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
        guard let entitlements = info[kSecCodeInfoEntitlementsDict as String] as? [String: Any] else {
            return false
        }
        return sandboxEnabled(in: entitlements)
    }

    // MARK: - Processes

    private struct CommandResult {
        let status: Int32
        let stdout: Data
        let stderr: String
    }

    /// Runs a tool and collects its output. The supervisor drains stdout and stderr
    /// concurrently, so a child that fills either pipe first cannot stall. A run that
    /// passes `timeout` is stopped and throws instead of blocking forever.
    @discardableResult
    private static func run(_ tool: String, _ args: [String], timeout: TimeInterval) throws -> CommandResult {
        let result: ProcessResult
        do {
            result = try ProcessSupervisor.shared.runSync(URL(fileURLWithPath: tool), args: args, timeout: timeout)
        } catch is CancellationError {
            // The user gave up, not the tool: that is not a step that failed.
            throw CancellationError()
        } catch {
            throw toolError(tool, error)
        }
        return CommandResult(status: result.exitCode,
                             stdout: result.stdout,
                             stderr: result.stderrText)
    }

    /// The error a tool that never ran or never answered reports. The supervisor
    /// names no tool in its own message, so without this the alert a stopped re-sign
    /// shows says "The process didn't finish within 300 seconds" and leaves the user
    /// to guess which of copy, sign, verify or swap hung — the one thing they could
    /// act on.
    static func toolError(_ tool: String, _ error: Error) -> Error {
        ResignError.commandFailed(tool: (tool as NSString).lastPathComponent,
                                  detail: error.localizedDescription)
    }

    /// Runs a tool that must succeed; a non-zero exit becomes an error carrying its stderr.
    private static func checked(_ tool: String, _ args: [String], timeout: TimeInterval) throws {
        let result = try run(tool, args, timeout: timeout)
        guard result.status == 0 else {
            let detail = result.stderr.trimmingCharacters(in: .whitespacesAndNewlines)
            throw ResignError.commandFailed(
                tool: (tool as NSString).lastPathComponent,
                detail: detail.isEmpty ? "exit status \(result.status)" : detail)
        }
    }
}

/// Carries a finished signature back from the queue that read it to the thread
/// that gave up waiting for it, or nil when nothing was read.
private final class SignatureBox: @unchecked Sendable {
    var value: SigningAccount.ArtifactSignature?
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
