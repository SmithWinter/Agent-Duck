import EngineManifest
import Foundation

/// One field `emit` rewrote in `manifest.json`.
///
/// The manifest is a document, not bytes a transform can edit in place, so it
/// carries its own change record instead of a `Change` from the transform stage.
/// Everything the report needs is here: which rule fired, which field it touched,
/// and both values.
public struct ManifestChange: Sendable, Equatable {
    /// `mv3.service-worker`, `manifest.version`, …
    public let id: TransformID
    /// The manifest key, dotted down to the value: `background.service_worker`.
    public let field: String
    /// The old value, serialised. `nil` when the field was removed.
    public let before: String?
    /// The new value, serialised. `nil` when the field was removed.
    public let after: String?

    public init(id: TransformID, field: String, before: String?, after: String?) {
        self.id = id
        self.field = field
        self.before = before
        self.after = after
    }

    /// Both spans, the same measure a file transform reports. Replacing 100 bytes
    /// with 100 different bytes is a change, not a no-op with a zero delta.
    public var diffBytes: Int {
        (before?.utf8.count ?? 0) + (after?.utf8.count ?? 0)
    }
}

/// The whole result of rewriting one manifest: the document to write, what
/// changed, and what the browser will not do that Chrome would have.
public struct ManifestRewrite: Sendable {
    public let document: JSONValue
    public let changes: [ManifestChange]
    public let issues: [Issue]

    public init(document: JSONValue, changes: [ManifestChange], issues: [Issue]) {
        self.document = document
        self.changes = changes
        self.issues = issues
    }
}

/// Chrome's `manifest.json` turned into the one Safari reads.
///
/// A pure function of the parsed document, for the same reason a transform is:
/// the stages that write to the user's disk can be tested without writing to it.
///
/// Only changes a Safari Web Extension actually needs are made. Every rewrite
/// here is traceable to a document:
///
/// - `mv3.service-worker` — Safari has no service worker for extensions
///   (`docs/specs/transform-contract.md` §5, and the background page is what the
///   packager builds).
/// - `manifest.unsupported-permissions` — the rows that are `blocked` on every
///   Safari version in `docs/specs/compatibility-model.md` §3. A capability that
///   Safari gained later is *not* stripped: removing it would delete a feature
///   that works.
/// - `manifest.side-panel` — the same table's `manifest.side_panel` row.
/// - `manifest.safari-settings` — `strict_min_version` has exactly one home, and
///   this is it (§5.6).
/// - `manifest.version` — a bundle version is not a Chrome version.
/// - `mv3.content-security-policy` / `mv2.content-security-policy` — the shape
///   follows `manifest_version`, and the two shapes are not interchangeable.
/// - `mv3.web-accessible-resources` / `mv2.web-accessible-resources` — same.
public enum ManifestTransform {
    /// The oldest Safari that runs an MV3 extension. Written to
    /// `browser_specific_settings.safari.strict_min_version`, which is the only
    /// field Safari reads it from.
    public static let minimumSafariVersion = "16.4"

    /// `CFBundleShortVersionString` is at most three integers.
    static let maximumVersionComponents = 3

    /// Chrome's per-component ceiling for `version`.
    static let maximumVersionComponent = 65_535

    public struct UnsupportedPermission: Sendable, Equatable {
        public let name: String
        /// Why the browser cannot honour it, in the words the report shows.
        public let reason: String

        public init(name: String, reason: String) {
            self.name = name
            self.reason = reason
        }
    }

    /// Permissions no Safari version implements. Only rows that are `blocked`
    /// across the whole version matrix belong here
    /// (`docs/specs/compatibility-model.md` §3); a permission that arrived in a
    /// later Safari stays, because taking it away would remove a feature that
    /// works on the user's machine.
    public static let unsupportedPermissions: [UnsupportedPermission] = [
        UnsupportedPermission(
            name: "webRequestBlocking",
            reason: "Safari can observe a request but cannot cancel it"
        ),
        UnsupportedPermission(
            name: "sidePanel",
            reason: "Safari has no side panel"
        ),
    ]

    public static func apply(_ manifest: Manifest) -> ManifestRewrite {
        var document = manifest.document
        var changes: [ManifestChange] = []
        var issues: [Issue] = []

        let isMV3 = manifest.version == .mv3

        if isMV3 {
            rewriteServiceWorker(&document, &changes, &issues)
        }
        rewriteVersion(&document, &changes, &issues)
        rewritePermissions(&document, &changes, &issues)
        rewriteSidePanel(&document, &changes, &issues)
        rewriteSafariSettings(&document, &changes)
        rewriteContentSecurityPolicy(&document, &changes, &issues, isMV3: isMV3)
        rewriteWebAccessibleResources(&document, &changes, &issues, isMV3: isMV3)

        return ManifestRewrite(document: document, changes: changes, issues: issues)
    }

