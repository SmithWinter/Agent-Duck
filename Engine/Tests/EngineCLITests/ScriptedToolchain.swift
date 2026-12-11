import EngineManifest
import Foundation
@testable import EngineCore

/// A `ToolLauncher` that answers the packaging stage without running anything.
///
/// It records every invocation so a test can assert the exact command lines, and
/// it writes the files the real tools would write — a project from the packager,
/// products from `xcodebuild` — so the stage's own product discovery, bundle-id
/// check and event order are exercised rather than skipped.
///
/// This is not a replacement for the real toolchain: `PackagingToolchainTests`
/// runs the packager and `xcodebuild` for real. This double exists so the parts
/// around them (argv, patch, events, error mapping) can be asserted in
/// milliseconds and without a signed-in Xcode.
final class ScriptedToolchain: @unchecked Sendable {
    struct Invocation: Equatable {
        var tool: String
        var arguments: [String]
    }

    enum Failure {
        case none
        /// `xcodebuild -version` fails. This is `xcode-select` pointing at the
        /// Command Line Tools, or Xcode never launched.
        case preflight(String)
        /// The packager refuses, with `output` on stderr.
        case packager(String)
        /// `xcodebuild -list` fails, with `output` on stderr.
        case list(String)
        /// `xcodebuild build` fails, with `output` on stderr.
        case build(String)
        /// `codesign` fails, with `output` on stderr.
        case codesign(String)
        /// `sips` fails, with `output` on stderr.
        case icon(String)
    }

    private let lock = NSLock()
    private var recorded: [Invocation] = []
    private var failure: Failure = .none

    /// Written into the products instead of the id the project declares, so a test
    /// can reproduce a build that ignored the patch.
    var appexBundleIDOverride: String?

    /// Signing identities `security find-identity` reports.
    var identities: [String] = [
        #"  1) 8B40E8ABFFCEF284AA29509642507AC600AFEE33 "Apple Development: Jane Doe (CS3U3MX3Z4)""#
    ]

    /// When true, the packager stores the app name inside the project in
    /// decomposed (NFD) form even though it was given the precomposed (NFC)
    /// argv string — the drift that makes a byte-exact `-scheme` lookup fail
    /// on a non-ASCII name while both strings print identically.
    var packagerWritesSchemeInNFD = false

    func fail(_ failure: Failure) {
        lock.lock()
        self.failure = failure
        lock.unlock()
    }

    var invocations: [Invocation] {
        lock.lock()
        defer { lock.unlock() }
        return recorded
    }

    func invocation(of tool: String, containing argument: String? = nil) -> Invocation? {
        invocations.first { invocation in
            invocation.tool == tool
                && (argument.map(invocation.arguments.contains) ?? true)
        }
    }

    private func record(_ invocation: Invocation) {
        lock.lock()
        recorded.append(invocation)
        lock.unlock()
    }

    private var currentFailure: Failure {
        lock.lock()
        defer { lock.unlock() }
        return failure
    }

    /// The launcher to hand to `PackagingStage`.
    var launcher: ToolLauncher {
        { [self] tool, arguments, directory, _, _ in
            try respond(tool: tool, arguments: arguments, directory: directory)
        }
    }

