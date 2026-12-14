import Foundation

/// Every file the manifest points at.
///
/// This is the list the later stages must not lose: a file the manifest names but
/// the staging step drops becomes a 404 inside Safari, and the extension fails at
/// runtime with no error anywhere. The old engine's `collectReferencedPaths` is
/// the reference for which fields count.
public enum ReferencedPaths {
    /// All manifest-declared paths: required fields plus `web_accessible_resources`.
    public static func collect(from manifest: Manifest) -> [String] {
        var paths = Set(collectRequired(from: manifest))
        paths.formUnion(collectWebAccessible(from: manifest))
        return paths.sorted()
    }

    /// Every declared path EXCEPT `web_accessible_resources`.
    ///
    /// The emit gate blocks on this list: a required file (service worker, content
    /// script, icon, popup, …) missing from the package is a broken build even when
    /// the same path is also listed as web-accessible — a store manifest can name
    /// the same file in both, and only the required side may fail the conversion.
    public static func collectRequired(from manifest: Manifest) -> [String] {
        let document = manifest.document
        var paths = Set<String>()

        func add(_ value: JSONValue?) {
            guard let path = value?.stringValue else { return }
            add(path)
        }

        func add(_ path: String) {
            if let normalised = normalise(path) { paths.insert(normalised) }
        }

        for script in document["content_scripts"]?.arrayValue ?? [] {
            for path in script["js"]?.arrayValue ?? [] { add(path) }
            for path in script["css"]?.arrayValue ?? [] { add(path) }
        }

        let background = document["background"]
        for path in background?["scripts"]?.arrayValue ?? [] { add(path) }
        add(background?["service_worker"])
        add(background?["page"])

        for key in ["action", "browser_action", "page_action"] {
            let action = document[key]
            add(action?["default_popup"])
            let icon = action?["default_icon"]
            if let single = icon?.stringValue {
                add(single)
            } else {
                for (_, value) in icon?.objectValue ?? [] { add(value) }
            }
        }

        for (_, value) in document["icons"]?.objectValue ?? [] { add(value) }

        add(document["options_page"])
        add(document["options_ui"]?["page"])
        add(document["devtools_page"])

        for (_, value) in document["chrome_url_overrides"]?.objectValue ?? [] { add(value) }
        for path in document["sandbox"]?["pages"]?.arrayValue ?? [] { add(path) }
        for rule in document["declarative_net_request"]?["rule_resources"]?.arrayValue ?? [] {
            add(rule["path"])
        }

        // The runtime shim opens this page, so a miss here makes `open()` 404.
        add(document["side_panel"]?["default_path"])
        add(document["sidebar_action"]?["default_panel"])
        add(document["storage"]?["managed_schema"])

        return paths.sorted()
    }

    /// The `web_accessible_resources` paths alone.
    ///
    /// Chrome ships manifests whose WAR entries name files the package does not
    /// contain — the runtime just 404s them — so callers that enforce existence
    /// must treat these as report-only, never blocking. MV2 is `string[]`, MV3 is
    /// `[{resources: string[]}]`, and a hand-edited manifest sometimes has a bare
    /// string.
    public static func collectWebAccessible(from manifest: Manifest) -> [String] {
        let document = manifest.document
        var paths = Set<String>()

        func add(_ path: String) {
            if let normalised = normalise(path) { paths.insert(normalised) }
        }

        let webAccessible = document["web_accessible_resources"]
        if let single = webAccessible?.stringValue {
            add(single)
        }
        for entry in webAccessible?.arrayValue ?? [] {
            if let single = entry.stringValue {
                add(single)
            } else {
                for path in entry["resources"]?.arrayValue ?? [] {
                    if let string = path.stringValue { add(string) }
                }
            }
        }

        return paths.sorted()
    }

    /// The one definition of a valid manifest path: the emit gate subtracts one
    /// set from the other, and the icon lookup reads the same field with it, so
    /// all three must spell every path identically. Drops `#fragment` and
    /// `?query` (the concrete file on disk is what matters, not a phantom name
    /// like `devpanel.html#popup`), `./`, leading `/`, and backslashes.
    ///
    /// Collapses `..` lexically and answers `nil` for a path that climbs past the
    /// root: that names a file outside the extension, which no stage may read.
    /// `js/../js/a.js` still resolves to `js/a.js`.
    public static func normalise(_ path: String) -> String? {
        guard !path.isEmpty, !path.contains("*") else { return nil }
        let filePart = path.split(whereSeparator: { $0 == "#" || $0 == "?" }).first.map(String.init) ?? ""
        guard !filePart.isEmpty else { return nil }
        var normalised = filePart
        while normalised.hasPrefix("./") { normalised.removeFirst(2) }
        while normalised.hasPrefix("/") { normalised.removeFirst() }
        normalised = normalised.replacingOccurrences(of: "\\", with: "/")

        var segments: [Substring] = []
        for segment in normalised.split(separator: "/") {
            if segment == "." { continue }
            if segment == ".." {
                guard !segments.isEmpty else { return nil }
                segments.removeLast()
                continue
            }
            segments.append(segment)
        }
        guard !segments.isEmpty else { return nil }
        return segments.joined(separator: "/")
    }
}
