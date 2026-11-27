import EngineManifest
import Foundation

/// Patches the Xcode project `safari-web-extension-packager` wrote.
///
/// The packager is a template generator, not a build tool: it takes the names it
/// is given and interpolates them into a project of its own design. Two of its
/// interpolations are wrong for this pipeline, and one of them breaks the build
/// outright:
///
/// - the app target's `PRODUCT_BUNDLE_IDENTIFIER` is built from the *app name*,
///   not from `--bundle-identifier`, while the extension target's is built from
///   `--bundle-identifier`. The two therefore disagree unless the name happens to
///   slug to the id, and `xcodebuild` then refuses the build with "Embedded
///   binary's bundle identifier is not prefixed with the parent app's bundle
///   identifier".
/// - `MARKETING_VERSION` is hardcoded to `1.0`, so the converted app would claim a
///   version the extension does not have — the Safari settings pane shows it, and
///   an update that only bumps the extension would look like no update at all.
///
/// So the ids are rewritten to the pair the app asked for, and the version to the
/// one `manifest.json` declares. Nothing else in the project is touched.
///
/// Two project formats are handled because the packager writes whichever one its
/// Xcode uses: `project.xcproj` (a JSON dialect, Xcode 26 and later) and
/// `project.pbxproj` (the OpenStep-style text file older Xcodes write).
public enum XcodeProject {
    /// The suffix the engine gives an app extension. Safari only loads an app
    /// extension whose bundle id is nested under the containing app's, so this is
    /// a functional requirement, not a naming preference.
    public static let extensionSuffix = ".appex"

    /// Suffixes read as "this is the extension target". The packager writes the
    /// first one and the engine writes the second, so recognising both is what
    /// makes patching idempotent.
    public static let extensionSuffixes = [".Extension", extensionSuffix]

    static let jsonFileName = "project.xcproj"
    static let legacyFileName = "project.pbxproj"

    public struct Identifiers: Sendable, Equatable {
        /// The containing app's bundle id.
        public let app: String
        /// The app extension's bundle id, which Safari requires to be prefixed by
        /// the app's.
        public let appex: String

        public init(app: String, appex: String) {
            self.app = app
            self.appex = appex
        }
    }

    /// The two version strings the project needs, derived from `manifest.json`.
    ///
    /// A Chrome version is one to four dot-separated integers; `CFBundleVersion`
    /// takes the same shape, but `CFBundleShortVersionString` is shown to the user
    /// and Apple documents it as `x.y.z`. So the marketing version is the first
    /// three components and the build number keeps all four, which is what makes
    /// re-converting `1.0.0.4` after `1.0.0.3` look like an update.
    public struct Version: Sendable, Equatable {
        public let marketing: String
        public let build: String

        public init(manifestVersion: String) {
            var components: [String] = []
            for piece in manifestVersion.split(separator: ".") {
                // `1.0.0-beta` is a real version string in the wild. Keep the
                // numeric prefix and drop the rest rather than failing a build
                // over a pre-release label Safari does not accept either.
                let digits = piece.prefix { $0.isASCII && $0.isNumber }
                guard !digits.isEmpty else { continue }
                components.append(String(digits))
            }

            guard !components.isEmpty else {
                // The manifest loader guarantees a non-empty version, so this is
                // only reachable for a version with no digits at all. A project
                // Xcode can build beats a correct-looking failure.
                self.marketing = "1.0"
                self.build = "1"
                return
            }
            self.marketing = components.prefix(3).joined(separator: ".")
            self.build = components.prefix(4).joined(separator: ".")
        }
    }

    public enum PatchError: Error, Equatable, CustomStringConvertible {
        case notFound(String)
        case unreadable(String)
        case malformed(String)

        public var description: String {
            switch self {
            case .notFound(let path): return "no Xcode project at \(path)"
            case .unreadable(let path): return "cannot read \(path)"
            case .malformed(let reason): return reason
            }
        }
    }

    /// The project bundle inside `directory`, or nil when the packager wrote none.
    ///
    /// The packager does not write at `--project-location` itself: it wraps
    /// everything in a folder named after the app, so the project lands at
    /// `<location>/<AppName>/<AppName>.xcodeproj`. This searches a shallow few
    /// levels and returns the first project it meets, which is the packager's own
    /// whatever the app is called.
    public static func project(in directory: URL) -> URL? {
        let manager = FileManager.default
        var level = [directory]
        for _ in 0..<3 {
            var next: [URL] = []
            for candidate in level {
                guard let entries = try? manager.contentsOfDirectory(
                    at: candidate,
                    includingPropertiesForKeys: [.isDirectoryKey]
                ) else { continue }
                let sorted = entries.sorted { $0.lastPathComponent < $1.lastPathComponent }
                if let project = sorted.first(where: { $0.pathExtension == "xcodeproj" }) {
                    return project
                }
                // Descend into real directories only: a folder named after an
                // app whose name contains a dot ("Raindrop.io") has a non-empty
                // pathExtension, so filtering on the extension being empty
                // would treat it as a file and never find the project inside.
                next.append(contentsOf: sorted.filter { entry in
                    var isDirectory: ObjCBool = false
                    return entry.pathExtension != "xcodeproj"
                        && manager.fileExists(atPath: entry.path, isDirectory: &isDirectory)
                        && isDirectory.boolValue
                })
            }
            if next.isEmpty { return nil }
            level = next
        }
        return nil
    }

