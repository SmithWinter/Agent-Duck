import XCTest
@testable import EngineManifest

final class ManifestTests: XCTestCase {
    private var scratch: URL!

    override func setUpWithError() throws {
        scratch = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("vibeduck-manifest-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: scratch)
    }

    private func write(_ text: String, to relativePath: String) throws {
        let url = scratch.appendingPathComponent(relativePath)
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try text.write(to: url, atomically: true, encoding: .utf8)
    }

    // MARK: - JSONC

    /// Chrome accepts comments and trailing commas in `manifest.json`.
    /// `JSONSerialization` accepts neither, so the stripper is load-bearing.
    func testJSONCAcceptsCommentsAndTrailingCommas() throws {
        let text = """
        {
          // the version Chrome reads
          "manifest_version": 3,
          "name": "Demo", /* inline */
          "version": "1.0",
          "permissions": ["tabs",],
        }
        """
        let document = try JSONC.parse(text)
        XCTAssertEqual(document["manifest_version"]?.intValue, 3)
        XCTAssertEqual(document["name"]?.stringValue, "Demo")
        XCTAssertEqual(document["permissions"]?.stringArray, ["tabs"])
    }

    /// A `//` inside a string is not a comment, and a `,` inside a string is not
    /// a trailing comma. A regex-based stripper gets both wrong.
    func testJSONCLeavesStringContentsAlone() throws {
        let text = #"{"url": "https://example.com/a,b", "note": "a // b"}"#
        let document = try JSONC.parse(text)
        XCTAssertEqual(document["url"]?.stringValue, "https://example.com/a,b")
        XCTAssertEqual(document["note"]?.stringValue, "a // b")
    }

    /// A BOM is common in manifests edited on Windows and Chrome tolerates it.
    func testJSONCAcceptsABOM() throws {
        let document = try JSONC.parse("\u{FEFF}{\"a\":1}")
        XCTAssertEqual(document["a"]?.intValue, 1)
    }

    func testJSONCRejectsGarbage() {
        XCTAssertThrowsError(try JSONC.parse("{not json"))
    }

    // MARK: - Manifest

    func testParsesMV3() throws {
        let document = try JSONC.parse("""
        {
          "manifest_version": 3,
          "name": "Demo",
          "version": "1.2.3",
          "description": "a demo",
          "permissions": ["tabs", "storage"],
          "host_permissions": ["https://example.com/*"],
          "background": {"service_worker": "bg.js"},
          "action": {"default_popup": "popup.html", "default_icon": {"16": "i16.png"}},
          "icons": {"128": "i128.png"},
          "content_scripts": [{"matches": ["https://*/*"], "js": ["cs.js"], "run_at": "document_idle"}],
          "web_accessible_resources": [{"resources": ["img/*.png"], "matches": ["<all_urls>"]}]
        }
        """)
        let manifest = try Manifest.parse(document)

        XCTAssertEqual(manifest.version, .mv3)
        XCTAssertEqual(manifest.name, "Demo")
        XCTAssertEqual(manifest.versionString, "1.2.3")
        XCTAssertEqual(manifest.permissions, ["tabs", "storage"])
        XCTAssertEqual(manifest.hostPermissions, ["https://example.com/*"])
        XCTAssertEqual(manifest.background?.serviceWorker, "bg.js")
        XCTAssertEqual(manifest.action?.defaultPopup, "popup.html")
        XCTAssertEqual(manifest.action?.defaultIcon, ["16": "i16.png"])
        XCTAssertEqual(manifest.icons, ["128": "i128.png"])
        XCTAssertEqual(manifest.contentScripts.first?.js, ["cs.js"])
        XCTAssertEqual(manifest.contentScripts.first?.runAt, "document_idle")
        XCTAssertEqual(manifest.webAccessibleResources, ["img/*.png"])
    }

    /// MV2 puts host patterns inside `permissions`. Splitting them once here is
    /// what lets every later stage ask one question instead of two.
    func testMV2HostPatternsAreLiftedOutOfPermissions() throws {
        let document = try JSONC.parse("""
        {
          "manifest_version": 2,
          "name": "Old",
          "version": "0.1",
          "permissions": ["tabs", "https://example.com/*", "<all_urls>"],
          "browser_action": {"default_popup": "popup.html"},
          "background": {"scripts": ["bg.js"], "persistent": false}
        }
        """)
        let manifest = try Manifest.parse(document)

        XCTAssertEqual(manifest.version, .mv2)
        XCTAssertEqual(manifest.permissions, ["tabs"])
        XCTAssertEqual(manifest.hostPermissions, ["https://example.com/*", "<all_urls>"])
        XCTAssertEqual(manifest.action?.defaultPopup, "popup.html")
        XCTAssertEqual(manifest.background?.scripts, ["bg.js"])
        XCTAssertEqual(manifest.background?.persistent, false)
    }

    func testMissingNameIsRejected() {
        let document = try! JSONC.parse(#"{"manifest_version": 3, "version": "1.0"}"#)
        XCTAssertThrowsError(try Manifest.parse(document)) { error in
            XCTAssertEqual(error as? ManifestError, .missingField("name"))
        }
    }

    func testManifestVersionOneIsRejected() {
        let document = try! JSONC.parse(#"{"manifest_version": 1, "name": "x", "version": "1"}"#)
        XCTAssertThrowsError(try Manifest.parse(document)) { error in
            XCTAssertEqual(error as? ManifestError, .unsupportedVersion(1))
        }
    }

    /// The whole tree is kept so a rewrite can put back every field the typed
    /// model does not know about. Dropping one is how a converter silently
    /// breaks an extension.
    func testUnknownFieldsSurviveInTheDocument() throws {
        let document = try JSONC.parse("""
        {"manifest_version": 3, "name": "x", "version": "1",
         "some_future_field": {"nested": [1, 2, 3]}}
        """)
        let manifest = try Manifest.parse(document)
        XCTAssertEqual(manifest.document["some_future_field"]?["nested"]?.arrayValue?.count, 3)
    }

    // MARK: - Loading

    func testMissingManifestNamesWhatIsThere() throws {
        try write("hello", to: "readme.txt")
        XCTAssertThrowsError(try Manifest.load(from: scratch)) { error in
            guard case ManifestLoadError.missing(_, let entries) = error else {
                return XCTFail("expected missing, got \(error)")
            }
            XCTAssertEqual(entries, ["readme.txt"])
        }
    }

    func testBrokenJSONIsReportedAsInvalidJSON() throws {
        try write("{not json", to: "manifest.json")
        XCTAssertThrowsError(try Manifest.load(from: scratch)) { error in
            guard case ManifestLoadError.invalidJSON = error else {
                return XCTFail("expected invalidJSON, got \(error)")
            }
        }
    }

    func testLoadsFromDisk() throws {
        try write(#"{"manifest_version": 3, "name": "Demo", "version": "1.0"}"#, to: "manifest.json")
        let manifest = try Manifest.load(from: scratch)
        XCTAssertEqual(manifest.name, "Demo")
    }

    /// A user who zips a folder gets `manifest.json` one level down. Reporting
    /// "not a browser extension" for a good extension is a bad answer.
    func testResolveRootDescendsIntoASingleDirectory() throws {
        try write(#"{"manifest_version": 3, "name": "Demo", "version": "1.0"}"#, to: "ext/manifest.json")
        let resolved = Manifest.resolveRoot(scratch)
        XCTAssertEqual(resolved.lastPathComponent, "ext")
        XCTAssertEqual(try Manifest.load(from: resolved).name, "Demo")
    }

    /// With more than one candidate there is nothing to guess from, so the root
    /// stays put and the error message lists what was found.
    func testResolveRootDoesNotGuessBetweenSeveralDirectories() throws {
        try write(#"{"manifest_version": 3, "name": "A", "version": "1"}"#, to: "a/manifest.json")
        try write(#"{"manifest_version": 3, "name": "B", "version": "1"}"#, to: "b/manifest.json")
        XCTAssertEqual(Manifest.resolveRoot(scratch), scratch)
    }

    func testResolveRootKeepsARootManifest() throws {
        try write(#"{"manifest_version": 3, "name": "Demo", "version": "1.0"}"#, to: "manifest.json")
        XCTAssertEqual(Manifest.resolveRoot(scratch), scratch)
    }

    // MARK: - i18n

    func testResolvesMessageFromDefaultLocale() throws {
        try write(#"{"extName": {"message": "Demo Duck"}}"#, to: "_locales/en/messages.json")
        let resolved = I18n.resolve("__MSG_extName__", root: scratch, defaultLocale: "en")
        XCTAssertEqual(resolved, "Demo Duck")
    }

    /// Message names are case-insensitive, matching Chrome.
    func testMessageLookupIsCaseInsensitive() throws {
        try write(#"{"extName": {"message": "Demo"}}"#, to: "_locales/en/messages.json")
        XCTAssertEqual(I18n.resolve("__MSG_EXTNAME__", root: scratch, defaultLocale: "en"), "Demo")
    }

    /// Chrome substitutes manifest placeholders only from the default locale. A
    /// key present in `en` but missing from `de` renders as a literal token, and
    /// the strict lookup is what catches that.
    func testStrictLookupIgnoresOtherLocales() throws {
        try write(#"{"extName": {"message": "Demo"}}"#, to: "_locales/en/messages.json")
        try write(#"{"other": {"message": "x"}}"#, to: "_locales/de/messages.json")

        XCTAssertEqual(I18n.resolve("__MSG_extName__", root: scratch, defaultLocale: "de"), "Demo")
        XCTAssertNil(I18n.resolveStrict("__MSG_extName__", root: scratch, defaultLocale: "de"))
        XCTAssertEqual(I18n.resolveStrict("__MSG_extName__", root: scratch, defaultLocale: "en"), "Demo")
    }

    func testNonReferenceIsReturnedUnchanged() {
        XCTAssertEqual(I18n.resolve("Plain Name", root: scratch, defaultLocale: nil), "Plain Name")
        XCTAssertNil(I18n.referenceKey("Plain Name"))
    }

    // MARK: - Referenced paths

    /// Every field the old engine's `collectReferencedPaths` covers. A miss here
    /// drops a file the manifest names, and Safari 404s at runtime.
    func testCollectsEveryReferencedField() throws {
        let document = try JSONC.parse("""
        {
          "manifest_version": 3, "name": "x", "version": "1",
          "content_scripts": [{"js": ["cs.js"], "css": ["cs.css"]}],
          "background": {"service_worker": "bg.js"},
          "action": {"default_popup": "popup.html", "default_icon": {"16": "a16.png"}},
          "icons": {"128": "i128.png"},
          "options_page": "options.html",
          "options_ui": {"page": "opt2.html"},
          "devtools_page": "devtools.html",
          "chrome_url_overrides": {"newtab": "newtab.html"},
          "sandbox": {"pages": ["sandbox.html"]},
          "declarative_net_request": {"rule_resources": [{"path": "rules.json"}]},
          "side_panel": {"default_path": "side.html"},
          "storage": {"managed_schema": "schema.json"},
          "web_accessible_resources": [{"resources": ["wa.js"]}]
        }
        """)
        let manifest = try Manifest.parse(document)
        let paths = ReferencedPaths.collect(from: manifest)

        for expected in [
            "cs.js", "cs.css", "bg.js", "popup.html", "a16.png", "i128.png",
            "options.html", "opt2.html", "devtools.html", "newtab.html",
            "sandbox.html", "rules.json", "side.html", "schema.json", "wa.js",
        ] {
            XCTAssertTrue(paths.contains(expected), "missing \(expected) in \(paths)")
        }
    }

    /// A `#fragment` is not part of the file name on disk, and a wildcard is not
    /// a file at all.
    func testStripsFragmentsAndSkipsWildcards() throws {
        let document = try JSONC.parse("""
        {"manifest_version": 3, "name": "x", "version": "1",
         "action": {"default_popup": "devpanel.html#popup"},
         "web_accessible_resources": ["img/*.png", "./local.js"]}
        """)
        let manifest = try Manifest.parse(document)
        let paths = ReferencedPaths.collect(from: manifest)

        XCTAssertTrue(paths.contains("devpanel.html"))
        XCTAssertTrue(paths.contains("local.js"))
        XCTAssertFalse(paths.contains { $0.contains("*") })
        XCTAssertFalse(paths.contains { $0.contains("#") })
    }

    /// `..` climbs, and a manifest that climbs past the root is naming a file
    /// outside the extension. Nothing stages such a file, so nothing may resolve
    /// it either: the path is not collected, and it does not resolve at all.
    func testAPathThatClimbsOutOfTheExtensionIsNotAPath() throws {
        let document = try JSONC.parse("""
        {"manifest_version": 3, "name": "x", "version": "1",
         "icons": {"128": "../ngoai.png", "16": "icons/../icons/16.png"},
         "content_scripts": [{"js": ["../outside.js"]}]}
        """)
        let manifest = try Manifest.parse(document)
        let paths = ReferencedPaths.collect(from: manifest)

        XCTAssertEqual(paths, ["icons/16.png"])
        XCTAssertNil(ReferencedPaths.normalise("../ngoai.png"))
        XCTAssertNil(ReferencedPaths.normalise("a/../../b.png"))
        XCTAssertEqual(ReferencedPaths.normalise("icons/../icons/16.png"), "icons/16.png")
    }
}
