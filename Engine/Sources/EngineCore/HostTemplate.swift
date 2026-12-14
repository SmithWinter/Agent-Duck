import EngineManifest
import Foundation

/// The prebuilt wrapper app a conversion is assembled from, and the assembly
/// itself.
///
/// ADR-0007: what the packager produces is a static stub — two conversions a
/// month apart compile to the same Mach-O — and building it once per conversion
/// costs the seconds that dominate a convert, and leaves Launch Services records
/// pointing at build trees that no longer exist. So the app ships one template:
/// the wrapper `safari-web-extension-packager` writes, built for both arches,
/// frozen at `HostTemplate/` and staged beside the engine binary. A conversion
/// copies it, writes the two `Info.plist` files the resolved names call for,
/// drops the staged extension into the appex, builds the icon, and signs.
///
/// Nothing here runs `xcodebuild` or the packager. That is the contract of the
/// template path, and `HostTemplateTests` pins it.
public enum HostTemplate {
    /// The template layout this assembly knows how to fill. Stamped into the
    /// template's `Info.plist` at build and read before anything is copied: a
    /// template from an app built against a different bundle layout would
    /// otherwise be assembled into an app Safari silently refuses, with nothing
    /// anywhere saying why.
    public static let version = 1

    /// The `Info.plist` key carrying `version`.
    public static let versionKey = "VDTemplateVersion"

    /// Where the app build stages it: `Contents/Resources/engine/host-template`,
    /// beside `vibeduck-engine` itself.
    public static let directoryName = "host-template"

    /// The product name the template project builds.
    public static let appFileName = "HostTemplate.app"

    /// The sizes `iconutil` expects in an `.iconset`, as file name and pixels.
    /// Plain sizes rather than the retina pairs an app icon needs: the iconset
    /// is built from one source image, and `iconutil` reads the pair names as
    /// two names for the same pixels.
    static let iconSizes: [(name: String, pixels: Int)] = [
        ("icon_16x16.png", 16),
        ("icon_16x16@2x.png", 32),
        ("icon_32x32.png", 32),
        ("icon_32x32@2x.png", 64),
        ("icon_128x128.png", 128),
        ("icon_128x128@2x.png", 256),
        ("icon_256x256.png", 256),
        ("icon_256x256@2x.png", 512),
        ("icon_512x512.png", 512),
        ("icon_512x512@2x.png", 1024),
    ]

    /// Everything one assembly needs, filled in by `PackagingStage`.
    public struct Assembly: Sendable {
        /// The template `.app` to copy.
        public var template: URL
        /// The staged extension tree — becomes the appex's `Resources`.
        public var root: URL
        /// Where the assembled app is built. Inside the run's workspace, so a
        /// failed conversion leaves nothing behind.
        public var workspace: URL
        /// The name the app is assembled as, already resolved and normalized.
        public var appName: String
        public var identifiers: XcodeProject.Identifiers
        public var version: XcodeProject.Version
        /// `manifest.json`'s `icons`: size in pixels to path, relative to `root`.
        /// Empty when the extension declares none, which is a stub app with the
        /// system's generic icon — exactly what the xcodebuild path gets.
        public var icons: [String: String]

        public init(
            template: URL,
            root: URL,
            workspace: URL,
            appName: String,
            identifiers: XcodeProject.Identifiers,
            version: XcodeProject.Version,
            icons: [String: String] = [:]
        ) {
            self.template = template
            self.root = root
            self.workspace = workspace
            self.appName = appName
            self.identifiers = identifiers
            self.version = version
            self.icons = icons
        }
    }

    // MARK: - Finding the template

    /// The template staged beside the running engine, or nil when there is none.
    ///
    /// The engine ships inside the app at `Contents/Resources/engine/`, and
    /// `Resources/engine` is a folder reference, so the template is a sibling of
    /// the binary. Read from the executable rather than from `Bundle.main`: a
    /// helper binary in a `Resources` subdirectory resolves to a flat bundle, not
    /// to the app containing it.
    public static func besideExecutable(
        executable: URL? = HostTemplate.runningExecutable,
        fileManager: FileManager = .default
    ) -> URL? {
        guard let executable else { return nil }
        return app(
            in: executable.deletingLastPathComponent()
                .appendingPathComponent(directoryName, isDirectory: true),
            fileManager: fileManager
        )
    }