    public static func patch(
        project: URL,
        identifiers: Identifiers,
        version: Version
    ) throws {
        let manager = FileManager.default
        let json = project.appendingPathComponent(jsonFileName)
        let legacy = project.appendingPathComponent(legacyFileName)

        if manager.fileExists(atPath: json.path) {
            try patchJSON(at: json, identifiers: identifiers, version: version)
        } else if manager.fileExists(atPath: legacy.path) {
            try patchLegacy(at: legacy, identifiers: identifiers, version: version)
        } else {
            throw PatchError.notFound(project.path)
        }
    }

    // MARK: - JSON project

    /// Rewrites the two targets' settings and writes the file back as plain JSON.
    ///
    /// Plain JSON, not the trailing-comma dialect it was read in: strict JSON is
    /// a subset of what Xcode's own parser accepts, and a file that a plain
    /// `JSONSerialization` can read is also one a person can diff. Key order and
    /// unknown keys survive, because `JSONValue` keeps both.
    static func patchJSON(
        at url: URL,
        identifiers: Identifiers,
        version: Version
    ) throws {
        guard let text = try? String(contentsOf: url, encoding: .utf8) else {
            throw PatchError.unreadable(url.path)
        }
        let document: JSONValue
        do {
            document = try JSONC.parse(text)
        } catch {
            throw PatchError.malformed("\(url.path): \(error)")
        }
        guard case .object(let root) = document else {
            throw PatchError.malformed("\(url.path): the project is not an object")
        }
        guard let targets = root.first(where: { $0.0 == "targets" })?.1.arrayValue else {
            throw PatchError.malformed("\(url.path): the project has no targets")
        }

        var patched: [JSONValue] = []
        var foundApp = false
        var foundExtension = false

        for target in targets {
            guard case .object(let fields) = target else {
                patched.append(target)
                continue
            }
            let productType = fields.first { $0.0 == "product-type" }?.1.stringValue
            let bundleID: String
            switch productType {
            case "application":
                bundleID = identifiers.app
                foundApp = true
            case "app-extension":
                bundleID = identifiers.appex
                foundExtension = true
            default:
                // A future packager may add a target this pipeline knows nothing
                // about; leaving it alone is the only safe rewrite.
                patched.append(target)
                continue
            }

            let settings = [
                ("PRODUCT_BUNDLE_IDENTIFIER", bundleID),
                ("MARKETING_VERSION", version.marketing),
                ("CURRENT_PROJECT_VERSION", version.build),
            ]
            patched.append(.object(withBuildSettings(settings, in: fields)))
        }

        guard foundApp, foundExtension else {
            throw PatchError.malformed(
                "\(url.path): no \(foundApp ? "extension" : "app") target to patch"
            )
        }

        let rewritten = with(field: "targets", replacedBy: .array(patched), in: root)
        do {
            try Data((render(.object(rewritten)) + "\n").utf8).write(to: url)
        } catch {
            throw PatchError.malformed("\(url.path): \(error)")
        }
    }

    /// Replaces the three keys inside a target's `build-settings` object, adding
    /// the object when the target has none.
    private static func withBuildSettings(
        _ settings: [(String, String)],
        in target: [(String, JSONValue)]
    ) -> [(String, JSONValue)] {
        var fields = target
        let index = fields.firstIndex { $0.0 == "build-settings" }

        if let index, case .object(let existing) = fields[index].1 {
            var object = existing
            for (key, value) in settings {
                object = XcodeProject.with(field: key, replacedBy: .string(value), in: object)
            }
            fields[index].1 = .object(object)
            return fields
        }

        var object: [(String, JSONValue)] = []
        for (key, value) in settings {
            object = XcodeProject.with(field: key, replacedBy: .string(value), in: object)
        }
        fields = XcodeProject.with(field: "build-settings", replacedBy: .object(object), in: fields)
        return fields
    }