    // MARK: - background

    /// MV3 names one worker script; Safari wants a background page with a script
    /// list. The file does not move, so `background.scripts` is the worker's own
    /// path and the extension keeps loading the same code.
    private static func rewriteServiceWorker(
        _ document: inout JSONValue,
        _ changes: inout [ManifestChange],
        _ issues: inout [Issue]
    ) {
        guard let background = document["background"], background.objectValue != nil else { return }
        guard let worker = background["service_worker"]?.stringValue, !worker.isEmpty else { return }

        var scripts = background["scripts"]?.stringArray ?? []
        if !scripts.contains(worker) { scripts.append(worker) }

        // `type` is kept: an author who declared a module worker wrote `import`
        // statements, and dropping the declaration would not make them a classic
        // script.
        var fields: [(String, JSONValue)] = []
        if let type = background["type"] { fields.append(("type", type)) }
        fields.append(("scripts", .array(scripts.map { .string($0) })))
        fields.append(("persistent", .bool(false)))

        let rewritten = JSONValue.object(fields)
        document = replacing(document, "background", with: rewritten)

        changes.append(ManifestChange(
            id: TransformID("mv3.service-worker"),
            field: "background.service_worker",
            before: JSONValue.string(worker).serialized(),
            after: rewritten.serialized()
        ))
        issues.append(Issue(
            severity: .warning,
            category: "background",
            message: "\"\(worker)\" runs as a non-persistent background page: Safari has no "
                + "service worker for extensions, so state held in memory is lost when it is unloaded",
            file: Manifest.fileName
        ))
    }

    // MARK: - version

    private static func rewriteVersion(
        _ document: inout JSONValue,
        _ changes: inout [ManifestChange],
        _ issues: inout [Issue]
    ) {
        guard let original = document["version"]?.stringValue else { return }
        let normalized = normalizeVersion(original)
        guard normalized != original else { return }

        document = replacing(document, "version", with: .string(normalized))
        changes.append(ManifestChange(
            id: TransformID("manifest.version"),
            field: "version",
            before: JSONValue.string(original).serialized(),
            after: JSONValue.string(normalized).serialized()
        ))
        issues.append(Issue(
            severity: .info,
            category: "manifest",
            message: "version \"\(original)\" is not a bundle version Safari can carry; "
                + "wrote \"\(normalized)\"",
            file: Manifest.fileName
        ))
    }

    /// `1.2.3.4-beta` is a legal Chrome version and not a legal bundle version:
    /// three integer components at most, digits only, each at most 65535.
    ///
    /// Padding a single component to `major.0` rather than leaving `major`: the
    /// value ends up in `CFBundleShortVersionString`, which is written
    /// `major.minor`.
    public static func normalizeVersion(_ value: String) -> String {
        var components: [String] = []
        for part in value.split(separator: ".") {
            let digits = part.filter { $0.isNumber }
            guard !digits.isEmpty else { continue }
            let number = min(Int(digits) ?? maximumVersionComponent, maximumVersionComponent)
            components.append(String(number))
        }
        guard !components.isEmpty else { return "1.0" }
        if components.count == 1 { components.append("0") }
        return components.prefix(maximumVersionComponents).joined(separator: ".")
    }

    // MARK: - permissions

    private static func rewritePermissions(
        _ document: inout JSONValue,
        _ changes: inout [ManifestChange],
        _ issues: inout [Issue]
    ) {
        for key in ["permissions", "optional_permissions"] {
            guard let list = document[key]?.arrayValue else { continue }

            var kept: [JSONValue] = []
            var dropped: [UnsupportedPermission] = []
            for entry in list {
                guard let name = entry.stringValue,
                      let unsupported = unsupportedPermissions.first(where: { $0.name == name })
                else {
                    kept.append(entry)
                    continue
                }
                dropped.append(unsupported)
            }
            guard !dropped.isEmpty else { continue }

            // An empty list stays as an empty list: removing the key as well
            // would be a second, undeclared change.
            document = replacing(document, key, with: .array(kept))

            for entry in dropped {
                changes.append(ManifestChange(
                    id: TransformID("manifest.unsupported-permissions"),
                    field: "\(key)[\(entry.name)]",
                    before: JSONValue.string(entry.name).serialized(),
                    after: nil
                ))
                issues.append(Issue(
                    severity: .warning,
                    category: "permission",
                    message: "\"\(entry.name)\" was removed from \(key): \(entry.reason)",
                    file: Manifest.fileName
                ))
            }
        }
    }

