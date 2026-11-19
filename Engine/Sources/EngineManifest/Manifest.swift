import Foundation

public enum ManifestVersion: Int, Sendable {
    case mv2 = 2
    case mv3 = 3
}

public enum ManifestError: Error, Equatable {
    case notAnObject
    case unsupportedVersion(Int?)
    case missingField(String)
    case wrongType(field: String, expected: String)
}

public struct ContentScript: Sendable {
    public let matches: [String]
    public let js: [String]
    public let css: [String]
    public let runAt: String?
    public let allFrames: Bool?
    /// MV3 `world`: `"ISOLATED"` (the default when absent) or `"MAIN"`. The
    /// lexical-declaration quirk only applies to isolated-world scripts, because
    /// only those share one global across the group and get re-evaluated into it.
    public let world: String?

    /// True when this entry runs in the isolated world. Absent means isolated:
    /// that is Chrome's default, and treating absent as MAIN would skip the fix
    /// on every MV2 extension.
    public var isIsolatedWorld: Bool {
        (world ?? "ISOLATED").uppercased() != "MAIN"
    }
}

public struct Background: Sendable {
    public let scripts: [String]
    public let serviceWorker: String?
    public let page: String?
    public let persistent: Bool?
    public let type: String?
}

public struct Action: Sendable {
    public let defaultPopup: String?
    public let defaultIcon: [String: String]
    public let defaultTitle: String?
}

/// A parsed `manifest.json`.
///
/// The typed fields are what the later stages read; `document` is the whole tree,
/// kept so a rewrite can put back every field this struct does not model. Losing
/// an unknown field on write is how a converter silently breaks an extension.
public struct Manifest: Sendable {
    public let version: ManifestVersion
    public let name: String
    public let versionString: String
    public let defaultLocale: String?
    public let description: String?
    /// Permissions that are not host patterns.
    public let permissions: [String]
    public let optionalPermissions: [String]
    /// Host patterns, from `host_permissions` (MV3) or lifted out of
    /// `permissions` (MV2). One list, because every later stage asks the same
    /// question: which sites may this extension touch.
    public let hostPermissions: [String]
    public let optionalHostPermissions: [String]
    public let contentScripts: [ContentScript]
    public let background: Background?
    public let action: Action?
    public let icons: [String: String]
    public let webAccessibleResources: [String]
    public let document: JSONValue

    public static func parse(_ document: JSONValue) throws -> Manifest {
        guard case .object = document else { throw ManifestError.notAnObject }

        let rawVersion = document["manifest_version"]?.intValue
        guard let rawVersion, let version = ManifestVersion(rawValue: rawVersion) else {
            throw ManifestError.unsupportedVersion(rawVersion)
        }

        let name = try requiredString(document, "name")
        let versionString = try requiredString(document, "version")

        // MV2 puts host patterns in `permissions`; MV3 has a separate list. Split
        // them once here so no later stage has to know which version it is.
        let declaredPermissions = document["permissions"]?.stringArray ?? []
        let declaredHosts = document["host_permissions"]?.stringArray ?? []
        let permissions = declaredPermissions.filter { !Manifest.isHostPattern($0) }
        let hostsFromPermissions = declaredPermissions.filter(Manifest.isHostPattern)

        let optionalPermissions = document["optional_permissions"]?.stringArray ?? []
        let optionalHosts = document["optional_host_permissions"]?.stringArray ?? []

        return Manifest(
            version: version,
            name: name,
            versionString: versionString,
            defaultLocale: document["default_locale"]?.stringValue,
            description: document["description"]?.stringValue,
            permissions: permissions,
            optionalPermissions: optionalPermissions.filter { !Manifest.isHostPattern($0) },
            hostPermissions: declaredHosts + hostsFromPermissions,
            optionalHostPermissions: optionalHosts + optionalPermissions.filter(Manifest.isHostPattern),
            contentScripts: (document["content_scripts"]?.arrayValue ?? []).map(Manifest.contentScript),
            background: Manifest.background(document["background"]),
            action: Manifest.action(document),
            icons: document["icons"]?.stringMap ?? [:],
            webAccessibleResources: Manifest.webAccessibleResources(document["web_accessible_resources"]),
            document: document
        )
    }

    /// A host pattern is a match pattern, not a permission name. `<all_urls>` and
    /// anything with a scheme separator are the two shapes Chrome accepts.
    static func isHostPattern(_ value: String) -> Bool {
        value == "<all_urls>" || value.contains("://")
    }

    private static func requiredString(_ document: JSONValue, _ field: String) throws -> String {
        guard let value = document[field] else { throw ManifestError.missingField(field) }
        guard let string = value.stringValue else {
            throw ManifestError.wrongType(field: field, expected: "string")
        }
        return string
    }

    private static func contentScript(_ value: JSONValue) -> ContentScript {
        ContentScript(
            matches: value["matches"]?.stringArray ?? [],
            js: value["js"]?.stringArray ?? [],
            css: value["css"]?.stringArray ?? [],
            runAt: value["run_at"]?.stringValue,
            allFrames: value["all_frames"]?.boolValue,
            world: value["world"]?.stringValue
        )
    }

    private static func background(_ value: JSONValue?) -> Background? {
        guard let value, value.objectValue != nil else { return nil }
        return Background(
            scripts: value["scripts"]?.stringArray ?? [],
            serviceWorker: value["service_worker"]?.stringValue,
            page: value["page"]?.stringValue,
            persistent: value["persistent"]?.boolValue,
            type: value["type"]?.stringValue
        )
    }

    /// MV3 renamed `browser_action`/`page_action` to `action`. Read whichever is
    /// present so the model has one field regardless of version.
    private static func action(_ document: JSONValue) -> Action? {
        let candidate = document["action"] ?? document["browser_action"] ?? document["page_action"]
        guard let candidate, candidate.objectValue != nil else { return nil }
        return Action(
            defaultPopup: candidate["default_popup"]?.stringValue,
            defaultIcon: candidate["default_icon"]?.stringMap ?? [:],
            defaultTitle: candidate["default_title"]?.stringValue
        )
    }

    /// MV2 is `string[]`, MV3 is `[{resources: string[]}]`, and a hand-edited
    /// manifest sometimes has a bare string. All three flatten to one list.
    private static func webAccessibleResources(_ value: JSONValue?) -> [String] {
        guard let value else { return [] }
        if let single = value.stringValue { return [single] }
        var out: [String] = []
        for entry in value.arrayValue ?? [] {
            if let single = entry.stringValue {
                out.append(single)
            } else {
                out += entry["resources"]?.stringArray ?? []
            }
        }
        return out
    }
}
