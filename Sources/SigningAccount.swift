import Foundation
import Security
import CryptoKit

/// Which kind of Apple account this Mac signs with: a free Apple ID or a paid
/// Developer Program membership. On a Mac holding both, conversions sign with
/// the paid one.
enum SigningAccount: String, Codable {
    /// A free Apple ID. Xcode calls it a personal team.
    case free
    /// A paid Apple Developer Program membership.
    case paid

    // MARK: - Which team signs, and what kind it is

    /// A team this Mac might sign with. `account` is nil when whatever named the
    /// team can't tell a free Apple ID from a paid membership.
    struct Team: Hashable, Identifiable {
        let id: String
        let account: SigningAccount?
    }

    /// Every team this Mac can sign with, best first — index 0 is the team
    /// automatic detection would land on. The app hands the chosen id back as
    /// `--team <id>`, so once there is a list the picker and the signing step
    /// cannot disagree about which account signed.
    ///
    /// A team id lying on disk is not proof this Mac can sign for it. Profiles
    /// outlive the account that installed them, and installers drop profiles for
    /// their own vendor's team, so the CLI stopped letting a profile nominate a
    /// team (its issue #15: every build died on "No Account for Team"). The
    /// account cache has the same flaw — it can name a team whose certificate
    /// was never installed — so only the keychain nominates; the cache and the
    /// profiles pick between the teams the keychain can actually sign with.
    ///
    /// Priority: certificate-backed teams first, paid memberships ahead of
    /// personal ones. An empty list means this Mac holds no signing identity,
    /// and the caller then passes "auto" so the engine signs ad-hoc — strictly
    /// the last resort, never a choice alongside a real team.
    static func availableTeams() -> [Team] {
        merge(cached: cachedTeams(), certs: certificateTeams(), provisioned: provisionedTeams())
    }

    /// The list itself, kept free of IO so it can be asserted against the cases
    /// that matter (a Mac holding a personal team and a paid one, a profile
    /// choosing among certificates).
    static func merge(cached: [Team], certs: [Team], provisioned: [Team]) -> [Team] {
        var ordered: [Team] = []
        if let best = pick(cached: cached, certs: certs, provisioned: provisioned) {
            ordered.append(best)
        }
        // Then every other team the keychain can sign with. The account cache
        // and profiles stay out of the list for the same reason they can't
        // nominate: they name teams this Mac may hold no identity for, and
        // offering one is offering the engine a `--team` it must hard-fail on.
        for team in certs where !ordered.contains(where: { $0.id == team.id }) {
            ordered.append(team)
        }
        // A team is often named by two sources and classified by only one, so
        // the free/paid verdict is pooled across all three rather than taken
        // from whichever source happened to list it first.
        let known = cached + certs + provisioned
        let classified = ordered.map { team in
            Team(id: team.id,
                 account: team.account
                     ?? known.first { $0.id == team.id && $0.account != nil }?.account)
        }
        // A paid membership signs ahead of a personal team, so the list leads
        // with it. Ad-hoc signing is never in this list: with no signable team
        // the list is empty and the caller passes "auto", which is where
        // ad-hoc signing lives — strictly the last resort.
        var paid: [Team] = []
        var rest: [Team] = []
        for team in classified {
            if team.account == .paid { paid.append(team) } else { rest.append(team) }
        }
        return paid + rest
    }