    /// A side panel is a manifest key as well as a permission, and the key
    /// declares a page Safari will never show.
    private static func rewriteSidePanel(
        _ document: inout JSONValue,
        _ changes: inout [ManifestChange],
        _ issues: inout [Issue]
    ) {
        guard let panel = document["side_panel"], panel.objectValue != nil else { return }
        let page = panel["default_path"]?.stringValue

        document = replacing(document, "side_panel", with: nil)
        changes.append(ManifestChange(
            id: TransformID("manifest.side-panel"),
            field: "side_panel",
            before: panel.serialized(),
            after: nil
        ))
        issues.append(Issue(
            severity: .warning,
            category: "manifest",
            message: (page.map { "side_panel (\($0))" } ?? "side_panel")
                + " was removed: Safari has no side panel",
            file: Manifest.fileName
        ))
    }

    // MARK: - browser_specific_settings

    /// `strict_min_version` lives in exactly one place for Safari. Everything
    /// else in the object is preserved, including the `gecko` block: flattening
    /// it or inventing an empty one flips the bundle's own "am I on Firefox"
    /// check and sends it down the wrong branch.
    private static func rewriteSafariSettings(
        _ document: inout JSONValue,
        _ changes: inout [ManifestChange]
    ) {
        let settings = document["browser_specific_settings"]?.objectValue ?? []
        let existing = settings.first { $0.0 == "safari" }?.1
        let safari = existing?.objectValue ?? []

        if safari.first(where: { $0.0 == "strict_min_version" })?.1.stringValue
            == minimumSafariVersion {
            return
        }

        let updated = setting(safari, "strict_min_version", .string(minimumSafariVersion))
        document = replacing(
            document,
            "browser_specific_settings",
            with: .object(setting(settings, "safari", .object(updated)))
        )
        changes.append(ManifestChange(
            id: TransformID("manifest.safari-settings"),
            field: "browser_specific_settings.safari.strict_min_version",
            before: existing?.serialized(),
            after: JSONValue.object(updated).serialized()
        ))
    }

    // MARK: - content security policy

    /// MV3 is `{extension_pages, sandbox}`, MV2 is one string. A policy in the
    /// wrong shape is not read at all, which silently removes the restriction
    /// rather than reporting it.
    private static func rewriteContentSecurityPolicy(
        _ document: inout JSONValue,
        _ changes: inout [ManifestChange],
        _ issues: inout [Issue],
        isMV3: Bool
    ) {
        guard let policy = document["content_security_policy"] else { return }

        if isMV3 {
            guard let string = policy.stringValue else { return }
            let wrapped = JSONValue.object([("extension_pages", .string(string))])
            document = replacing(document, "content_security_policy", with: wrapped)
            changes.append(ManifestChange(
                id: TransformID("mv3.content-security-policy"),
                field: "content_security_policy",
                before: JSONValue.string(string).serialized(),
                after: wrapped.serialized()
            ))
            return
        }

        guard policy.objectValue != nil else { return }
        guard let pages = policy["extension_pages"]?.stringValue else {
            issues.append(Issue(
                severity: .warning,
                category: "manifest",
                message: "content_security_policy is an MV3 object with no extension_pages; "
                    + "Safari reads one string under MV2, so the object was left as it is",
                file: Manifest.fileName
            ))
            return
        }

        document = replacing(document, "content_security_policy", with: .string(pages))
        changes.append(ManifestChange(
            id: TransformID("mv2.content-security-policy"),
            field: "content_security_policy",
            before: policy.serialized(),
            after: JSONValue.string(pages).serialized()
        ))
        if policy["sandbox"] != nil {
            issues.append(Issue(
                severity: .warning,
                category: "manifest",
                message: "the sandbox content security policy was dropped: MV2 carries one policy string",
                file: Manifest.fileName
            ))
        }
    }

    // MARK: - web accessible resources

    /// MV2 is `string[]`, MV3 is `[{resources, matches | extension_ids}]`. An
    /// entry with no scope cannot be written in the MV3 shape at all, and the
    /// only scope that keeps the files reachable is every site — which widens
    /// what a page can load, so it is reported.
    private static func rewriteWebAccessibleResources(
        _ document: inout JSONValue,
        _ changes: inout [ManifestChange],
        _ issues: inout [Issue],
        isMV3: Bool
    ) {
        guard let value = document["web_accessible_resources"] else { return }

        if isMV3 {
            rewriteWebAccessibleResourcesForMV3(value, &document, &changes, &issues)
        } else {
            rewriteWebAccessibleResourcesForMV2(value, &document, &changes, &issues)
        }
    }