    private func respond(tool: String, arguments: [String], directory: URL?) throws -> ToolResult {
        record(Invocation(tool: tool, arguments: arguments))

        switch (tool, arguments.first) {
        case (SystemTool.xcodebuild, "-version"):
            if case .preflight(let output) = currentFailure {
                return ToolResult(exitCode: 1, stdout: "", stderr: output)
            }
            return ToolResult(exitCode: 0, stdout: "Xcode 27.2\nBuild version 27B52", stderr: "")

        case (SystemTool.xcodebuild, "-list"):
            if case .list(let output) = currentFailure {
                return ToolResult(exitCode: 1, stdout: "", stderr: output)
            }
            return listSchemes(arguments: arguments)

        case (SystemTool.security, "find-identity"):
            return ToolResult(exitCode: 0, stdout: identities.joined(separator: "\n"), stderr: "")

        case (SystemTool.xcrun, "safari-web-extension-packager"):
            if case .packager(let output) = currentFailure {
                return ToolResult(exitCode: 1, stdout: "", stderr: output)
            }
            return try writeProject(arguments: arguments)

        case (SystemTool.xcodebuild, _):
            if case .build(let output) = currentFailure {
                return ToolResult(exitCode: 65, stdout: "", stderr: output)
            }
            return try writeProducts(arguments: arguments)

        case (SystemTool.codesign, "-dvv"):
            // What the verifier reads to tell an ad-hoc signature from a team one.
            return ToolResult(
                exitCode: 0,
                stdout: "",
                stderr: "Executable=\(directory?.path ?? "")\nSignature=adhoc\nTeamIdentifier=not set\n"
            )

        case (SystemTool.sips, _):
            if case .icon(let output) = currentFailure {
                return ToolResult(exitCode: 1, stdout: "", stderr: output)
            }
            return resizedImage(arguments)

        case (SystemTool.iconutil, _):
            if case .icon(let output) = currentFailure {
                return ToolResult(exitCode: 1, stdout: "", stderr: output)
            }
            return packIconset(arguments)

        case (SystemTool.codesign, _):
            if case .codesign(let output) = currentFailure {
                return ToolResult(exitCode: 1, stdout: "", stderr: output)
            }
            // `--verify --deep --strict` and the `--force --sign` calls both land
            // here and pass.
            return ToolResult(exitCode: 0, stdout: "", stderr: "")

        case (Verifier.plutil, _):
            return plutil(arguments)

        case (Installer.pluginkit, "-a"):
            // Only a queued add, the way the real tool answers: the path is kept
            // so the read-back below can list it once the daemon would have.
            addAppex(arguments.last ?? "")
            return ToolResult(exitCode: 0, stdout: "", stderr: "")

        case (Installer.pluginkit, "-r"):
            removeAppex(arguments.last ?? "")
            return ToolResult(exitCode: 0, stdout: "", stderr: "")

        case (Installer.pluginkit, _):
            return ToolResult(exitCode: 0, stdout: appexListing, stderr: "")

        default:
            return ToolResult(exitCode: 0, stdout: "", stderr: "")
        }
    }

    /// Appex paths `pluginkit -a` queued, each with the UUID the daemon would
    /// assign it, so the read-back lists them the way the real one does.
    private var queuedAppexes: [(path: String, uuid: String)] = []

    private func addAppex(_ path: String) {
        lock.lock()
        queuedAppexes.append((path, UUID().uuidString))
        lock.unlock()
    }

    /// What `pluginkit -r` removed, so a copy the daemon dropped stops listing.
    private func removeAppex(_ path: String) {
        lock.lock()
        queuedAppexes.removeAll { $0.path == path }
        lock.unlock()
    }

    /// What `pluginkit -mAvvv -i` prints for a queued appex: one block per
    /// registered copy, the path before the UUID — which is the proof the
    /// install waits for, because a fresh add always gets a fresh UUID.
    private var appexListing: String {
        lock.lock()
        defer { lock.unlock() }
        return queuedAppexes
            .map { "  Path = \($0.path)\n  UUID = \($0.uuid)\n" }
            .joined()
    }

