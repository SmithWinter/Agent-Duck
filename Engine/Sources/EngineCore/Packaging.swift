import EngineManifest
import Foundation

/// What the app asked the emit stage to produce, parsed from argv by `Runner`.
public struct PackagingOptions: Sendable, Equatable {
    public var appName: String?
    public var bundleID: String?
    /// Signing team id, `"auto"` to pick the first development identity, or nil
    /// for an ad-hoc signature. The CLI keyword `adhoc` parses to nil, so a Mac
    /// with identities can still ask for an ad-hoc build.
    public var team: String?
    public var install: Bool
    /// Where the built `.app` is copied when `install` is set. Injected so a
    /// test never touches the real Applications folder.
    public var installDirectory: URL

    public init(
        appName: String? = nil,
        bundleID: String? = nil,
        team: String? = nil,
        install: Bool = false,
        installDirectory: URL = URL(fileURLWithPath: "/Applications")
    ) {
        self.appName = appName
        self.bundleID = bundleID
        self.team = team
        self.install = install
        self.installDirectory = installDirectory
    }

    public static let `default` = PackagingOptions()
}

/// What the packaging half of the emit stage produced.
public struct PackagedApp: Sendable, Equatable {
    public var appPath: String
    public var appexPath: String
    public var bundleID: String
    public var appexBundleID: String
    public var signed: Bool
    public var adhoc: Bool
    public var installed: Bool
}

/// One valid codesigning identity, parsed from `security find-identity`.
public struct SigningIdentity: Sendable, Equatable {
    public var hash: String
    public var name: String
    public var teamID: String
}

// MARK: - Packaging stage

/// Stage 6 (`emit`) of `docs/architecture/pipeline.md`, second half: turn the
/// staged tree into a signed `.app` that Safari can load.
///
/// This is the only stage that runs external tools, and every one of them goes
/// through `Subprocess.run`, which pins PATH to `Subprocess.safePATH`. The
/// tools, in order:
///
/// 1. `xcodebuild -version` — preflight, maps to `XCODE_NOT_READY`.
/// 2. `security find-identity` — lists the signing identities.
/// 3. `xcrun safari-web-extension-packager` — generates the Xcode project; a
///    refusal maps to `PACKAGER_NO_OUTPUT`, a refusal that names Xcode maps to
///    `XCODE_NOT_READY`.
/// 4. `XcodeProject.patch` — rewrites bundle ids and versions in the generated
///    project.
/// 5. `xcodebuild -list` — reads back the scheme names the project actually
///    offers, so the build does not assume the packager stored the app name
///    byte-for-byte (a non-ASCII name can come back in a different Unicode
///    normalization form, and xcodebuild's scheme lookup is byte-exact).
/// 6. `xcodebuild … build` — builds the `.app` with its `.appex`, maps to
///    `BUILD_FAILED`; a signing complaint inside the build maps to
///    `SIGNING_NO_IDENTITY`; missing products map to `PACKAGER_NO_OUTPUT`; a
///    wrong bundle id maps to `BUNDLE_ID_MISMATCH`.
/// 6. `codesign` — ad-hoc (`-`) or with the chosen identity, maps to
///    `SIGNING_FAILED`.
/// 7. Optional copy into the install directory, maps to `INSTALL_FAILED`.
///
/// The file operations the install swap performs, injectable so a test can make
/// the copy or the swap fail and pin that the previous install survives. The
/// defaults are the real `FileManager`.
public struct InstallFileOps: Sendable {
    public var createDirectory: @Sendable (URL) throws -> Void
    public var copyItem: @Sendable (URL, URL) throws -> Void
    public var moveItem: @Sendable (URL, URL) throws -> Void
    public var replaceItem: @Sendable (URL, URL) throws -> Void
    public var fileExists: @Sendable (String) -> Bool
    public var removeItem: @Sendable (URL) throws -> Void