    private static func rewriteWebAccessibleResourcesForMV3(
        _ value: JSONValue,
        _ document: inout JSONValue,
        _ changes: inout [ManifestChange],
        _ issues: inout [Issue]
    ) {
        var rewritten: [JSONValue] = []
        var flattened = 0
        var unscoped = 0

        if let single = value.stringValue {
            rewritten.append(scoped(resources: [single]))
            flattened += 1
        } else {
            for item in value.arrayValue ?? [] {
                if let single = item.stringValue {
                    rewritten.append(scoped(resources: [single]))
                    flattened += 1
                    continue
                }
                guard item.objectValue != nil else { continue }

                var resources = item["resources"]?.stringArray ?? []
                if let single = item["resources"]?.stringValue, resources.isEmpty {
                    resources = [single]
                }
                var fields: [(String, JSONValue)] = [
                    ("resources", .array(resources.map { .string($0) }))
                ]
                let scope = ["matches", "extension_ids", "use_dynamic_url"]
                    .filter { item[$0] != nil }
                if scope.isEmpty {
                    fields.append(("matches", .array([.string("<all_urls>")])))
                    unscoped += 1
                } else {
                    for key in scope { fields.append((key, item[key]!)) }
                }
                rewritten.append(.object(fields))
            }
        }

        guard flattened > 0 || unscoped > 0 else { return }

        let updated = JSONValue.array(rewritten)
        document = replacing(document, "web_accessible_resources", with: updated)
        changes.append(ManifestChange(
            id: TransformID("mv3.web-accessible-resources"),
            field: "web_accessible_resources",
            before: value.serialized(),
            after: updated.serialized()
        ))
        issues.append(Issue(
            severity: .warning,
            category: "manifest",
            message: unscoped > 0
                ? "\(count(unscoped, "web_accessible_resources entry", "entries")) had no scope: "
                    + "`matches` was set to <all_urls>, so any site can load those files"
                : "web_accessible_resources used the MV2 string form: MV3 needs a "
                    + "{resources, matches} entry, so `matches` was set to <all_urls>",
            file: Manifest.fileName
        ))
    }

    private static func rewriteWebAccessibleResourcesForMV2(
        _ value: JSONValue,
        _ document: inout JSONValue,
        _ changes: inout [ManifestChange],
        _ issues: inout [Issue]
    ) {
        guard let entries = value.arrayValue else { return }

        var flattened: [JSONValue] = []
        var converted = false
        for item in entries {
            if let single = item.stringValue {
                flattened.append(.string(single))
                continue
            }
            guard item.objectValue != nil else { continue }
            var resources = item["resources"]?.stringArray ?? []
            if let single = item["resources"]?.stringValue, resources.isEmpty {
                resources = [single]
            }
            flattened += resources.map { .string($0) }
            converted = true
        }
        guard converted else { return }

        let updated = JSONValue.array(flattened)
        document = replacing(document, "web_accessible_resources", with: updated)
        changes.append(ManifestChange(
            id: TransformID("mv2.web-accessible-resources"),
            field: "web_accessible_resources",
            before: value.serialized(),
            after: updated.serialized()
        ))
        issues.append(Issue(
            severity: .warning,
            category: "manifest",
            message: "web_accessible_resources used the MV3 object form: MV2 lists file "
                + "patterns only, so each entry's `matches` scope was dropped",
            file: Manifest.fileName
        ))
    }

    private static func scoped(resources: [String]) -> JSONValue {
        .object([
            ("resources", .array(resources.map { .string($0) })),
            ("matches", .array([.string("<all_urls>")])),
        ])
    }

    // MARK: - Object editing

    /// Replaces a key in place, appends it when it is new, and removes it when
    /// `value` is nil. Position is preserved so two runs of the same conversion
    /// produce the same bytes.
    private static func replacing(
        _ document: JSONValue,
        _ key: String,
        with value: JSONValue?
    ) -> JSONValue {
        var fields = document.objectValue ?? []
        if let index = fields.firstIndex(where: { $0.0 == key }) {
            if let value {
                fields[index].1 = value
            } else {
                fields.remove(at: index)
            }
        } else if let value {
            fields.append((key, value))
        }
        return .object(fields)
    }

    private static func setting(
        _ fields: [(String, JSONValue)],
        _ key: String,
        _ value: JSONValue
    ) -> [(String, JSONValue)] {
        var fields = fields
        if let index = fields.firstIndex(where: { $0.0 == key }) {
            fields[index].1 = value
        } else {
            fields.append((key, value))
        }
        return fields
    }

    /// `1 entry`, `2 entries`. A message a person reads should not read as a
    /// template.
    static func count(_ value: Int, _ singular: String, _ plural: String) -> String {
        "\(value) " + (value == 1 ? singular : plural)
    }
}