    /// The pick itself, kept free of IO so it can be asserted against the cases
    /// that matter (a stale cache naming a team with no identity, a profile
    /// choosing among certificates).
    static func pick(cached: [Team],
                     certs: @autoclosure () -> [Team],
                     provisioned: @autoclosure () -> [Team]) -> Team? {
        let certs = certs()
        // The keychain decides: a signing identity always carries its private
        // key, so every team it names can actually sign. With none, there is no
        // team to hand the engine as `--team <id>` — the caller passes "auto"
        // and the engine signs ad-hoc instead of dying on a cached id.
        guard let firstCert = certs.first else { return nil }
        // A paid membership signs ahead of a personal team whatever source named
        // the teams, so the free/paid verdict is pooled across all three before
        // comparing.
        let known = cached + certs + provisioned()
        func verdict(of team: Team) -> SigningAccount? {
            team.account ?? known.first { $0.id == team.id && $0.account != nil }?.account
        }
        if let paid = certs.first(where: { verdict(of: $0) == .paid }) {
            return Team(id: paid.id, account: .paid)
        }
        // The account cache may pick among the signable teams and carries
        // Apple's own free/paid verdict, but it can no longer answer alone: a
        // cached id with no certificate behind it is not signable.
        if let cached = cached.first(where: { c in certs.contains(where: { $0.id == c.id }) }) {
            return Team(id: cached.id,
                        account: cached.account ?? certs.first { $0.id == cached.id }?.account)
        }
        // Newest profile first, so when the keychain holds several teams the
        // pick is the one most recently provisioned for.
        if let profiled = provisioned().first(where: { p in certs.contains { $0.id == p.id } }) {
            // Either source may be the one that knows the class: a profile knows
            // it from its own validity span, a certificate only from its class.
            return Team(id: profiled.id,
                        account: profiled.account ?? certs.first { $0.id == profiled.id }?.account)
        }
        return certs[0]
    }

    /// The team a build signs with: a paid membership ahead of a personal team,
    /// so a Mac holding both doesn't sign with whichever one Xcode happened to
    /// cache first.
    static func signingTeam(from teams: [Team]) -> Team? {
        teams.first { $0.account == .paid } ?? teams.first
    }

    /// Same, detected fresh.
    static func signingTeam() -> Team? { signingTeam(from: availableTeams()) }

    /// Teams Xcode caches once an account is added, in the order the CLI reads
    /// them. Two keys across two domains: current Xcode writes
    /// IDEProvisioningTeamByIdentifier, older versions and xcodebuild itself
    /// write IDEProvisioningTeams, and the xcodebuild domain is sometimes
    /// populated when the Xcode one is not. Which combination exists varies by
    /// Xcode version, and all four are cheap `defaults` reads.
    static func cachedTeams() -> [Team] {
        var found: [Team] = []
        for domain in ["com.apple.dt.Xcode", "com.apple.dt.xcodebuild"] {
            for key in ["IDEProvisioningTeamByIdentifier", "IDEProvisioningTeams"] {
                guard let dump = shellOutput("/usr/bin/defaults", ["read", domain, key]) else {
                    continue
                }
                for team in teams(inTeamDump: dump)
                where !found.contains(where: { $0.id == team.id }) {
                    found.append(team)
                }
            }
        }
        return found
    }