    public init(
        createDirectory: @escaping @Sendable (URL) throws -> Void,
        copyItem: @escaping @Sendable (URL, URL) throws -> Void,
        moveItem: @escaping @Sendable (URL, URL) throws -> Void,
        replaceItem: @escaping @Sendable (URL, URL) throws -> Void,
        fileExists: @escaping @Sendable (String) -> Bool,
        removeItem: @escaping @Sendable (URL) throws -> Void
    ) {
        self.createDirectory = createDirectory
        self.copyItem = copyItem
        self.moveItem = moveItem
        self.replaceItem = replaceItem
        self.fileExists = fileExists
        self.removeItem = removeItem
    }

    public static let `default` = InstallFileOps(
        createDirectory: { try FileManager.default.createDirectory(at: $0, withIntermediateDirectories: true) },
        copyItem: { try FileManager.default.copyItem(at: $0, to: $1) },
        moveItem: { try FileManager.default.moveItem(at: $0, to: $1) },
        replaceItem: { _ = try FileManager.default.replaceItemAt($0, withItemAt: $1) },
        fileExists: { FileManager.default.fileExists(atPath: $0) },
        removeItem: { try FileManager.default.removeItem(at: $0) }
    )
}

/// The stage emits the `.packaging` and `.building` phases itself (the staging
/// half of emit runs before it and has no phase of its own), the `artifact`
/// events, and `.installing` when an install was asked for.
public struct PackagingStage {
    public let options: PackagingOptions
    public let emitter: Emitter
    public let launcher: ToolLauncher
    public let fileOps: InstallFileOps

    public init(
        options: PackagingOptions,
        emitter: Emitter,
        launcher: @escaping ToolLauncher = Subprocess.system,
        fileOps: InstallFileOps = .default
    ) {
        self.options = options
        self.emitter = emitter
        self.launcher = launcher
        self.fileOps = fileOps
    }

    /// Copies the built app into a staging folder beside the destination, then
    /// swaps it in, returning the destination. Removing the installed copy first
    /// would leave the user with no extension at all when the copy fails — a full
    /// disk mid-copy is the realistic case — and the copy is the step most likely
    /// to fail. The staging folder is on the same volume, so the swap can be
    /// atomic. Any failure removes the staging folder and leaves the previous
    /// install untouched.
    static func installSwap(
        app: URL,
        installDirectory: URL,
        appName: String,
        fileOps: InstallFileOps
    ) throws -> URL {
        let destination = installDirectory
            .appendingPathComponent("\(appName).app", isDirectory: true)
        let staging = installDirectory.appendingPathComponent(
            ".vibeduck-install-\(UUID().uuidString)",
            isDirectory: true
        )
        do {
            try fileOps.createDirectory(installDirectory)
            try fileOps.copyItem(app, staging)
            if fileOps.fileExists(destination.path) {
                try fileOps.replaceItem(destination, staging)
            } else {
                try fileOps.moveItem(staging, destination)
            }
        } catch {
            try? fileOps.removeItem(staging)
            throw EngineError(
                code: .installFailed,
                detail: "\(destination.path): \(error)",
                phase: .installing
            )
        }
        return destination
    }