    /// `sips -z <px> <px> <source> --out <dest>`: writes the destination the way
    /// the real tool does, so the assembly's "did the file appear" check is
    /// exercised rather than assumed.
    private func resizedImage(_ arguments: [String]) -> ToolResult {
        guard let source = arguments.dropFirst(3).first,
              let flag = arguments.firstIndex(of: "--out"),
              flag + 1 < arguments.count
        else {
            return ToolResult(exitCode: 1, stdout: "", stderr: "missing arguments")
        }
        let destination = URL(fileURLWithPath: arguments[flag + 1])
        do {
            try FileManager.default.createDirectory(
                at: destination.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try Data("sips".utf8).write(to: destination)
        } catch {
            return ToolResult(exitCode: 1, stdout: "", stderr: "\(error)")
        }
        return ToolResult(exitCode: 0, stdout: source, stderr: "")
    }

    /// `iconutil -c icns <iconset> -o <dest>`: writes the `.icns` file.
    private func packIconset(_ arguments: [String]) -> ToolResult {
        guard let flag = arguments.firstIndex(of: "-o"), flag + 1 < arguments.count else {
            return ToolResult(exitCode: 1, stdout: "", stderr: "missing -o")
        }
        let destination = URL(fileURLWithPath: arguments[flag + 1])
        do {
            try FileManager.default.createDirectory(
                at: destination.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try Data("icns".utf8).write(to: destination)
        } catch {
            return ToolResult(exitCode: 1, stdout: "", stderr: "\(error)")
        }
        return ToolResult(exitCode: 0, stdout: "", stderr: "")
    }

    /// Answers `plutil -extract CFBundleIdentifier raw -o - <path>` from the
    /// plist on disk, so the verifier reads the same value a build would write.
    private func plutil(_ arguments: [String]) -> ToolResult {
        guard let path = arguments.last,
              let data = FileManager.default.contents(atPath: path),
              let dict = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              let identifier = dict["CFBundleIdentifier"] as? String
        else {
            return ToolResult(exitCode: 1, stdout: "", stderr: "No value at that key path")
        }
        return ToolResult(exitCode: 0, stdout: identifier + "\n", stderr: "")
    }

    // MARK: - What the real tools would write

    /// A project shaped like the one Xcode 27's packager writes.
    ///
    /// Three details are copied from the real tool because the stage depends on
    /// them: the project is nested one level down in a folder named after the
    /// app, the file is JSON with trailing commas, and — this is the bug the
    /// stage exists to fix — the app's bundle id is derived from the given
    /// identifier's first two components plus the app name, while the
    /// extension's comes from the given identifier itself. The two disagree, so
    /// the build's prefix check fails until the project is patched.
    private func writeProject(arguments: [String]) throws -> ToolResult {
        func value(after flag: String) -> String? {
            guard let index = arguments.firstIndex(of: flag), index + 1 < arguments.count
            else { return nil }
            return arguments[index + 1]
        }
        guard let location = value(after: "--project-location"),
              let name = value(after: "--app-name"),
              let identifier = value(after: "--bundle-identifier")
        else {
            return ToolResult(exitCode: 1, stdout: "", stderr: "missing arguments")
        }

        let project = URL(fileURLWithPath: location)
            .appendingPathComponent(name, isDirectory: true)
            .appendingPathComponent("\(name).xcodeproj", isDirectory: true)
        try FileManager.default.createDirectory(at: project, withIntermediateDirectories: true)
        // The folder and project file keep the name as given; only the names
        // stored inside the project may come back normalized differently.
        let storedName = packagerWritesSchemeInNFD
            ? name.decomposedStringWithCanonicalMapping
            : name
        try ScriptedToolchain.projectText(
            appName: storedName,
            appBundleID: ScriptedToolchain.packagerAppID(identifier: identifier, appName: storedName),
            appexBundleID: "\(identifier).Extension"
        ).write(
            to: project.appendingPathComponent("project.xcproj"),
            atomically: true,
            encoding: .utf8
        )
        return ToolResult(exitCode: 0, stdout: "Xcode Project Location: \(project.path)", stderr: "")
    }

    /// What the packager derives for the app target: the identifier's first two
    /// components, then the app name.
    static func packagerAppID(identifier: String, appName: String) -> String {
        identifier.split(separator: ".").prefix(2).joined(separator: ".") + "." + appName
    }

    /// Products that honour the patched project, so the stage's bundle-id check
    /// passes exactly when the patch was right.
    private func writeProducts(arguments: [String]) throws -> ToolResult {
        func value(after flag: String) -> String? {
            guard let index = arguments.firstIndex(of: flag), index + 1 < arguments.count
            else { return nil }
            return arguments[index + 1]
        }
        guard let projectPath = value(after: "-project"),
              let name = value(after: "-scheme"),
              let derived = value(after: "-derivedDataPath")
        else {
            return ToolResult(exitCode: 1, stdout: "", stderr: "missing arguments")
        }

        let identifiers = try ScriptedToolchain.identifiers(
            in: URL(fileURLWithPath: projectPath)
        )
        let products = URL(fileURLWithPath: derived)
            .appendingPathComponent("Build/Products/Release", isDirectory: true)
        let app = products.appendingPathComponent("\(name).app", isDirectory: true)
        let plugins = app.appendingPathComponent("Contents/PlugIns", isDirectory: true)
        let appex = plugins.appendingPathComponent("\(name) Extension.appex", isDirectory: true)

        try writePlist(
            to: app.appendingPathComponent("Contents/Info.plist"),
            bundleID: identifiers.app
        )
        try writePlist(
            to: appex.appendingPathComponent("Contents/Info.plist"),
            bundleID: appexBundleIDOverride ?? identifiers.appex
        )
        return ToolResult(exitCode: 0, stdout: "** BUILD SUCCEEDED **", stderr: "")
    }

    private func writePlist(to url: URL, bundleID: String) throws {
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        let plist: [String: Any] = [
            "CFBundleIdentifier": bundleID,
            "CFBundleShortVersionString": "1.0",
        ]
        let data = try PropertyListSerialization.data(
            fromPropertyList: plist,
            format: .xml,
            options: 0
        )
        try data.write(to: url)
    }

    /// `xcodebuild -project <proj> -list`: the schemes a project with no
    /// explicit scheme files gets are the autocreated ones, named after the
    /// targets stored in the project file — in whatever normalization the
    /// packager wrote them.
    private func listSchemes(arguments: [String]) -> ToolResult {
        func value(after flag: String) -> String? {
            guard let index = arguments.firstIndex(of: flag), index + 1 < arguments.count
            else { return nil }
            return arguments[index + 1]
        }
        guard let projectPath = value(after: "-project") else {
            return ToolResult(exitCode: 1, stdout: "", stderr: "missing -project")
        }
        let project = URL(fileURLWithPath: projectPath)
        guard let names = try? ScriptedToolchain.targetNames(in: project) else {
            return ToolResult(exitCode: 1, stdout: "", stderr: "no such project")
        }
        var out = "Project '\(project.deletingPathExtension().lastPathComponent)':\n"
        out += "    Targets:\n"
        for name in names { out += "        \(name)\n" }
        out += "    Build configurations:\n        Debug\n        Release\n"
        out += "    Schemes:\n"
        for name in names { out += "        \(name)\n" }
        return ToolResult(exitCode: 0, stdout: out, stderr: "")
    }

    // MARK: - Reading the patched project

    /// The target names in the project file, read the way `-list` reports them.
    static func targetNames(in project: URL) throws -> [String] {
        let url = project.appendingPathComponent("project.xcproj")
        let text = try String(contentsOf: url, encoding: .utf8)
        let document = try JSONC.parse(text)
        return (document["targets"]?.arrayValue ?? [])
            .compactMap { $0["name"]?.stringValue }
    }

    /// The two ids in the project file, read the way a build would read them.
    static func identifiers(in project: URL) throws -> (app: String, appex: String) {
        let url = project.appendingPathComponent("project.xcproj")
        let text = try String(contentsOf: url, encoding: .utf8)
        let document = try JSONC.parse(text)
        let targets = document["targets"]?.arrayValue ?? []

        var app: String?
        var appex: String?
        for target in targets {
            let type = target["product-type"]?.stringValue
            let id = target["build-settings"]?["PRODUCT_BUNDLE_IDENTIFIER"]?.stringValue
            switch type {
            case "application": app = id
            case "app-extension": appex = id
            default: continue
            }
        }
        guard let app, let appex else {
            throw CocoaError(.fileReadCorruptFile)
        }
        return (app, appex)
    }

    /// A trimmed copy of the packager's output: the two targets, their settings,
    /// a key the stage must not touch, and the trailing commas the real file has.
    static func projectText(
        appName: String,
        appBundleID: String,
        appexBundleID: String
    ) -> String {
        """
        {
          "default-configuration": "Release",
          "configurations": [
            "Debug",
            "Release",
          ],
          "targets": [
            {
              "name": "\(appName)",
              "product-type": "application",
              "build-settings": {
                "CURRENT_PROJECT_VERSION": "1",
                "ENABLE_APP_SANDBOX": "YES",
                "MARKETING_VERSION": "1.0",
                "PRODUCT_BUNDLE_IDENTIFIER": "\(appBundleID)",
                "PRODUCT_NAME": "$(TARGET_NAME)",
              },
            }, {
              "name": "\(appName) Extension",
              "product-type": "app-extension",
              "build-settings": {
                "CURRENT_PROJECT_VERSION": "1",
                "MARKETING_VERSION": "1.0",
                "PRODUCT_BUNDLE_IDENTIFIER": "\(appexBundleID)",
                "SKIP_INSTALL": "YES",
              },
            },
          ],
        }
        """
    }
}