    /// Either half of a team-cache entry: Apple's free/paid verdict, or a team
    /// id. Matched in one pattern so the two can be paired as they appear —
    /// `defaults` prints an entry's keys alphabetically, which puts
    /// isFreeProvisioningTeam ahead of the teamID it describes, whatever other
    /// keys (isEnterprise, isMemberOfProgram…) Xcode writes between them.
    ///
    /// Built once. The pattern is a literal, so it cannot actually fail to
    /// compile, but `try?` keeps a crash out of a purely diagnostic path.
    private static let teamCacheField = try? NSRegularExpression(
        // The boundary after the 10 chars keeps a longer token from being
        // truncated into a wrong-but-plausible id; a real team id is exactly 10.
        pattern: #"isFreeProvisioningTeam\s*=\s*([01])|teamID\s*=\s*"?([A-Z0-9]{10})(?![A-Z0-9])"?"#)

    /// Teams in a `defaults read` dump of Xcode's team cache, in the order they
    /// appear — the CLI signs with the first, so that order is the pick. A
    /// verdict belongs to the next id only, so a Mac holding a personal team and
    /// a paid one classifies each correctly instead of smearing the first flag
    /// across both.
    static func teams(inTeamDump dump: String) -> [Team] {
        guard let regex = teamCacheField else { return [] }
        var found: [Team] = []
        var pending: SigningAccount?
        regex.enumerateMatches(in: dump, range: NSRange(dump.startIndex..., in: dump)) { m, _, _ in
            guard let m else { return }
            if let flag = Range(m.range(at: 1), in: dump) {
                pending = dump[flag] == "0" ? .paid : .free
                return
            }
            guard let id = Range(m.range(at: 2), in: dump) else { return }
            let team = Team(id: String(dump[id]), account: pending)
            pending = nil
            if !found.contains(where: { $0.id == team.id }) { found.append(team) }
        }
        return found
    }

    /// Certificate classes that carry a team id in the subject OU, best first.
    /// The development ones lead because that's what the build asks for, but a
    /// paid account that only ever signed notarized releases has nothing but a
    /// Developer ID cert, and reading the team off that beats telling the user
    /// they have no Apple account.
    private static let signingCertClasses = [
        "Apple Development",
        "Mac Developer",
        "Apple Distribution",
        "iPhone Developer",
        "Developer ID Application",
        "3rd Party Mac Developer Application",
    ]

    /// Classes Apple issues only to a paid Developer Program membership. A
    /// personal team never gets one, so any of these settles the account class
    /// even when Xcode's cache is empty. "Apple Development" says nothing —
    /// free and paid accounts both get those.
    private static let paidOnlyCertClasses: Set<String> = [
        "Apple Distribution",
        "Developer ID Application",
        "3rd Party Mac Developer Application",
    ]

    /// Teams read off the signing certificates in the keychain, best cert class
    /// first. The certificate is the most authoritative source of "can this Mac
    /// sign at all": it's what codesign consumes, and Apple puts the team id in
    /// the subject's OU. Identities always carry a private key, and expired
    /// certificates are dropped, so every id here is one that can still sign.
    static func certificateTeams() -> [Team] {
        let query: [String: Any] = [
            kSecClass as String: kSecClassIdentity,
            kSecMatchLimit as String: kSecMatchLimitAll,
            kSecReturnRef as String: true,
        ]
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let identities = result as? [SecIdentity] else { return [] }

        // Rank per team, plus whether any of its certs is one only a paid
        // membership can hold: the same team can appear as both an Apple
        // Development cert (class unknown) and a Developer ID one (paid).
        var rank: [String: Int] = [:]
        var paid: Set<String> = []
        for identity in identities {
            var certRef: SecCertificate?
            guard SecIdentityCopyCertificate(identity, &certRef) == errSecSuccess,
                  let cert = certRef,
                  let name = SecCertificateCopySubjectSummary(cert) as String?,
                  let index = signingCertClasses.firstIndex(where: { name.hasPrefix($0) }),
                  !isExpired(cert),
                  let team = subjectOrganizationalUnit(cert) else { continue }
            if paidOnlyCertClasses.contains(signingCertClasses[index]) { paid.insert(team) }
            rank[team] = min(rank[team] ?? index, index)
        }
        return rank.sorted { ($0.value, $0.key) < ($1.value, $1.key) }
            .map { Team(id: $0.key, account: paid.contains($0.key) ? .paid : nil) }
    }

    /// The team id Apple writes into a signing certificate's subject OU.
    static func subjectOrganizationalUnit(_ cert: SecCertificate) -> String? {
        guard let values = SecCertificateCopyValues(cert, [kSecOIDX509V1SubjectName] as CFArray, nil)
                as? [String: Any],
              let subject = values[kSecOIDX509V1SubjectName as String] as? [String: Any],
              let fields = subject["value"] as? [[String: Any]] else { return nil }
        let ou = kSecOIDOrganizationalUnitName as String
        return fields.first { $0["label"] as? String == ou }?["value"] as? String
    }

    /// True when the certificate's validity has run out.
    private static func isExpired(_ cert: SecCertificate) -> Bool {
        guard let expires = notAfter(cert) else { return false }
        return expires < Date()
    }

    /// When the certificate's validity ends. `SecCertificateCopyValues` hands the
    /// date back as seconds since the reference date.
    private static func notAfter(_ cert: SecCertificate) -> Date? {
        guard let values = SecCertificateCopyValues(cert, [kSecOIDX509V1ValidityNotAfter] as CFArray, nil)
                as? [String: Any],
              let field = values[kSecOIDX509V1ValidityNotAfter as String] as? [String: Any],
              let seconds = field["value"] as? Double else { return nil }
        return Date(timeIntervalSinceReferenceDate: seconds)
    }

    /// An Apple Development certificate, with its team, expiry and SHA-1 (the name
    /// `security find-identity` uses for it).
    typealias DevelopmentCertificate = (teamID: String?, expires: Date, sha1: String)

    /// The Apple Development certificate the app signs with, and when it runs out.
    /// Picks the way `ExtensionResigner` does — a certificate for the team the app
    /// signs with, else the first valid one — but keeps expired certificates too,
    /// so an expiry can be reported. When every certificate has expired, the one
    /// that expired last is returned. Reads the keychain and runs `defaults`, so
    /// call it off the main thread.
    static func developmentCertificateExpiry() -> DevelopmentCertificate? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassIdentity,
            kSecMatchLimit as String: kSecMatchLimitAll,
            kSecReturnRef as String: true,
        ]
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let identities = result as? [SecIdentity] else { return nil }