    /// The entitlements to embed in the built `.appex`, written to the workspace
    /// and returned as a file URL. The packager puts the extension target's
    /// entitlements in the generated project; that file is used when it exists, but
    /// the sandbox key is forced on either way — a missing or explicit `false`
    /// there is exactly what Safari hides the extension for. With no entitlements
    /// file at all, a minimal Safari set is used, so the signed appex is always
    /// sandboxed (the build itself runs with CODE_SIGNING_ALLOWED=NO, so without
    /// this the signature would carry no entitlements).
    ///
    /// The Safari set is the fallback, not an addition: an extension that declares
    /// its own entitlements signs with exactly those plus the sandbox, so nothing
    /// is granted that it never asked for.
    public static func appexEntitlements(packageDir: URL, workspace: URL) throws -> URL {
        let fm = FileManager.default
        let safariMinimum: [String: Any] = [
            "com.apple.security.app-sandbox": true,
            "com.apple.security.files.user-selected.read-only": true,
            "com.apple.security.network.client": true,
        ]
        var merged = safariMinimum
        if let enumerator = fm.enumerator(at: packageDir, includingPropertiesForKeys: nil),
           let file = enumerator.allObjects.compactMap({ $0 as? URL })
               .filter({ $0.pathExtension == "entitlements" && $0.path.contains("Extension") })
               .sorted(by: { $0.path.count < $1.path.count })
               .first,
           let data = try? Data(contentsOf: file),
           let plist = try? PropertyListSerialization.propertyList(from: data, format: nil),
           let dict = plist as? [String: Any] {
            merged = dict
        }
        merged["com.apple.security.app-sandbox"] = true
        let out = workspace.appendingPathComponent("appex.entitlements")
        try PropertyListSerialization
            .data(fromPropertyList: merged, format: .xml, options: 0)
            .write(to: out)
        return out
    }

    /// The packager's argv. The tool documents `--bundle-identifier` (there is
    /// no `--bundle-id`), takes the extension directory as the last argument,
    /// and needs `--copy-resources` so the project does not reference the
    /// staging tree, which is deleted when the run ends.
    public static func packagerArguments(
        root: URL,
        projectLocation: URL,
        appName: String,
        bundleID: String
    ) -> [String] {
        [
            "safari-web-extension-packager",
            "--project-location", projectLocation.path,
            "--app-name", appName,
            "--bundle-identifier", bundleID,
            "--copy-resources",
            "--macos-only",
            "--force",
            "--no-open",
            "--no-prompt",
            root.path,
        ]
    }

    /// The build's argv. Signing is off during the build so that the stage signs
    /// explicitly and a signature failure maps to `SIGNING_FAILED` instead of a
    /// generic build error.
    public static func buildArguments(
        project: URL,
        name: String,
        derivedData: URL
    ) -> [String] {
        [
            "-project", project.path,
            "-scheme", name,
            "-configuration", "Release",
            "-destination", "platform=macOS",
            "-derivedDataPath", derivedData.path,
            "CODE_SIGNING_ALLOWED=NO",
            "build",
        ]
    }

    /// The scheme names the project at `project` actually offers, read with
    /// `xcodebuild -list` — the same source the build's `-scheme` lookup uses,
    /// so the two cannot disagree. nil when the listing fails; the caller then
    /// falls back to the app name, which is what the packager was told to write.
    static func schemeNames(project: URL, launcher: ToolLauncher) -> [String]? {
        guard let list = try? Subprocess.run(
            SystemTool.xcodebuild,
            ["-project", project.path, "-list"],
            timeout: 60,
            launcher: launcher
        ), list.exitCode == 0 else { return nil }
        return parseSchemeList(list.stdout + "\n" + list.stderr)
    }

    /// The `Schemes:` section of `xcodebuild -list` output: every line indented
    /// deeper than the header, up to the next section at the header's indent.
    static func parseSchemeList(_ output: String) -> [String] {
        let lines = output.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        guard let header = lines.firstIndex(where: {
            $0.trimmingCharacters(in: .whitespaces) == "Schemes:"
        }) else { return [] }
        let headerIndent = lines[header].prefix { $0 == " " || $0 == "\t" }.count
        var schemes: [String] = []
        for line in lines[(header + 1)...] {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty { continue }
            let indent = line.prefix { $0 == " " || $0 == "\t" }.count
            if indent <= headerIndent { break }
            schemes.append(trimmed)
        }
        return schemes
    }