    /// The folder the app build stages the template into, whether or not it is
    /// there: an error that says the template is missing has to name a path the
    /// user can go and look at.
    public static var stagedDirectory: URL? {
        runningExecutable?
            .deletingLastPathComponent()
            .appendingPathComponent(directoryName, isDirectory: true)
    }

    /// The template inside `directory`, which may be the staging folder or the
    /// `.app` itself — `--host-template` takes either, because a person pointing
    /// at a build product should not have to know which.
    public static func app(in directory: URL, fileManager: FileManager = .default) -> URL? {
        var isDirectory: ObjCBool = false
        guard fileManager.fileExists(atPath: directory.path, isDirectory: &isDirectory),
              isDirectory.boolValue
        else { return nil }
        if directory.pathExtension == "app" { return directory }

        let staged = directory.appendingPathComponent(appFileName, isDirectory: true)
        var stagedIsDirectory: ObjCBool = false
        if fileManager.fileExists(atPath: staged.path, isDirectory: &stagedIsDirectory),
           stagedIsDirectory.boolValue {
            return staged
        }
        // A template rebuilt under another product name: one `.app` in the
        // folder is that template, whatever it is called.
        let apps = ((try? fileManager.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: [.isDirectoryKey]
        )) ?? []).filter { $0.pathExtension == "app" }
        return apps.count == 1 ? apps[0] : nil
    }

    public static var runningExecutable: URL? {
        Bundle.main.executableURL
            ?? ProcessInfo.processInfo.arguments.first.map { URL(fileURLWithPath: $0) }
    }

    /// The template's stamp, read from its `Info.plist`.
    static func stampedVersion(of app: URL) -> Int? {
        let plist = app.appendingPathComponent("Contents/Info.plist")
        guard let data = try? Data(contentsOf: plist),
              let object = try? PropertyListSerialization.propertyList(
                  from: data, options: [], format: nil
              ),
              let dictionary = object as? [String: Any]
        else { return nil }
        if let number = dictionary[versionKey] as? Int { return number }
        if let text = dictionary[versionKey] as? String { return Int(text) }
        return nil
    }

    /// Checks the template is one this assembly can fill, and returns the appex
    /// inside it. Every refusal names the file that is wrong and the two ways out:
    /// the template ships with the app, so "reinstall or rebuild it" is one, and
    /// `--packaging xcode` — the route that needs no template — is the other. A
    /// conversion that dies without saying either is a support ticket.
    static func open(_ template: URL) throws -> (app: URL, appex: URL) {
        let fileManager = FileManager.default
        let plist = template.appendingPathComponent("Contents/Info.plist")
        guard fileManager.fileExists(atPath: plist.path) else {
            throw EngineError(
                code: .engineMissing,
                message: "the host template is not an app",
                detail: "no \(plist.path); the template ships with the app, so reinstall or "
                    + "rebuild it, or pass --packaging xcode to build with Xcode instead",
                phase: .packaging
            )
        }
        guard let stamped = stampedVersion(of: template) else {
            throw EngineError(
                code: .engineMissing,
                message: "the host template carries no version stamp",
                detail: "\(plist.path) has no \(versionKey); this template predates the assembly "
                    + "that would fill it — reinstall the app, or pass --packaging xcode",
                phase: .packaging
            )
        }
        guard stamped == version else {
            throw EngineError(
                code: .engineMissing,
                message: "the host template is version \(stamped), the engine needs \(version)",
                detail: "\(template.path); the two ship together, so reinstall the app, "
                    + "or pass --packaging xcode to build with Xcode instead",
                phase: .packaging
            )
        }

        let plugins = template.appendingPathComponent("Contents/PlugIns", isDirectory: true)
        let appexes = ((try? fileManager.contentsOfDirectory(
            at: plugins,
            includingPropertiesForKeys: [.isDirectoryKey]
        )) ?? []).filter { $0.pathExtension == "appex" }
        guard appexes.count == 1, let appex = appexes.first else {
            throw EngineError(
                code: .engineMissing,
                message: "the host template has no appex to fill",
                detail: "\(plugins.path) holds \(appexes.count) appex bundles; the template should "
                    + "hold exactly one — reinstall the app, or pass --packaging xcode",
                phase: .packaging
            )
        }
        return (template, appex)
    }

    // MARK: - Assembly

    /// Copies the template into `assembly.workspace` and fills it in. Returns the
    /// app and the appex it contains, unsigned: signing is the packaging stage's,
    /// so both routes sign the same way and in the same order.
    ///
    /// The order inside is load-bearing: the icon lands before the app's
    /// `Info.plist` names it, and the extension's files replace the appex's
    /// `Resources` before anything is written over them.
    ///
    /// `report` carries what the assembly could not do but the conversion can live
    /// without — an unreadable icon, today — to the caller's ledger, which is where
    /// the events a run emits are counted.
    static func assemble(
        _ assembly: Assembly,
        launcher: ToolLauncher,
        report: (Issue) -> Void = { _ in }
    ) throws -> (app: URL, appex: URL) {
        let fileManager = FileManager.default
        let opened = try open(assembly.template)

        let directory = assembly.workspace.appendingPathComponent("assemble", isDirectory: true)
        try? fileManager.removeItem(at: directory)
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)

        let app = directory.appendingPathComponent("\(assembly.appName).app", isDirectory: true)
        do {
            try fileManager.copyItem(at: opened.app, to: app)
        } catch {
            throw EngineError(
                code: .packagerNoOutput,
                message: "cannot copy the host template",
                detail: "\(opened.app.path) → \(app.path): \(error)",
                phase: .building
            )
        }

        // The appex keeps the template's own executable name and module name, so
        // `CFBundleExecutable` and `NSExtensionPrincipalClass` stay true; only
        // the directory it sits in is named after this conversion.
        let appex = app.appendingPathComponent("Contents/PlugIns", isDirectory: true)
            .appendingPathComponent(opened.appex.lastPathComponent, isDirectory: true)
        let appexResources = appex.appendingPathComponent("Contents/Resources", isDirectory: true)

        let icon = buildIcon(
            assembly: assembly,
            resources: app.appendingPathComponent("Contents/Resources", isDirectory: true),
            launcher: launcher,
            report: report
        )

        try replaceExtensionResources(assembly, of: appexResources)
        try renameExtensionPage(assembly, in: app)

        var appPlist: [String: Any] = [
            "CFBundleIdentifier": assembly.identifiers.app,
            "CFBundleName": assembly.appName,
            "CFBundleDisplayName": assembly.appName,
            "CFBundleShortVersionString": assembly.version.marketing,
            "CFBundleVersion": assembly.version.build,
        ]
        if let icon { appPlist["CFBundleIconFile"] = icon }
        try writePlist(
            at: app.appendingPathComponent("Contents/Info.plist"),
            values: appPlist
        )
        try writePlist(
            at: appex.appendingPathComponent("Contents/Info.plist"),
            values: [
                "CFBundleIdentifier": assembly.identifiers.appex,
                "CFBundleName": assembly.appName + " Extension",
                "CFBundleDisplayName": assembly.appName + " Extension",
                "CFBundleShortVersionString": assembly.version.marketing,
                "CFBundleVersion": assembly.version.build,
            ]
        )

        return (app, appex)
    }

    /// Replaces the appex's `Resources` with the staged extension tree — what
    /// `--copy-resources` did for the xcodebuild path. The template's own
    /// placeholder resources go: leaving them would ship a stub manifest beside
    /// the real one.
    static func replaceExtensionResources(_ assembly: Assembly, of resources: URL) throws {
        let fileManager = FileManager.default
        try? fileManager.removeItem(at: resources)
        do {
            try fileManager.createDirectory(at: resources, withIntermediateDirectories: true)
            let entries = try fileManager.contentsOfDirectory(
                at: assembly.root,
                includingPropertiesForKeys: nil
            )
            for entry in entries {
                try fileManager.copyItem(
                    at: entry,
                    to: resources.appendingPathComponent(entry.lastPathComponent)
                )
            }
        } catch {
            throw EngineError(
                code: .packagerNoOutput,
                message: "cannot copy the extension into the appex",
                detail: "\(assembly.root.path) → \(resources.path): \(error)",
                phase: .building
            )
        }
    }

    /// The template's welcome page names the template. The packager writes that
    /// name per conversion, so the template is the one place it has to be
    /// substituted: the page says which extension is enabled, and naming the
    /// wrong one while the user is looking at Safari's settings is worse than
    /// saying nothing.
    ///
    /// Two files carry the copy, and both are the user's: the page, and the script
    /// that rewrites every line of it once Safari's state is known — on macOS 13+
    /// the script is what the window ends up showing, so a name left in it is the
    /// name on screen however right the page is.
    static func renameExtensionPage(_ assembly: Assembly, in app: URL) throws {
        let fileManager = FileManager.default
        let pages = app.appendingPathComponent("Contents/Resources", isDirectory: true)
        let candidates = (fileManager.enumerator(at: pages, includingPropertiesForKeys: nil)?
            .allObjects.compactMap { $0 as? URL } ?? [])
            .filter { $0.pathExtension == "html" || $0.pathExtension == "js" }
        guard !candidates.isEmpty else { return }

        let placeholder = URL(fileURLWithPath: appFileName).deletingPathExtension().lastPathComponent
        let asMarkup = markupName(assembly.appName)
        let asScriptLiteral = scriptLiteral(assembly.appName)

        for page in candidates {
            guard let text = try? String(contentsOf: page, encoding: .utf8),
                  text.contains(placeholder) else { continue }
            let name = page.pathExtension == "js" ? asScriptLiteral : asMarkup
            try Data(text.replacingOccurrences(of: placeholder, with: name).utf8).write(to: page)
        }
    }

    /// The app name as the page's text and attributes: the characters that end
    /// markup become entities.
    static func markupName(_ name: String) -> String {
        name
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
    }

    /// The app name as a JavaScript string literal, which is what the welcome
    /// script's copy sits in: a bare quote would end the literal and take the
    /// page's script — the settings button included — with it. Entities are wrong
    /// here: `innerText` would show `&quot;` on screen.
    static func scriptLiteral(_ name: String) -> String {
        name
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
            .replacingOccurrences(of: "'", with: "\\'")
            .replacingOccurrences(of: "\n", with: "\\n")
            .replacingOccurrences(of: "\r", with: "\\r")
    }

    /// Writes one key of a `Info.plist` inside the copied bundle, keeping every
    /// other key the build put there. XML rather than binary: the xcodebuild path
    /// writes XML too, and a plist a support engineer can read is worth the bytes.
    static func writePlist(at url: URL, values: [String: Any]) throws {
        guard let data = try? Data(contentsOf: url),
              let object = try? PropertyListSerialization.propertyList(
                  from: data, options: [], format: nil
              ),
              var plist = object as? [String: Any]
        else {
            throw EngineError(
                code: .packagerNoOutput,
                message: "the host template has an unreadable Info.plist",
                detail: url.path,
                phase: .building
            )
        }
        for (key, value) in values { plist[key] = value }
        do {
            let out = try PropertyListSerialization.data(
                fromPropertyList: plist,
                format: .xml,
                options: 0
            )
            try out.write(to: url)
        } catch {
            throw EngineError(
                code: .packagerNoOutput,
                message: "cannot write the app's Info.plist",
                detail: "\(url.path): \(error)",
                phase: .building
            )
        }
    }

    // MARK: - Icon

    /// The `.icns` the assembled app wears, built from the largest icon
    /// `manifest.json` declares. Returns the `CFBundleIconFile` value, or nil when
    /// the extension has no icon — the same generic app icon the xcodebuild path
    /// ends up with when the packager warns "manifest.json is missing icons".
    ///
    /// An icon that cannot be read is nil too, and reported rather than thrown: the
    /// xcodebuild route builds an extension with a corrupt icon into a working app,
    /// so failing the conversation over the picture inside it would make the
    /// fallback route the more capable of the two. The extension is what the user
    /// asked for; the icon is decoration.
    static func buildIcon(
        assembly: Assembly,
        resources: URL,
        launcher: ToolLauncher,
        report: (Issue) -> Void = { _ in }
    ) -> String? {
        guard let source = largestIcon(assembly) else { return nil }

        func skip(_ reason: String) -> String? {
            // One line, not the tool's whole output: this rides in the app's log as
            // a warning. `sips` prints the two file paths before it says what went
            // wrong, so the line that carries an error is the one worth quoting; the
            // full text stays available in the stage's error paths.
            let lines = reason
                .split(separator: "\n")
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty }
            let quoted = lines.first { $0.lowercased().contains("error") } ?? lines.first ?? ""
            report(Issue(
                severity: .warning,
                category: "icon",
                message: "the extension's icon could not be used, so the app wears the "
                    + "system's generic one"
                    + (quoted.isEmpty ? "" : ": \(String(quoted.prefix(200)))"),
                file: source.lastPathComponent,
                autoFixed: true
            ))
            return nil
        }

        do {
            let iconset = assembly.workspace.appendingPathComponent("AppIcon.iconset", isDirectory: true)
            try? FileManager.default.removeItem(at: iconset)
            try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
            try FileManager.default.createDirectory(at: resources, withIntermediateDirectories: true)

            for size in iconSizes {
                let out = iconset.appendingPathComponent(size.name)
                let resized = try Subprocess.run(
                    SystemTool.sips,
                    ["-z", String(size.pixels), String(size.pixels), source.path, "--out", out.path],
                    timeout: 60,
                    launcher: launcher
                )
                guard resized.exitCode == 0, FileManager.default.fileExists(atPath: out.path) else {
                    return skip(PackagingStage.tail(resized))
                }
            }

            let icns = resources.appendingPathComponent("AppIcon.icns")
            let built = try Subprocess.run(
                SystemTool.iconutil,
                ["-c", "icns", iconset.path, "-o", icns.path],
                timeout: 120,
                launcher: launcher
            )
            guard built.exitCode == 0, FileManager.default.fileExists(atPath: icns.path) else {
                return skip(PackagingStage.tail(built))
            }
            // The welcome page shows `../Icon.png`, and on the xcodebuild path that
            // file is the extension's own icon. The template's copy is the packager's
            // placeholder, so it is replaced with the same image the `.icns` is built
            // from — the app the user opens should wear the extension's face.
            try? FileManager.default.removeItem(at: resources.appendingPathComponent("Icon.png"))
            try? FileManager.default.copyItem(
                at: source,
                to: resources.appendingPathComponent("Icon.png")
            )
            return "AppIcon"
        } catch {
            return skip("\(error)")
        }
    }

    /// The biggest icon the manifest declares that is actually in the tree.
    /// `icons` maps a size in pixels to a path, and Chrome's conventions put the
    /// largest one at 128 or 512; a manifest naming a file the package does not
    /// contain is a broken extension, not a reason to fail the conversion.
    /// Resolution goes through the same normaliser the emit gate uses, so a path
    /// that climbs out of the staged tree is not a path at all.
    static func largestIcon(_ assembly: Assembly) -> URL? {
        let candidates = assembly.icons.compactMap { key, path -> (Int, URL)? in
            guard let pixels = Int(key) else { return nil }
            guard let relative = ReferencedPaths.normalise(path) else { return nil }
            let url = assembly.root.appendingPathComponent(relative)
            guard FileManager.default.fileExists(atPath: url.path) else { return nil }
            return (pixels, url)
        }
        return candidates.max { $0.0 < $1.0 }?.1
    }
}
