@testable import EngineCore
import XCTest

/// End-to-end: a real archive goes in, rewritten files come out.
///
/// The unit tests above prove each transform in isolation. This one proves the
/// pipeline actually writes what the runner returned, and that the seven
/// transforms compose on one extension without stepping on each other.
final class PipelineTransformTests: XCTestCase {
    private func writeTemporary(_ bytes: [UInt8], as name: String) throws -> String {
        let directory = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("vibeduck-pipeline-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent(name)
        try Data(bytes).write(to: url)
        return url.path
    }

    func testPipelineRewritesEveryQuirkInARealExtension() throws {
        var builder = ZipBuilder()
        builder.add(
            "manifest.json",
            """
            {"manifest_version":3,"name":"Demo","version":"1.0",
             "background":{"service_worker":"bg.js"},
             "content_scripts":[{"matches":["<all_urls>"],"js":["content.js"]}]}
            """
        )
        builder.add(
            "bg.js",
            """
            const u = manifest.browser_specific_settings.gecko.update_url;
            const o = `chrome-extension://${chrome.runtime.id}`;
            const p = chrome.runtime.connectNative("host");
            """
        )
        builder.add("content.js", "const a = 1;\nlet b = 2;\n")
        builder.add(
            "popup.js",
            """
            const f = location.ancestorOrigins[0].includes("x");
            const w = chrome.scripting.ExecutionWorld.ISOLATED;
            const m = new RegExp(chrome.runtime.id + "/popup.html");
            const s = ["chrome-extension:"];
            """
        )
        builder.add(
            "content.css",
            "a{background:url(chrome-extension://__MSG_@@extension_id__/f.woff)}"
        )

        let archive = try writeTemporary(builder.build(), as: "demo.zip")
        let workspace = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("vibeduck-workspace-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: workspace, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: workspace) }

        var lines: [String] = []
        let emitter = Emitter(version: 1) { lines.append($0) }
        // The full pipeline runs to `result` now; the toolchain is scripted so no
        // real `xcodebuild` is spawned. Everything before `emit` has already
        // happened by then, including the writes and the staged tree.
        let toolchain = ScriptedToolchain()
        try Pipeline(
            emitter: emitter,
            workspace: workspace,
            launcher: toolchain.launcher,
            // These tests read the transformed tree; the route that produces the
            // `.app` from it is pinned in `HostTemplateTests`.
            packaging: PackagingOptions(packaging: .xcode)
        ).run(input: archive)

        let root = workspace.appendingPathComponent("extension")
        func read(_ path: String) throws -> String {
            try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
        }

        let background = try read("bg.js")
        XCTAssertTrue(
            background.contains("browser_specific_settings.gecko?.update_url"),
            background
        )
        XCTAssertTrue(
            background.contains(#"new URL(chrome.runtime.getURL("/")).origin"#),
            background
        )
        XCTAssertTrue(background.contains("__vibeduckConnectNative"), background)

        // Only the two top-level declarations; the ones inside a function and a
        // `for` header are untouched.
        XCTAssertEqual(try read("content.js"), "var a = 1;\nvar b = 2;\n")

        let popup = try read("popup.js")
        XCTAssertTrue(
            popup.contains(#"(location.ancestorOrigins[0] || "").includes("x")"#),
            popup
        )
        XCTAssertTrue(popup.contains(#""ISOLATED""#), popup)
        XCTAssertTrue(popup.contains(#"new RegExp("/popup.html")"#), popup)
        XCTAssertTrue(popup.contains(#"["safari-web-extension:"]"#), popup)

        let css = try read("content.css")
        XCTAssertTrue(css.contains("safari-web-extension://__MSG_@@extension_id__"), css)

        // Every rewrite is on the wire. Nine events across seven transforms:
        // `runtime-id-origin` fires on two files and `chrome-scheme-literal` on
        // two, because a transform is reported per file it changed. The manifest
        // rewrite is reported the same way but is not a script transform, so it is
        // counted on its own below.
        let transformLines = lines.filter {
            $0.contains(#""type":"transform""#) && !$0.contains(#""file":"manifest.json""#)
        }
        XCTAssertEqual(transformLines.count, 9, lines.joined(separator: "\n"))
        let ids = Set(
            transformLines.compactMap { line in
                line.range(of: #""id":"[^"]+""#, options: .regularExpression).map {
                    String(line[$0])
                }
            }
        )
        XCTAssertEqual(ids.count, 7, ids.joined(separator: "\n"))
        XCTAssertFalse(lines.contains { $0.contains(#""status":"failed""#) })

        // And the manifest this extension needs for Safari was rewritten in the
        // same run: the MV3 service worker became a background page.
        XCTAssertTrue(
            lines.contains {
                $0.contains(#""file":"manifest.json""#) && $0.contains(#""id":"mv3.service-worker""#)
            },
            lines.joined(separator: "\n")
        )
    }

    /// A file the manifest never names is still a candidate: the old engine
    /// walked every script, and a bundle can load a file the manifest does not
    /// mention.
    func testUnreferencedScriptsAreStillRewritten() throws {
        var builder = ZipBuilder()
        builder.add("manifest.json", #"{"manifest_version":3,"name":"Demo","version":"1.0"}"#)
        builder.add("vendor/late.js", "const w = chrome.scripting.ExecutionWorld.MAIN;\n")

        let archive = try writeTemporary(builder.build(), as: "demo.zip")
        let workspace = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("vibeduck-workspace-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: workspace, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: workspace) }

        let emitter = Emitter(version: 1) { _ in }
        try Pipeline(
            emitter: emitter,
            workspace: workspace,
            launcher: ScriptedToolchain().launcher,
            packaging: PackagingOptions(packaging: .xcode)
        ).run(input: archive)

        let rewritten = try String(
            contentsOf: workspace
                .appendingPathComponent("extension")
                .appendingPathComponent("vendor/late.js"),
            encoding: .utf8
        )
        XCTAssertEqual(rewritten, #"const w = "MAIN";"# + "\n")
    }
}