    /// The scheme to build for `appName` out of the schemes the project offers.
    /// Exact match first, then the same string modulo Unicode normalization —
    /// NFC and NFD are one string visually and two byte strings to xcodebuild's
    /// exact scheme lookup — then case-insensitively. A single scheme is taken
    /// as the app's; otherwise the app name itself, what the packager was told.
    static func resolveScheme(_ appName: String, in schemes: [String]) -> String {
        if schemes.contains(appName) { return appName }
        let wanted = appName.decomposedStringWithCanonicalMapping
        if let match = schemes.first(where: {
            $0.decomposedStringWithCanonicalMapping == wanted
        }) { return match }
        if let match = schemes.first(where: {
            $0.decomposedStringWithCanonicalMapping.lowercased() == wanted.lowercased()
        }) { return match }
        if schemes.count == 1 { return schemes[0] }
        return appName
    }

    /// Runs the stage. Emits `.packaging` → `.building` → (`artifact` appex) →
    /// (`.installing`) → (`artifact` app); throws a contract `EngineError` on
    /// any tool failure.
    ///
    /// Every issue emitted here is also recorded in `ledger`, because the
    /// result event's `counts` has to equal the events of the session.
    func run(
        root: URL,
        workspace: URL,
        model: ExtensionModel,
        ledger: inout Ledger
    ) throws -> PackagedApp {
        let fileManager = FileManager.default

        emitter.emit(.phase(.packaging))

        let appName = PackagingStage.resolveAppName(options.appName, displayName: model.displayName)
        let bundleID = PackagingStage.resolveBundleID(options.bundleID, appName: appName)
        // Safari requires the appex id to be prefixed by the app's bundle id.
        let identifiers = XcodeProject.Identifiers(
            app: bundleID,
            appex: bundleID + XcodeProject.extensionSuffix
        )
        let version = XcodeProject.Version(manifestVersion: model.manifest.versionString)

        // 1. Preflight: Xcode must be installed, selected and past first launch.
        let versionCheck = try Subprocess.run(
            SystemTool.xcodebuild, ["-version"], timeout: 30, launcher: launcher
        )
        guard versionCheck.exitCode == 0 else {
            throw EngineError(
                code: .xcodeNotReady,
                detail: PackagingStage.tail(versionCheck),
                phase: .packaging
            )
        }

        // 2. List the signing identities, then pick per the requested team.
        let identities = try Subprocess.run(
            SystemTool.security,
            ["find-identity", "-v", "-p", "codesigning"],
            timeout: 30,
            launcher: launcher
        )
        let signing = PackagingStage.signingIdentity(
            team: options.team,
            identities: Self.parseIdentities(identities.stdout)
        )
        // A stale team id is worth a word, not a dead end: the account that
        // remembers it can outlive the certificate it points at.
        if let requested = signing.fellBackFrom {
            let replacement = signing.adhoc ? "ad-hoc" : "team \(signing.team ?? "?")"
            let issue = Issue(
                severity: .warning,
                category: "signing",
                message: "no signing identity for team \(requested); signing \(replacement) instead"
            )
            emitter.emit(.issue(issue))
            ledger.record(issue)
        }

        // 3. Generate the Xcode project around the staged tree.
        let packageDir = workspace.appendingPathComponent("packaging", isDirectory: true)
        try fileManager.createDirectory(at: packageDir, withIntermediateDirectories: true)
        let packager = try Subprocess.run(
            SystemTool.xcrun,
            Self.packagerArguments(
                root: root,
                projectLocation: packageDir,
                appName: appName,
                bundleID: bundleID
            ),
            in: packageDir,
            timeout: 300,
            launcher: launcher
        )
        guard packager.exitCode == 0,
              let project = XcodeProject.project(in: packageDir)
        else {
            // A packager that talks about Xcode is the "install Xcode" card,
            // which has a different fix from a plain refusal.
            let output = PackagingStage.tail(packager)
            if packager.exitCode != 0, output.contains("requires Xcode") {
                throw EngineError(code: .xcodeNotReady, detail: output, phase: .packaging)
            }
            throw EngineError(code: .packagerNoOutput, detail: output, phase: .packaging)
        }

        // 4. Patch the generated project: bundle ids and versions.
        do {
            try XcodeProject.patch(project: project, identifiers: identifiers, version: version)
        } catch {
            throw EngineError(
                code: .packagerNoOutput,
                message: "the generated project cannot be patched",
                detail: "\(project.path): \(error)",
                phase: .packaging
            )
        }

        // 5. Which scheme to build. The packager names the project's schemes
        // after the app name, but a non-ASCII name (a Vietnamese extension
        // title, say) can be stored in a different Unicode normalization form
        // than the string we passed on the command line — NFC versus NFD look
        // identical and differ byte for byte, and xcodebuild's scheme lookup
        // is byte-exact, so the build would die with "does not contain a scheme
        // named …" quoting the same name twice. Read the schemes back from the
        // project and build the one that matches modulo normalization.
        let schemeName = Self.schemeNames(project: project, launcher: launcher)
            .map { Self.resolveScheme(appName, in: $0) } ?? appName

        // 6. Build.
        emitter.emit(.phase(.building))
        let buildDir = workspace.appendingPathComponent("build", isDirectory: true)
        let build = try Subprocess.run(
            SystemTool.xcodebuild,
            Self.buildArguments(project: project, name: schemeName, derivedData: buildDir),
            in: packageDir,
            launcher: launcher
        )
        guard build.exitCode == 0 else {
            let output = PackagingStage.tail(build)
            // A build that failed while signing is a signing problem however it
            // phrases it, and the fix button is different.
            if output.contains("signing certificate") || output.contains("signing identity") {
                throw EngineError(
                    code: .signingNoIdentity,
                    message: "no signing identity for team \(options.team ?? "auto")",
                    detail: output,
                    phase: .building
                )
            }
            throw EngineError(
                code: .buildFailed,
                message: "xcodebuild exited \(build.exitCode)",
                detail: output,
                phase: .building
            )
        }

        // Locate the products and check their bundle ids against what was asked.
        // The `.app` is found by listing the products directory, not by building
        // its name from the app name: when the scheme name had to be read back
        // in another normalization form, the product's file name follows the
        // project's form, not ours.
        let products = buildDir.appendingPathComponent("Build/Products/Release", isDirectory: true)
        let builtApps = (try? fileManager.contentsOfDirectory(at: products, includingPropertiesForKeys: nil))
            .map { $0.filter { $0.pathExtension == "app" } } ?? []
        let app = builtApps.count == 1
            ? builtApps[0]
            : products.appendingPathComponent("\(appName).app", isDirectory: true)
        guard fileManager.fileExists(atPath: app.path) else {
            throw EngineError(
                code: .packagerNoOutput,
                detail: "no .app at \(app.path)",
                phase: .building
            )
        }
        let plugins = app.appendingPathComponent("Contents/PlugIns", isDirectory: true)
        let appex = try fileManager.contentsOfDirectory(at: plugins, includingPropertiesForKeys: nil)
            .first { $0.pathExtension == "appex" }
        guard let appex else {
            throw EngineError(
                code: .packagerNoOutput,
                detail: "no .appex in \(plugins.path)",
                phase: .building
            )
        }
        let appIDOnDisk = PackagingStage.bundleID(of: app)
        let appexIDOnDisk = PackagingStage.bundleID(of: appex)
        guard appIDOnDisk == identifiers.app, appexIDOnDisk == identifiers.appex else {
            throw EngineError(
                code: .bundleIDMismatch,
                detail: "app is \(appIDOnDisk ?? "<unreadable>"), appex is "
                    + "\(appexIDOnDisk ?? "<unreadable>"); expected \(identifiers.app) / \(identifiers.appex)",
                phase: .building
            )
        }

        // 7. Sign: the appex first, then the app over it. The appex keeps its own
        // signature, so the app does not need `--deep` (deprecated, and it re-walks
        // and re-signs the appex a second time). `-` means ad-hoc. Each call gets a
        // timeout: a codesign stuck on the keychain or the timestamp server must
        // fail the run, not hang it.
        //
        // The appex is signed WITH entitlements: the build runs unsigned
        // (CODE_SIGNING_ALLOWED=NO), so a plain `--sign` would embed none, and an
        // appex without com.apple.security.app-sandbox is one Safari hides.
        let appexEntitlements = try PackagingStage.appexEntitlements(
            packageDir: packageDir, workspace: workspace)
        let signIdentity = signing.hash ?? "-"
        let signAppex = try Subprocess.run(
            SystemTool.codesign,
            ["--force", "--sign", signIdentity, "--entitlements", appexEntitlements.path, appex.path],
            timeout: 300,
            launcher: launcher
        )
        guard signAppex.exitCode == 0 else {
            throw EngineError(
                code: .signingFailed,
                message: "codesign exited \(signAppex.exitCode)",
                detail: PackagingStage.tail(signAppex),
                phase: .building
            )
        }
        let signApp = try Subprocess.run(
            SystemTool.codesign,
            ["--force", "--sign", signIdentity, app.path],
            timeout: 600,
            launcher: launcher
        )
        guard signApp.exitCode == 0 else {
            throw EngineError(
                code: .signingFailed,
                message: "codesign exited \(signApp.exitCode)",
                detail: PackagingStage.tail(signApp),
                phase: .building
            )
        }

        emitter.emit(.artifact(Artifact(
            kind: .appex,
            path: appex.path,
            bundleID: identifiers.appex,
            signed: true,
            adhoc: signing.adhoc
        )))

        // 8. Optionally install into the install directory.
        var finalAppPath = app.path
        var installed = false
        if options.install {
            emitter.emit(.phase(.installing))
            finalAppPath = try Self.installSwap(
                app: app,
                installDirectory: options.installDirectory,
                appName: appName,
                fileOps: fileOps
            ).path
            installed = true
        }

        emitter.emit(.artifact(Artifact(
            kind: .app,
            path: finalAppPath,
            bundleID: identifiers.app,
            signed: true,
            adhoc: signing.adhoc
        )))

        return PackagedApp(
            appPath: finalAppPath,
            appexPath: appex.path,
            bundleID: identifiers.app,
            appexBundleID: identifiers.appex,
            signed: true,
            adhoc: signing.adhoc,
            installed: installed
        )
    }