    /// A field-set that keeps the key where it was, and appends it when absent.
    private static func with(
        field: String,
        replacedBy value: JSONValue,
        in pairs: [(String, JSONValue)]
    ) -> [(String, JSONValue)] {
        var out = pairs
        for index in out.indices where out[index].0 == field {
            out[index].1 = value
            return out
        }
        out.append((field, value))
        return out
    }

    // MARK: - Legacy project

    /// Rewrites the three settings as text, leaving every other byte alone.
    ///
    /// `project.pbxproj` is not JSON and has no parser in Foundation, so it is
    /// patched line by line. Only whole `KEY = value;` assignments are rewritten,
    /// which is the shape Xcode writes them in and the reason this stays safe
    /// without understanding the file.
    static func patchLegacy(
        at url: URL,
        identifiers: Identifiers,
        version: Version
    ) throws {
        guard let text = try? String(contentsOf: url, encoding: .utf8) else {
            throw PatchError.unreadable(url.path)
        }

        var patched = replace(named: "PRODUCT_BUNDLE_IDENTIFIER", in: text) { current in
            // The packager is the one that put the suffix there, so it is what
            // tells the app target from the extension target.
            let isExtension = XcodeProject.extensionSuffixes.contains { current.hasSuffix($0) }
            return isExtension ? identifiers.appex : identifiers.app
        }
        patched = replace(named: "MARKETING_VERSION", in: patched) { _ in version.marketing }
        patched = replace(named: "CURRENT_PROJECT_VERSION", in: patched) { _ in version.build }

        guard patched != text || text.contains("PRODUCT_BUNDLE_IDENTIFIER") else {
            throw PatchError.malformed("\(url.path): no product settings to patch")
        }
        do {
            try Data(patched.utf8).write(to: url)
        } catch {
            throw PatchError.malformed("\(url.path): \(error)")
        }
    }

    /// Rewrites every `KEY = value;` line, preserving indentation and the rest of
    /// the file byte for byte.
    static func replace(
        named key: String,
        in text: String,
        value: (String) -> String
    ) -> String {
        let prefix = key + " = "
        var out: [String] = []
        out.reserveCapacity(text.count)

        // Joined with the separator rather than appended after every line: a
        // text that ends in "\n" splits into a trailing empty element, and
        // appending "\n" to that element would grow the file by one newline on
        // every pass — which makes the patch non-idempotent and breaks the
        // "everything the patch does not own is byte-identical" promise.
        for line in text.split(separator: "\n", omittingEmptySubsequences: false) {
            let indent = line.prefix { $0 == " " || $0 == "\t" }
            let body = line.dropFirst(indent.count)
            guard body.hasPrefix(prefix) else {
                out.append(String(line))
                continue
            }

            var current = String(body.dropFirst(prefix.count))
            if current.hasSuffix(";") { current.removeLast() }
            if current.count >= 2, current.hasPrefix("\""), current.hasSuffix("\"") {
                current = String(current.dropFirst().dropLast())
            }
            out.append(String(indent) + prefix + XcodeProject.quote(value(current)) + ";")
        }
        return out.joined(separator: "\n")
    }

    /// Quotes a pbxproj value the way Xcode does: bare when it is a plain token,
    /// quoted otherwise.
    static func quote(_ value: String) -> String {
        let plain = !value.isEmpty && value.allSatisfy { character in
            character.isASCII
                && (character.isLetter || character.isNumber
                    || character == "." || character == "_" || character == "-")
        }
        return plain ? value : "\"" + value.replacingOccurrences(of: "\"", with: "\\\"") + "\""
    }

    // MARK: - Rendering

    /// Pretty-printed JSON: the project keeps a line per setting, so a diff of two
    /// converted extensions stays readable.
    ///
    /// Hand-rolled because `JSONValue.serialized()` writes one line, which is
    /// right for a log line and wrong for a file a person may open.
    static func render(_ value: JSONValue, depth: Int = 0) -> String {
        let pad = String(repeating: "  ", count: depth)
        let inner = String(repeating: "  ", count: depth + 1)

        switch value {
        case .object(let pairs):
            guard !pairs.isEmpty else { return "{}" }
            let body = pairs.map { pair in
                // A key is a string, and `serialized()` is the one place the
                // escaping rules live.
                inner + JSONValue.string(pair.0).serialized() + ": "
                    + render(pair.1, depth: depth + 1)
            }
            return "{\n" + body.joined(separator: ",\n") + "\n" + pad + "}"

        case .array(let items):
            guard !items.isEmpty else { return "[]" }
            let body = items.map { inner + render($0, depth: depth + 1) }
            return "[\n" + body.joined(separator: ",\n") + "\n" + pad + "]"

        default:
            return value.serialized()
        }
    }
}