        var candidates: [DevelopmentCertificate] = []
        for identity in identities {
            var certRef: SecCertificate?
            guard SecIdentityCopyCertificate(identity, &certRef) == errSecSuccess,
                  let cert = certRef,
                  let name = SecCertificateCopySubjectSummary(cert) as String?,
                  name.hasPrefix("Apple Development"),
                  let expires = notAfter(cert) else { continue }
            let der = SecCertificateCopyData(cert) as Data
            let sha1 = Insecure.SHA1.hash(data: der).map { String(format: "%02X", $0) }.joined()
            candidates.append((subjectOrganizationalUnit(cert), expires, sha1))
        }

        let now = Date()
        let valid = candidates.filter { $0.expires > now }
        if !valid.isEmpty {
            let team = signingTeam()?.id
            return valid.first { team != nil && $0.teamID == team } ?? valid[0]
        }
        return candidates.max { $0.expires < $1.expires }
    }

    /// Where Xcode downloads provisioning profiles: Xcode 16+ first, then the
    /// location older versions used.
    private static let provisioningProfileDirs = [
        "Library/Developer/Xcode/UserData/Provisioning Profiles",
        "Library/MobileDevice/Provisioning Profiles",
    ]

    /// Teams named by the provisioning profiles on disk, newest profile first —
    /// that order is what makes the most recently provisioned team win. Each
    /// profile also dates itself, which classifies its team without asking
    /// Xcode: Apple issues a personal team a seven-day profile.
    static func provisionedTeams() -> [Team] {
        let home = FileManager.default.homeDirectoryForCurrentUser
        var profiles: [(url: URL, modified: Date)] = []
        for dir in provisioningProfileDirs {
            let dirURL = home.appendingPathComponent(dir)
            guard let names = try? FileManager.default
                .contentsOfDirectory(atPath: dirURL.path) else { continue }
            for name in names
            where name.hasSuffix(".provisionprofile") || name.hasSuffix(".mobileprovision") {
                let url = dirURL.appendingPathComponent(name)
                let modified = (try? FileManager.default
                    .attributesOfItem(atPath: url.path)[.modificationDate] as? Date) ?? nil
                profiles.append((url, modified ?? .distantPast))
            }
        }
        var found: [Team] = []
        for profile in profiles.sorted(by: { $0.modified > $1.modified }) {
            guard let plist = profilePlist(at: profile.url),
                  let id = profileTeamID(in: plist),
                  !found.contains(where: { $0.id == id }) else { continue }
            found.append(Team(id: id, account: profileAccount(in: plist)))
        }
        return found
    }

    /// The team a profile is issued to. TeamIdentifier is the modern key;
    /// profiles cut before Xcode 6 carry only ApplicationIdentifierPrefix, whose
    /// single element is the same id, and the entitlement spelling covers the
    /// rest.
    private static func profileTeamID(in plist: [String: Any]) -> String? {
        let entitlements = plist["Entitlements"] as? [String: Any]
        let candidates = [
            (plist["TeamIdentifier"] as? [String])?.first,
            (plist["ApplicationIdentifierPrefix"] as? [String])?.first,
            entitlements?["com.apple.developer.team-identifier"] as? String,
        ]
        return candidates.compactMap { $0 }
            .first { $0.count == 10 && $0.allSatisfy { $0.isUppercase || $0.isNumber } }
    }

    /// The account class behind a profile, from how long Apple made it valid.
    private static func profileAccount(in plist: [String: Any]) -> SigningAccount? {
        guard let created = plist["CreationDate"] as? Date,
              let expires = plist["ExpirationDate"] as? Date else { return nil }
        return account(profileSpan: expires.timeIntervalSince(created))
    }

    /// Classify a provisioning profile by its validity span. Apple gives a
    /// personal team seven days and a paid membership a year (a Mac Team profile
    /// runs far longer), so anything past a month is paid.
    static func account(profileSpan span: TimeInterval) -> SigningAccount {
        span >= 30 * 24 * 3600 ? .paid : .free
    }

    // MARK: - How a build actually came out

    /// The signature on a converted extension, read back off the bundle Safari
    /// loads rather than predicted from what the run asked for.
    struct ArtifactSignature: Equatable {
        /// Ad-hoc: Safari disables the extension every time it quits.
        let adHoc: Bool
        /// The team the bundle carries, when it carries one.
        let teamID: String?
    }

    /// What a finished build produced: whether Safari will turn the extension
    /// off on every quit.
    struct Build: Equatable {
        let adHoc: Bool
    }

    /// Inspect a build that just landed. The CLI (1.11.4 and up) finishes a run
    /// ad-hoc when the team it detected turns out to be unable to sign, instead
    /// of throwing the conversion away — so a successful run can still leave an
    /// artifact with no Apple signature at all. Read the artifact rather than
    /// trusting what the run asked for.
    static func inspectBuild(installedAppPath: String?) -> Build {
        guard let appPath = installedAppPath else { return Build(adHoc: false) }
        // Every extension, not just the first one the folder happens to list.
        // `ExtensionResigner.health` walks them all, and the two must not disagree
        // about the same app: the optimistic answer is the one the user sees right
        // after a conversion. Sorted, so the result does not depend on directory order.
        let appexes = appexBundles(inApp: appPath)
        let targets = appexes.isEmpty ? [URL(fileURLWithPath: appPath)] : appexes
        return Build(adHoc: targets.contains { signature(of: $0)?.adHoc == true })
    }

    /// How the installed extension is signed, or nil when nothing readable is
    /// there. Reads the .appex Safari loads, not just its container app: the
    /// container is what the user double-clicks, but the extension is the bundle
    /// Safari refuses when the signature is wrong.
    static func installedSignature(appPath: String) -> ArtifactSignature? {
        signature(of: extensionBundle(inApp: appPath))
    }

    /// How `bundle` is signed, read from the code signature itself. Internal so the
    /// ad-hoc rule is checked against a real signed artifact, not a copy of it.
    static func signature(of bundle: URL) -> ArtifactSignature? {
        var staticCode: SecStaticCode?
        guard SecStaticCodeCreateWithPath(bundle as CFURL, [], &staticCode) == errSecSuccess,
              let code = staticCode else { return nil }
        var infoRef: CFDictionary?
        guard SecCodeCopySigningInformation(code, SecCSFlags(rawValue: kSecCSSigningInformation),
                                            &infoRef) == errSecSuccess,
              let info = infoRef as? [String: Any] else { return nil }
        let team = info[kSecCodeInfoTeamIdentifier as String] as? String
        guard let flags = info[kSecCodeInfoFlags as String] as? UInt32 else {
            // No CodeDirectory at all: unsigned, which Safari won't load either.
            return team == nil ? nil : ArtifactSignature(adHoc: false, teamID: team)
        }
        let adHoc = flags & SecCodeSignatureFlags.adhoc.rawValue != 0
        return ArtifactSignature(adHoc: adHoc, teamID: team)
    }

    /// Every .appex inside the built app, sorted by name.
    private static func appexBundles(inApp appPath: String) -> [URL] {
        let plugIns = URL(fileURLWithPath: appPath).appendingPathComponent("Contents/PlugIns")
        let contents = (try? FileManager.default.contentsOfDirectory(atPath: plugIns.path)) ?? []
        return contents.filter { $0.hasSuffix(".appex") }.sorted()
            .map { plugIns.appendingPathComponent($0) }
    }

    /// The bundle Safari actually loads: the .appex inside the built app, or the
    /// app itself when there is none to find.
    private static func extensionBundle(inApp appPath: String) -> URL {
        appexBundles(inApp: appPath).first ?? URL(fileURLWithPath: appPath)
    }

    /// The payload plist inside a `.provisionprofile`. The file is a CMS blob
    /// with its plist sitting inside as plain XML, so the plist is sliced out and
    /// parsed here instead of spawning `security cms -D` per file. The bytes are
    /// read as ISO-8859-1 because the CMS wrapper is binary and a UTF-8 decode of
    /// it fails outright; the plist itself is ASCII either way.
    private static func profilePlist(at url: URL) -> [String: Any]? {
        guard let bytes = try? Data(contentsOf: url),
              let blob = String(data: bytes, encoding: .isoLatin1),
              let start = blob.range(of: "<?xml"),
              let end = blob.range(of: "</plist>", range: start.upperBound..<blob.endIndex),
              let xml = String(blob[start.lowerBound..<end.upperBound]).data(using: .utf8)
        else { return nil }
        return try? PropertyListSerialization.propertyList(from: xml, format: nil) as? [String: Any]
    }

    // MARK: - Is an Apple ID signed in at all

    /// True when an Apple ID is registered in Xcode's Accounts pane. Xcode writes
    /// this list as soon as the account is added, well before it has a team or a
    /// certificate, so it separates "never signed in" from "signed in but Xcode
    /// hasn't issued a signing certificate yet" — two states that need opposite
    /// instructions.
    static func xcodeAccountPresent() -> Bool {
        guard let out = shellOutput("/usr/bin/defaults",
                                    ["read", "com.apple.dt.Xcode",
                                     "DVTDeveloperAccountManagerAppleIDLists"]) else {
            return false
        }
        return out.range(of: #"identifier\s*="#, options: .regularExpression) != nil
    }

    /// Seconds a read of Xcode's state or the keychain may take. Both are local
    /// commands that answer in milliseconds; one still running after this is stuck.
    private static let shellTimeout: TimeInterval = 30

    /// Run a tool and return stdout, or nil if it fails to launch, exits non-zero,
    /// or runs past `timeout`. Both callers are local commands, and a re-sign asks
    /// for the team on every run, so one that hangs would hold the re-sign on a step
    /// that never finishes instead of failing it.
    static func shellOutput(_ path: String, _ args: [String],
                            timeout: TimeInterval = shellTimeout) -> String? {
        guard let result = try? ProcessSupervisor.shared.runSync(URL(fileURLWithPath: path),
                                                                args: args,
                                                                timeout: timeout),
              result.exitCode == 0 else { return nil }
        return String(data: result.stdout, encoding: .utf8)
    }
}