    // MARK: - Helpers

    /// The app name: the requested one, or derived from the manifest's display
    /// name. Path-hostile characters are removed because the name becomes a
    /// `.xcodeproj`, a `.app` and a scheme name, and it is capped at 60
    /// characters, the practical limit for a target name.
    ///
    /// The result is Unicode-normalized to the precomposed (NFC) form: a
    /// non-ASCII display name arrives in either NFC or NFD depending on how the
    /// manifest was saved, and the name becomes a folder, a `.app` and a scheme
    /// — names the filesystem and xcodebuild compare byte for byte, so the two
    /// spellings must collapse to one here.
    public static func resolveAppName(_ requested: String?, displayName: String) -> String {
        let base = (requested?.isEmpty == false ? requested : nil) ?? displayName
        let cleaned = base
            .components(separatedBy: CharacterSet(charactersIn: "/\\:\n\r"))
            .joined()
            .trimmingCharacters(in: .whitespaces)
            .precomposedStringWithCanonicalMapping
        guard !cleaned.isEmpty else { return "Extension" }
        return String(cleaned.prefix(60))
    }

    /// The app bundle id: the requested one, or `com.vibeduck.<slug>` derived
    /// from the app name.
    public static func resolveBundleID(_ requested: String?, appName: String) -> String {
        if let requested, !requested.isEmpty { return requested }
        let slug = appName.lowercased()
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
            .joined(separator: "-")
        return "com.vibeduck.\(slug.isEmpty ? "extension" : slug)"
    }

    /// Picks the signing identity from the parsed `find-identity` list.
    ///
    /// An explicit team is a preference, not a requirement. A team id that no
    /// identity in the keychain matches — Xcode's account cache outlives the
    /// certificate it remembers — falls back exactly like `"auto"` and reports
    /// the requested team in `fellBackFrom`, so the caller warns instead of
    /// failing the run. `"auto"` takes the first Apple Development identity and
    /// falls back to ad-hoc when there is none. A nil team means no team
    /// signing was requested at all: ad-hoc.
    public static func signingIdentity(
        team: String?,
        identities: [SigningIdentity]
    ) -> (hash: String?, team: String?, adhoc: Bool, fellBackFrom: String?) {
        if let team, team != "auto" {
            if let match = identities.first(where: { $0.teamID == team }) {
                return (match.hash, match.teamID, false, nil)
            }
            return PackagingStage.developmentIdentity(identities, requestedTeam: team)
        }
        if team == "auto" {
            return PackagingStage.developmentIdentity(identities, requestedTeam: nil)
        }
        return (nil, nil, true, nil)
    }

    /// The first Apple Development identity, else ad-hoc. `requestedTeam` rides
    /// back to the caller, which warns about it when this was a fallback.
    private static func developmentIdentity(
        _ identities: [SigningIdentity],
        requestedTeam: String?
    ) -> (hash: String?, team: String?, adhoc: Bool, fellBackFrom: String?) {
        if let match = identities.first(where: { $0.name.contains("Apple Development") }) {
            return (match.hash, match.teamID, false, requestedTeam)
        }
        return (nil, nil, true, requestedTeam)
    }

    /// Parses `security find-identity -v -p codesigning` output lines like
    /// `  1) ABCDEF… "Apple Development: Jane Doe (TEAMID123)"`.
    public static func parseIdentities(_ output: String) -> [SigningIdentity] {
        guard let lineRegex = try? NSRegularExpression(
            pattern: #"\d+\)\s+([0-9A-Fa-f]+)\s+"([^"]+)""#
        ) else { return [] }
        guard let teamRegex = try? NSRegularExpression(
            pattern: #"\(([0-9A-Z]{6,})\)\s*$"#
        ) else { return [] }

        var identities: [SigningIdentity] = []
        for line in output.split(separator: "\n") {
            let text = String(line)
            let range = NSRange(text.startIndex..., in: text)
            guard let match = lineRegex.firstMatch(in: text, range: range) else { continue }
            let hash = (text as NSString).substring(with: match.range(at: 1))
            let name = (text as NSString).substring(with: match.range(at: 2))
            var teamID = ""
            if let teamMatch = teamRegex.firstMatch(in: name, range: NSRange(name.startIndex..., in: name)) {
                teamID = (name as NSString).substring(with: teamMatch.range(at: 1))
            }
            identities.append(SigningIdentity(hash: hash, name: name, teamID: teamID))
        }
        return identities
    }

    /// `CFBundleIdentifier` from a bundle's `Info.plist`, read in-process. Both
    /// a `.app` and an `.appex` keep it under `Contents/` in the layout the
    /// packager produces.
    public static func bundleID(of bundle: URL) -> String? {
        let plist = bundle.appendingPathComponent("Contents/Info.plist")
        guard let data = try? Data(contentsOf: plist),
              let object = try? PropertyListSerialization.propertyList(
                  from: data, options: [], format: nil
              ),
              let dictionary = object as? [String: Any],
              let id = dictionary["CFBundleIdentifier"] as? String
        else { return nil }
        return id
    }

    /// The tail of a tool's combined output, for `error.detail`. The app never
    /// parses it; it is there for the report.
    public static func tail(_ result: ToolResult, limit: Int = 2000) -> String {
        let text = (result.stdout + result.stderr).trimmingCharacters(in: .whitespacesAndNewlines)
        return text.count <= limit ? text : String(text.suffix(limit))
    }
}
