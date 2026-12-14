@testable import EngineCore
import EngineQuirks
import XCTest

/// Every transform, against a positive fixture and a negative one.
///
/// `docs/specs/transform-contract.md` §4: the negative fixture is the more
/// important of the two. A transform is correct only when it also refuses to
/// touch the file it must not touch — the same idiom inside a string, a template
/// or a comment.
final class TransformTests: XCTestCase {
    private let runner = TransformRunner()

    private func facts(
        contentScripts: [String] = [],
        background: [String] = []
    ) -> ManifestFacts {
        ManifestFacts(
            contentScripts: contentScripts.map {
                ManifestFacts.ContentScriptEntry(path: $0, world: "ISOLATED", matches: ["<all_urls>"])
            },
            backgroundPaths: background
        )
    }

    /// Runs one transform through the real runner, so every assertion below is
    /// also an assertion that the output parses and that a second pass is a
    /// no-op.
    @discardableResult
    private func apply(
        _ transform: some Transform,
        _ source: String,
        path: String = "a.js",
        language: ScriptLanguage = .javascript,
        facts: ManifestFacts = ManifestFacts()
    ) throws -> String {
        let input = TransformInput(
            path: path,
            bytes: Array(source.utf8),
            language: language,
            facts: facts
        )
        let output = try runner.run(transform, on: input)
        return String(decoding: output.bytes, as: UTF8.self)
    }

    // MARK: - §5.1 runtime.id origin

    func testRuntimeIdOriginTemplateBecomesGetURLOrigin() throws {
        let source = #"const o = `chrome-extension://${chrome.runtime.id}`;"#
        XCTAssertEqual(
            try apply(RuntimeIdOriginTransform(), source),
            #"const o = new URL(chrome.runtime.getURL("/")).origin;"#
        )
    }

    func testRuntimeIdOriginLeavesAURLWithAPathAlone() throws {
        // A concrete-host URL with a path is usually an OAuth redirect_uri
        // registered verbatim with the provider. Rewriting one breaks login.
        let source = #"const u = `chrome-extension://${chrome.runtime.id}/oauth_callback.html`;"#
        XCTAssertEqual(try apply(RuntimeIdOriginTransform(), source), source)
    }

    func testRuntimeIdOriginDropsThePrefixFromARegExpMatcher() throws {
        let source = #"const r = new RegExp(chrome.runtime.id + "/src/popup.html");"#
        XCTAssertEqual(
            try apply(RuntimeIdOriginTransform(), source),
            #"const r = new RegExp("/src/popup.html");"#
        )
    }

    func testRuntimeIdOriginLeavesANonPathRegExpAlone() throws {
        let source = #"const r = new RegExp(chrome.runtime.id + "x");"#
        XCTAssertEqual(try apply(RuntimeIdOriginTransform(), source), source)
    }

    func testRuntimeIdOriginIgnoresTheIdiomInsideAString() throws {
        let source = #"const s = "chrome.runtime.id + \"/src/popup.html\"";"#
        XCTAssertEqual(try apply(RuntimeIdOriginTransform(), source), source)
    }

    // MARK: - §5.2 ExecutionWorld

    func testExecutionWorldMemberIsInlined() throws {
        XCTAssertEqual(
            try apply(ScriptingExecutionWorldTransform(), "chrome.scripting.ExecutionWorld.ISOLATED"),
            #""ISOLATED""#
        )
    }

    func testExecutionWorldWithAGlobalPrefixIsConsumedWhole() throws {
        // Matching from `chrome` alone would leave `self."MAIN"` — a SyntaxError.
        XCTAssertEqual(
            try apply(ScriptingExecutionWorldTransform(), "self.chrome.scripting.ExecutionWorld.MAIN"),
            #""MAIN""#
        )
    }

    func testExecutionWorldOnAnotherObjectIsNotTheGlobal() throws {
        let source = "foo.chrome.scripting.ExecutionWorld.ISOLATED"
        XCTAssertEqual(try apply(ScriptingExecutionWorldTransform(), source), source)
    }

    func testExecutionWorldUnknownMemberIsLeftAlone() throws {
        let source = "chrome.scripting.ExecutionWorld.SOMETHING_NEW"
        XCTAssertEqual(try apply(ScriptingExecutionWorldTransform(), source), source)
    }

    func testExecutionWorldInsideAStringIsLeftAlone() throws {
        let source = #"const s = "chrome.scripting.ExecutionWorld.ISOLATED";"#
        XCTAssertEqual(try apply(ScriptingExecutionWorldTransform(), source), source)
    }

    // MARK: - §5.3 chrome-extension: literal

    func testSchemeTokenInAStringIsSwapped() throws {
        XCTAssertEqual(
            try apply(ChromeSchemeLiteralTransform(), #"const p = ["chrome-extension:"];"#),
            #"const p = ["safari-web-extension:"];"#
        )
    }

    func testSchemeWithAConcreteHostIsLeftAlone() throws {
        let source = #"const u = "chrome-extension://abcdefghijklmnop/x.html";"#
        XCTAssertEqual(try apply(ChromeSchemeLiteralTransform(), source), source)
    }

    func testPlaceholderHostSchemeIsSwapped() throws {
        XCTAssertEqual(
            try apply(
                ChromeSchemeLiteralTransform(),
                #"const u = "chrome-extension://__MSG_@@extension_id__/a.png";"#
            ),
            #"const u = "safari-web-extension://__MSG_@@extension_id__/a.png";"#
        )
    }

    func testPlaceholderHostSchemeIsSwappedInCSS() throws {
        XCTAssertEqual(
            try apply(
                ChromeSchemeLiteralTransform(),
                "a{background:url(chrome-extension://__MSG_@@extension_id__/f.woff)}",
                path: "content.css",
                language: .css
            ),
            "a{background:url(safari-web-extension://__MSG_@@extension_id__/f.woff)}"
        )
    }

    func testSelfPageTemplateBecomesGetURL() throws {
        XCTAssertEqual(
            try apply(
                ChromeSchemeLiteralTransform(),
                #"const u = `chrome-extension://${chrome.runtime.id}/popup.html`;"#
            ),
            #"const u = chrome.runtime.getURL("/popup.html");"#
        )
    }

    func testSelfPageTemplateWithAForeignHostIsLeftAlone() throws {
        // An interpolated host that is not provably the extension's own id is a
        // server-bound token, above all an OAuth redirect_uri.
        let source = #"const u = `chrome-extension://${serverId}/oauth`;"#
        XCTAssertEqual(try apply(ChromeSchemeLiteralTransform(), source), source)
    }

    func testSchemeInACommentIsLeftAlone() throws {
        let source = "// chrome-extension: is the Chrome scheme\nconst a = 1;"
        XCTAssertEqual(try apply(ChromeSchemeLiteralTransform(), source), source)
    }

    // MARK: - §5.4 native messaging

    func testConnectNativeCallSiteIsRedirected() throws {
        let result = try apply(NativeMessagingCallTransform(), #"chrome.runtime.connectNative("host")"#)
        // Shim is prepended, then the rewritten line
        XCTAssertTrue(result.contains("/* vibeduck-native-messaging-shim v1 */"))
        XCTAssertTrue(result.contains("chrome.runtime.__vibeduckConnectNative(\"host\")"))
    }

    func testSendNativeMessageCallSiteIsRedirected() throws {
        let result = try apply(NativeMessagingCallTransform(), #"chrome.runtime.sendNativeMessage("h", m)"#)
        // Shim is prepended, then the rewritten line
        XCTAssertTrue(result.contains("/* vibeduck-native-messaging-shim v1 */"))
        XCTAssertTrue(result.contains("chrome.runtime.__vibeduckSendNativeMessage(\"h\", m)"))
    }

    func testDestructuredNativeMessagingIsReportedNotGuessed() throws {
        let source = "const {connectNative} = chrome.runtime;"
        let input = TransformInput(
            path: "a.js",
            bytes: Array(source.utf8),
            language: .javascript,
            facts: ManifestFacts()
        )
        let output = try runner.run(NativeMessagingCallTransform(), on: input)
        XCTAssertEqual(String(decoding: output.bytes, as: UTF8.self), source)
        XCTAssertEqual(output.degradations.first?.reason, "NATIVE_MESSAGING_CALL_NOT_REWRITABLE")
        // No shim prepended when rewritten == 0
        XCTAssertFalse(output.bytes.containsSequence(Array("/* vibeduck-native-messaging-shim v1 */".utf8)))
    }

    func testNativeMessagingInsideAStringIsLeftAlone() throws {
        let source = #"const s = "chrome.runtime.connectNative(";"#
        XCTAssertEqual(try apply(NativeMessagingCallTransform(), source), source)
    }

    // MARK: - §5.4 native messaging shim injection

    func testShimPrependedWithSingleCallSite() throws {
        let source = "chrome.runtime.connectNative(\"host\");"
        let result = try apply(NativeMessagingCallTransform(), source)
        XCTAssertTrue(result.contains("/* vibeduck-native-messaging-shim v1 */"))
        XCTAssertTrue(result.contains("chrome.runtime.__vibeduckConnectNative(\"host\")"))
        // Shim comes before the rewritten line
        let shimMarkerRange = result.range(of: "/* vibeduck-native-messaging-shim v1 */")!
        let rewrittenRange = result.range(of: "__vibeduckConnectNative")!
        XCTAssertTrue(shimMarkerRange.lowerBound < rewrittenRange.lowerBound)
    }

    func testShimPrependedOnlyOnceWithMultipleCallSites() throws {
        let source = """
            chrome.runtime.connectNative("host1");
            chrome.runtime.sendNativeMessage("host2", {});
        """
        let result = try apply(NativeMessagingCallTransform(), source)
        // Count occurrences of the shim marker
        let marker = "/* vibeduck-native-messaging-shim v1 */"
        let count = result.components(separatedBy: marker).count - 1
        XCTAssertEqual(count, 1, "Shim should be prepended exactly once")
        XCTAssertTrue(result.contains("__vibeduckConnectNative"))
        XCTAssertTrue(result.contains("__vibeduckSendNativeMessage"))
    }

    func testIdempotencyNoDoublePrepend() throws {
        let source = "chrome.runtime.connectNative(\"host\");"
        let input = TransformInput(
            path: "a.js",
            bytes: Array(source.utf8),
            language: .javascript,
            facts: ManifestFacts()
        )
        // First run
        let output1 = try runner.run(NativeMessagingCallTransform(), on: input)
        // Second run on the output of the first
        let input2 = input.replacing(bytes: output1.bytes)
        let output2 = try runner.run(NativeMessagingCallTransform(), on: input2)
        // Second pass should have no changes (idempotency)
        XCTAssertTrue(output2.changes.isEmpty, "Second pass should be idempotent")
        // Marker should still appear only once
        let result = String(decoding: output2.bytes, as: UTF8.self)
        let count = result.components(separatedBy: "/* vibeduck-native-messaging-shim v1 */").count - 1
        XCTAssertEqual(count, 1, "Marker should appear exactly once after idempotency")
    }

    func testMarkerAlreadyPresentNoDoublePrepend() throws {
        let shimMarker = "/* vibeduck-native-messaging-shim v1 */"
        let source = """
            /* vibeduck-native-messaging-shim v1 */
            (function () { 'use strict'; /* existing shim */ })();
            chrome.runtime.connectNative("host");
        """
        let result = try apply(NativeMessagingCallTransform(), source)
        // Count occurrences of the shim marker
        let count = result.components(separatedBy: shimMarker).count - 1
        XCTAssertEqual(count, 1, "Should not prepend when marker already present")
    }

    func testUseStrictProloguePreserved() throws {
        let source = "'use strict';\nchrome.runtime.connectNative(\"host\");"
        let result = try apply(NativeMessagingCallTransform(), source)
        // Shim should come after the directive
        let strictRange = result.range(of: "'use strict'")!
        let shimRange = result.range(of: "/* vibeduck-native-messaging-shim v1 */")!
        XCTAssertTrue(strictRange.upperBound < shimRange.lowerBound, "Shim should come after 'use strict' directive")
    }

    func testShimAfterDirectiveWithoutSemicolonTerminatesDirective() throws {
        // 'use strict' with no `;` before the newline: without an explicit
        // terminator the shim's leading `(` joins the directive across the
        // newline (no ASI before `(`), calling the string literal.
        let source = "'use strict'\nchrome.runtime.connectNative(\"host\");"
        let result = try apply(NativeMessagingCallTransform(), source)
        XCTAssertTrue(result.contains("'use strict';"), "directive must be terminated, got:\n\(result)")
        let strictRange = result.range(of: "'use strict';")!
        let shimRange = result.range(of: "/* vibeduck-native-messaging-shim v1 */")!
        XCTAssertTrue(strictRange.upperBound <= shimRange.lowerBound)
    }

    func testShimAfterCRLFDirectiveWithoutSemicolonTerminatesDirective() throws {
        let source = "'use strict'\r\nchrome.runtime.connectNative(\"host\");"
        let result = try apply(NativeMessagingCallTransform(), source)
        XCTAssertTrue(result.contains("'use strict';"), "directive must be terminated, got:\n\(result)")
    }

    func testShimAfterCommentThenDirectiveWithoutSemicolon() throws {
        let source = "/* header */\n'use strict'\nchrome.runtime.connectNative(\"host\");"
        let result = try apply(NativeMessagingCallTransform(), source)
        XCTAssertTrue(result.contains("'use strict';"), "directive must be terminated, got:\n\(result)")
    }

    func testBOMPreservedWithShimAfterBOM() throws {
        let bom: [UInt8] = [0xEF, 0xBB, 0xBF]
        let sourceBytes: [UInt8] = bom + Array("chrome.runtime.connectNative(\"host\");".utf8)
        let input = TransformInput(
            path: "a.js",
            bytes: sourceBytes,
            language: .javascript,
            facts: ManifestFacts()
        )
        let output = try runner.run(NativeMessagingCallTransform(), on: input)
        // BOM should be preserved
        XCTAssertTrue(output.bytes.starts(with: bom), "BOM should be preserved")
        // Shim should come after BOM
        let result = String(decoding: output.bytes, as: UTF8.self)
        XCTAssertTrue(result.contains("/* vibeduck-native-messaging-shim v1 */"))
    }

    func testModuleSyntaxFileGetsShim() throws {
        let source = "export {};\nchrome.runtime.connectNative(\"host\");"
        let input = TransformInput(
            path: "a.mjs",
            bytes: Array(source.utf8),
            language: .module,
            facts: ManifestFacts()
        )
        let output = try runner.run(NativeMessagingCallTransform(), on: input)
        let result = String(decoding: output.bytes, as: UTF8.self)
        XCTAssertTrue(result.contains("/* vibeduck-native-messaging-shim v1 */"))
        XCTAssertTrue(result.contains("__vibeduckConnectNative"))
    }

    func testShimInsertedAfterHashbangLine() throws {
        // A hashbang must stay the file's first bytes; the shim goes after the
        // whole `#!…` line, not in front of it and not glued onto it.
        let source = "#!/usr/bin/env node\nchrome.runtime.connectNative(\"host\");"
        let result = try apply(NativeMessagingCallTransform(), source)
        let hashbangRange = result.range(of: "#!/usr/bin/env node")!
        let shimRange = result.range(of: "/* vibeduck-native-messaging-shim v1 */")!
        XCTAssertTrue(hashbangRange.upperBound <= shimRange.lowerBound,
                      "shim must come after the hashbang line, got:\n\(result)")
        XCTAssertTrue(result.hasPrefix("#!/usr/bin/env node\n"),
                      "hashbang must remain the first line, got:\n\(result)")
    }

    func testBOMOnlyFileGetsNoStraySemicolon() throws {
        // A BOM with no directive is not a directive prologue member: the shim
        // must not gain a `;` that terminates nothing.
        let bom: [UInt8] = [0xEF, 0xBB, 0xBF]
        let sourceBytes: [UInt8] = bom + Array("chrome.runtime.connectNative(\"host\");".utf8)
        let input = TransformInput(
            path: "a.js",
            bytes: sourceBytes,
            language: .javascript,
            facts: ManifestFacts()
        )
        let output = try runner.run(NativeMessagingCallTransform(), on: input)
        let result = String(decoding: output.bytes, as: UTF8.self)
        XCTAssertFalse(result.contains("\u{FEFF};"),
                       "no stray semicolon after a BOM-only prologue, got:\n\(result)")
    }

    func testShimSetsLastErrorDefensively() throws {
        // runtime.lastError can be a readonly IDL slot; a strict-mode plain
        // assignment would throw the TypeError this shim exists to prevent.
        // The shim must route both writes through the try/catch helper.
        XCTAssertTrue(NativeMessagingShim.source.contains("function setLastError(rt, value)"))
        // The only plain assignment left is the guarded one inside the helper.
        XCTAssertTrue(NativeMessagingShim.source.contains("try { rt.lastError = value; return; } catch (e) {}"))
        XCTAssertFalse(NativeMessagingShim.source.contains("rt.lastError = { message: LAST_ERROR }"))
    }

    // MARK: - Degradation reporting

    func testDegradationUNSUPPORTEDEmittedWhenRewritten() throws {
        let source = "chrome.runtime.connectNative(\"host\");"
        let input = TransformInput(
            path: "a.js",
            bytes: Array(source.utf8),
            language: .javascript,
            facts: ManifestFacts()
        )
        let output = try runner.run(NativeMessagingCallTransform(), on: input)
        let reasons = output.degradations.map { $0.reason }
        XCTAssertTrue(reasons.contains("NATIVE_MESSAGING_CALL_UNSUPPORTED"))
    }

    func testFoldedSingleDegradationWhenSeenGreaterThanRewritten() throws {
        let source = """
            const {connectNative} = chrome.runtime;
            chrome.runtime.connectNative("host");
        """
        let input = TransformInput(
            path: "a.js",
            bytes: Array(source.utf8),
            language: .javascript,
            facts: ManifestFacts()
        )
        let output = try runner.run(NativeMessagingCallTransform(), on: input)
        // One entry per file (the report counts degraded once per transform and
        // the spec ties that count to the entry count), with both facts folded
        // into the detail.
        XCTAssertEqual(output.degradations.count, 1)
        let degradation = output.degradations.first!
        XCTAssertEqual(degradation.reason, "NATIVE_MESSAGING_CALL_UNSUPPORTED")
        let detail = degradation.detail ?? ""
        XCTAssertTrue(detail.contains("redirected to stubs"))
        XCTAssertTrue(detail.contains("destructured or bracket-accessed"))
    }

    func testDestructuredOnlyNoUNSUPPORTED() throws {
        let source = "const {connectNative} = chrome.runtime;"
        let input = TransformInput(
            path: "a.js",
            bytes: Array(source.utf8),
            language: .javascript,
            facts: ManifestFacts()
        )
        let output = try runner.run(NativeMessagingCallTransform(), on: input)
        let reasons = output.degradations.map { $0.reason }
        XCTAssertTrue(reasons.contains("NATIVE_MESSAGING_CALL_NOT_REWRITABLE"))
        XCTAssertFalse(reasons.contains("NATIVE_MESSAGING_CALL_UNSUPPORTED"))
    }

    func testStringLiteralOnlyNoDegradations() throws {
        let source = #"const s = "chrome.runtime.connectNative";"#
        let input = TransformInput(
            path: "a.js",
            bytes: Array(source.utf8),
            language: .javascript,
            facts: ManifestFacts()
        )
        let output = try runner.run(NativeMessagingCallTransform(), on: input)
        XCTAssertTrue(output.degradations.isEmpty, "String literal only should have no degradations")
        XCTAssertTrue(output.changes.isEmpty, "String literal only should have no changes")
    }

    // MARK: - §5.5 ancestorOrigins

    func testAncestorOriginsIndexReadIsGuarded() throws {
        XCTAssertEqual(
            try apply(AncestorOriginsTransform(), "location.ancestorOrigins[0].includes(x)"),
            #"(location.ancestorOrigins[0] || "").includes(x)"#
        )
    }

    func testAncestorOriginsOptionalChainIsGuarded() throws {
        XCTAssertEqual(
            try apply(AncestorOriginsTransform(), "location.ancestorOrigins?.[0].includes(x)"),
            #"(location.ancestorOrigins?.[0] || "").includes(x)"#
        )
    }

    func testAncestorOriginsWithoutAMethodCallIsLeftAlone() throws {
        // A bare index read assigned to a variable already tolerates undefined.
        let source = "const a = location.ancestorOrigins[0];"
        XCTAssertEqual(try apply(AncestorOriginsTransform(), source), source)
    }

    func testAncestorOriginsInsideAStringIsLeftAlone() throws {
        let source = #"const s = "location.ancestorOrigins[0].includes(x)";"#
        XCTAssertEqual(try apply(AncestorOriginsTransform(), source), source)
    }

    // MARK: - §5.6 gecko settings

    func testGeckoBlockReadIsOptionalChained() throws {
        // The transform matches the literal property name, not a local alias:
        // `bss` is the doc's shorthand for `manifest.browser_specific_settings`.
        XCTAssertEqual(
            try apply(GeckoSettingsTransform(), "manifest.browser_specific_settings.gecko.update_url"),
            "manifest.browser_specific_settings.gecko?.update_url"
        )
    }

    func testGeckoBlockReadOnTheFullNameIsOptionalChained() throws {
        XCTAssertEqual(
            try apply(GeckoSettingsTransform(), "browser_specific_settings.gecko.update_url"),
            "browser_specific_settings.gecko?.update_url"
        )
    }

    func testGeckoAlreadyOptionalChainedIsLeftAlone() throws {
        let source = "browser_specific_settings.gecko?.update_url"
        XCTAssertEqual(try apply(GeckoSettingsTransform(), source), source)
    }

    func testGeckoInsideAStringIsLeftAlone() throws {
        let source = #"const s = "browser_specific_settings.gecko.update_url";"#
        XCTAssertEqual(try apply(GeckoSettingsTransform(), source), source)
    }

    // MARK: - §5.7 content script lexical declarations

    func testTopLevelConstAndLetBecomeVar() throws {
        let source = "const a = 1;\nlet b = 2;\n"
        XCTAssertEqual(
            try apply(
                ContentScriptLexicalTransform(),
                source,
                path: "content.js",
                facts: facts(contentScripts: ["content.js"])
            ),
            "var a = 1;\nvar b = 2;\n"
        )
    }

    func testConstInsideAFunctionIsLeftAlone() throws {
        let source = "function f() { const a = 1; }\n"
        XCTAssertEqual(
            try apply(
                ContentScriptLexicalTransform(),
                source,
                path: "content.js",
                facts: facts(contentScripts: ["content.js"])
            ),
            source
        )
    }

    func testConstInsideAForHeaderIsLeftAlone() throws {
        // `for (const x of y)` is a loop binding, not a top-level declaration.
        let source = "for (const x of y) { use(x); }\n"
        XCTAssertEqual(
            try apply(
                ContentScriptLexicalTransform(),
                source,
                path: "content.js",
                facts: facts(contentScripts: ["content.js"])
            ),
            source
        )
    }

    func testLexicalDemotionDoesNotApplyOutsideAContentScript() throws {
        let source = "const a = 1;\n"
        XCTAssertEqual(
            try apply(ContentScriptLexicalTransform(), source, path: "background.js"),
            source
        )
    }

    func testConstInsideAStringIsLeftAlone() throws {
        let source = #"const s = "const a = 1;";"#
        XCTAssertEqual(
            try apply(
                ContentScriptLexicalTransform(),
                source,
                path: "content.js",
                facts: facts(contentScripts: ["content.js"])
            ),
            #"var s = "const a = 1;";"#
        )
    }

    // MARK: - Registry

    func testEveryRegisteredTransformDeclaresAllThreePostConditions() throws {
        let registry = try TransformRegistry.standard()
        XCTAssertEqual(registry.transforms.count, 7)
        for transform in registry.transforms {
            XCTAssertEqual(
                TransformRegistry.missingPostConditions(transform),
                [],
                "\(transform.id) does not declare all three post-conditions"
            )
        }
    }

    func testEveryRegisteredTransformHasAQuirkRecord() throws {
        let registry = try TransformRegistry.standard()
        for transform in registry.transforms {
            XCTAssertNotNil(
                Quirks.quirk(forTransform: transform.id.rawValue),
                "\(transform.id) has no record in EngineQuirks"
            )
        }
    }

    func testRegistryRejectsATransformMissingAPostCondition() {
        XCTAssertThrowsError(try TransformRegistry([NoPostConditionsTransform()])) { error in
            guard case TransformContractViolation.missingPostConditions(_, let missing) = error else {
                return XCTFail("unexpected error: \(error)")
            }
            XCTAssertEqual(missing, ["parses", "idempotent", "diffBudget"])
        }
    }

    func testRegistryRejectsABudgetAboveTheCeiling() {
        XCTAssertThrowsError(try TransformRegistry([GreedyBudgetTransform()])) { error in
            guard case TransformContractViolation.budgetTooLarge = error else {
                return XCTFail("unexpected error: \(error)")
            }
        }
    }

    // MARK: - The runner actually refuses

    /// §2: `run` takes no URL and returns no file handle, so it **cannot** write.
    /// That is the structural form of "do not write what does not parse", and a
    /// signature change that added a path would remove the guarantee silently.
    func testRunnerHasNoWritePath() throws {
        let source = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent() // EngineCLITests
            .deletingLastPathComponent() // Tests
            .deletingLastPathComponent() // Engine
            .appendingPathComponent("Sources/EngineCore/TransformRunner.swift")
        let text = try String(contentsOf: source, encoding: .utf8)

        for forbidden in ["URL(", "FileManager", "write(to:", "Data(contentsOf:"] {
            XCTAssertFalse(
                text.contains(forbidden),
                "TransformRunner must not be able to write, but mentions `\(forbidden)`"
            )
        }
    }

    /// Exit condition 3 of `migration.md` §5: a deliberately broken transform
    /// must make the test red. This one turns `foo` into `foo(`, which does not
    /// parse.
    ///
    /// The input is padded so the 5% budget is larger than the change: the point
    /// of this test is the parse check, and a budget rejection would hide it.
    func testRunnerRejectsOutputThatDoesNotParse() {
        let source = "const a = foo;\n" + String(repeating: "// pad\n", count: 40)
        let input = TransformInput(
            path: "a.js",
            bytes: Array(source.utf8),
            language: .javascript,
            facts: ManifestFacts()
        )
        XCTAssertThrowsError(try runner.run(BreaksSyntaxTransform(), on: input)) { error in
            guard case TransformRejection.doesNotParse = error else {
                return XCTFail("unexpected error: \(error)")
            }
        }
    }

    func testRunnerRejectsATransformThatIsNotIdempotent() {
        let source = "const a = 1;\n" + String(repeating: "// pad\n", count: 40)
        let input = TransformInput(
            path: "a.js",
            bytes: Array(source.utf8),
            language: .javascript,
            facts: ManifestFacts()
        )
        XCTAssertThrowsError(try runner.run(NotIdempotentTransform(), on: input)) { error in
            guard case TransformRejection.notIdempotent = error else {
                return XCTFail("unexpected error: \(error)")
            }
        }
    }

    func testRunnerRejectsATransformOverItsDiffBudget() {
        let source = "const a = 1;\n" + String(repeating: "// pad\n", count: 40)
        let input = TransformInput(
            path: "a.js",
            bytes: Array(source.utf8),
            language: .javascript,
            facts: ManifestFacts()
        )
        XCTAssertThrowsError(try runner.run(OverBudgetTransform(), on: input)) { error in
            guard case TransformRejection.diffBudgetExceeded(_, _, let changed, let budget) = error else {
                return XCTFail("unexpected error: \(error)")
            }
            XCTAssertGreaterThan(changed, budget)
        }
    }

    /// Two edits claiming the same byte is a bug in the transform, not an unsafe
    /// rewrite. It must stop the run: dropping one would ship an extension with
    /// a rewrite missing while the report says success.
    func testOverlappingEditsAreAContractViolationNotADegradation() {
        let input = TransformInput(
            path: "a.js",
            bytes: Array("const a = 1;".utf8),
            language: .javascript,
            facts: ManifestFacts()
        )
        XCTAssertThrowsError(try runner.run(OverlappingEditsTransform(), on: input)) { error in
            guard case TransformContractViolation.overlappingEdits(let path, let range) = error else {
                return XCTFail("unexpected error: \(error)")
            }
            XCTAssertEqual(path, "a.js")
            XCTAssertEqual(range, 1..<4)
        }
    }

    /// An insertion (empty range) at the same offset as a rewrite must apply first,
    /// deterministically — the shim prepend can share its offset with a rewrite.
    func testInsertionAtSameOffsetAppliesBeforeRewrite() throws {
        var edits = EditList()
        edits.replace(2..<5, with: "Y")
        edits.replace(2..<2, with: "X")
        let output = try edits.apply(to: Array("abcdef".utf8), file: "a.js",
                                     transform: TransformID("test.insert-first"), quirk: nil)
        XCTAssertEqual(String(decoding: output.bytes, as: UTF8.self), "abXYf")
        XCTAssertEqual(output.changes.count, 2)
    }

    // MARK: - Parse check

    func testParseCheckAcceptsValidJavaScript() {
        XCTAssertEqual(ParseCheck.check(Array("const a = 1;".utf8), language: .javascript), .ok)
    }

    func testParseCheckRejectsBrokenJavaScript() {
        guard case .failed = ParseCheck.check(Array("const a = ;".utf8), language: .javascript) else {
            return XCTFail("expected a parse failure")
        }
    }

    /// A module is not handed to `JSCheckScriptSyntax` as-is — it rejects
    /// `import` and `export`. The declarations are blanked first, so the
    /// expressions around them are still checked. See the section below.
    func testParseCheckChecksAModuleRatherThanSkippingIt() {
        XCTAssertEqual(ParseCheck.check(Array("export const a = 1;".utf8), language: .module), .ok)
    }

    /// A source carrying a NUL byte was parsed only up to it, so a file whose
    /// syntax was broken after the NUL came back `ok` — a post-condition saying it
    /// checked something it never read. Fail closed, and say which byte.
    func testParseCheckRejectsASourceWithANULByte() throws {
        let bytes = Array("var a = 1;\u{0}))".utf8)

        let outcome = ParseCheck.check(bytes, language: .javascript)

        guard case let .failed(offset, message) = outcome else {
            return XCTFail("expected a parse failure, got \(outcome)")
        }
        XCTAssertEqual(offset, 10)
        XCTAssertTrue(message.contains("NUL"), message)
    }

    /// A module reaches the same check after its declarations are blanked, so the
    /// NUL is refused there too rather than read as the end of the file.
    func testParseCheckRejectsAModuleWithANULByte() {
        let bytes = Array("export const a = 1;\u{0}))".utf8)

        guard case .failed = ParseCheck.check(bytes, language: .module) else {
            return XCTFail("expected a parse failure")
        }
    }

    // MARK: - ES modules are checked, not skipped

    /// The whole point of the neutralisation: a module's expressions are parsed.
    /// Before this, every modern extension's rewrites went unchecked.
    func testAModuleWithImportsAndExportsIsChecked() {
        let source = """
        import { a } from "./a.js";
        export const b = a + 1;
        export function f() { return b; }
        """
        XCTAssertEqual(ParseCheck.check(Array(source.utf8), language: .module), .ok)
    }

    /// And a broken expression inside a module is caught, which is the case that
    /// used to be reported as `unavailable`.
    func testAModuleWithABrokenExpressionIsRejected() {
        let source = """
        import { a } from "./a.js";
        export const b = ;
        """
        guard case .failed = ParseCheck.check(Array(source.utf8), language: .module) else {
            return XCTFail("expected a parse failure")
        }
    }

    /// Blanking must not move a byte, or the reported offset points at the wrong
    /// place.
    func testModuleNeutralisationPreservesEveryByteOffset() throws {
        let source = """
        import { a, b } from "./ab.js";
        export { a, b };
        export * from "./star.js";
        export default 42;
        export function f() {}
        """
        let neutralised = try XCTUnwrap(ParseCheck.neutraliseModuleSyntax(Array(source.utf8)))
        XCTAssertEqual(neutralised.utf8.count, source.utf8.count)
        XCTAssertEqual(ParseCheck.check(Array(source.utf8), language: .module), .ok)
    }

    func testAMultiLineImportIsNeutralisedWhole() {
        let source = """
        import {
          a,
          b
        } from "./ab.js";
        export const c = a + b;
        """
        XCTAssertEqual(ParseCheck.check(Array(source.utf8), language: .module), .ok)
    }

    /// A semicolon-less module is the case where a wrong delimiter would blank
    /// real code. It has to end at the newline, not run to EOF.
    func testASemicolonlessImportEndsAtTheNewline() throws {
        let source = """
        import a from "./a.js"
        const b = a + 1
        export { b }
        """
        let neutralised = try XCTUnwrap(ParseCheck.neutraliseModuleSyntax(Array(source.utf8)))
        XCTAssertTrue(
            neutralised.contains("const b = a + 1"),
            "the import blanked past its own line: \(neutralised)"
        )
        XCTAssertEqual(ParseCheck.check(Array(source.utf8), language: .module), .ok)
    }

    /// `export default async () => {}` is an expression and survives blanking.
    func testADefaultArrowExportIsChecked() {
        let source = "export default async () => { return 1; };"
        XCTAssertEqual(ParseCheck.check(Array(source.utf8), language: .module), .ok)
    }

    /// `export default function () {}` is legal only as a declaration, so
    /// blanking `export default` would leave a nameless declaration. Reporting
    /// `unavailable` is honest; reporting a failure would be a lie.
    func testAnAnonymousDefaultExportIsReportedAsUnavailable() {
        let source = "export default function () { return 1; }"
        guard case .unavailable = ParseCheck.check(Array(source.utf8), language: .module) else {
            return XCTFail("expected unavailable, not a pass and not a failure")
        }
    }

    // MARK: - Modules that use `import.meta`

    /// `import.meta` is legal in a module and nowhere else. Leaving it in the
    /// neutralised text made the script parse reject the whole file, so every
    /// rewrite on such a module came back as `PARSE_CHECK_FAILED` — a
    /// degradation that should have been a pass, reported as a wrong answer.
    func testAModuleUsingImportMetaIsChecked() {
        let source = "const u = import.meta.url;\nexport const v = u;\n"
        XCTAssertEqual(ParseCheck.check(Array(source.utf8), language: .module), .ok)
    }

    /// The stand-in is the length of `import.meta`, so the swap cannot move a
    /// byte and a reported offset still points at the right place.
    func testImportMetaNeutralisationPreservesEveryByteOffset() throws {
        let source = "const r = import.meta.resolve ? 1 : 2;\nexport { r };\n"
        let neutralised = try XCTUnwrap(ParseCheck.neutraliseModuleSyntax(Array(source.utf8)))
        XCTAssertEqual(neutralised.utf8.count, source.utf8.count)
        XCTAssertFalse(neutralised.contains("import.meta"))
    }

    /// Accepting `import.meta` must not turn the check into a rubber stamp: a
    /// syntax error beside it is still caught.
    func testABrokenExpressionNextToImportMetaIsStillRejected() {
        let source = "const u = import.meta.url;\nexport const v = ;\n"
        guard case .failed = ParseCheck.check(Array(source.utf8), language: .module) else {
            return XCTFail("a broken expression next to import.meta must still fail")
        }
    }

    /// `obj.import` is a property, not the module keyword: only a bare
    /// `import.meta` is swapped.
    func testAPropertyNamedImportIsNotImportMeta() throws {
        let source = "const u = obj.import.meta;\n"
        let neutralised = try XCTUnwrap(ParseCheck.neutraliseModuleSyntax(Array(source.utf8)))
        XCTAssertTrue(neutralised.contains("obj.import.meta"), neutralised)
    }

    /// The pin, on the chunk that failed: SFDC Police 1.1.20's
    /// `assets/salesforce-urls.*.js` is a module whose body uses
    /// `import.meta.resolve` and whose `location.protocol` check compares
    /// against `` `chrome-extension:` ``. The rewrite is legitimate, so it has
    /// to land with no rejection and no degradation.
    func testChromeSchemeLiteralIsRewrittenInAModuleUsingImportMeta() throws {
        let source = try String(
            contentsOf: fixture("modules/sfdc-police-salesforce-urls.js"),
            encoding: .utf8
        )
        let bytes = Array(source.utf8)
        XCTAssertEqual(ScriptLanguage.detect(path: "assets/salesforce-urls.js", bytes: bytes), .module)

        let output = try runner.run(
            ChromeSchemeLiteralTransform(),
            on: TransformInput(
                path: "assets/salesforce-urls.js",
                bytes: bytes,
                language: .module,
                facts: ManifestFacts()
            )
        )

        let rewritten = String(decoding: output.bytes, as: UTF8.self)
        XCTAssertTrue(
            rewritten.contains("location.protocol===`safari-web-extension:`"),
            "the scheme comparison was not rewritten: \(rewritten)"
        )
        XCTAssertFalse(
            rewritten.contains("chrome-extension:"),
            "an old scheme survived the rewrite: \(rewritten)"
        )
        XCTAssertTrue(output.degradations.isEmpty, "\(output.degradations)")
        XCTAssertEqual(
            output.bytes.count,
            bytes.count + 4,
            "`safari-web-extension:` is four bytes longer than `chrome-extension:`, and the "
                + "fixture carries exactly one occurrence in code"
        )
    }

    private func fixture(_ path: String) -> URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent() // EngineCLITests
            .deletingLastPathComponent() // Tests
            .appendingPathComponent("Fixtures")
            .appendingPathComponent(path)
    }

    // MARK: - CSS structure

    func testBalancedCSSIsAccepted() {
        let source = """
        .a { background: url("chrome-extension://__MSG_@@extension_id__/x.png"); }
        /* a comment with { unbalanced braces } inside */
        .b { color: red; }
        """
        XCTAssertEqual(ParseCheck.check(Array(source.utf8), language: .css), .ok)
    }

    func testAnUnbalancedCSSBraceIsRejected() {
        guard case .failed = ParseCheck.check(Array(".a { color: red;".utf8), language: .css) else {
            return XCTFail("expected a failure")
        }
    }

    func testAnUnterminatedCSSStringIsRejected() {
        guard case .failed = ParseCheck.check(Array(".a { content: \"x; }".utf8), language: .css) else {
            return XCTFail("expected a failure")
        }
    }

    func testAnUnterminatedCSSCommentIsRejected() {
        guard case .failed = ParseCheck.check(Array(".a { } /* open".utf8), language: .css) else {
            return XCTFail("expected a failure")
        }
    }

    /// A brace inside a string or a comment is not structure.
    func testCSSBracesInsideStringsAndCommentsAreIgnored() {
        let source = ".a { content: \"}\"; } /* } */"
        XCTAssertEqual(ParseCheck.check(Array(source.utf8), language: .css), .ok)
    }

    // MARK: - Language detection

    /// A `.js` with a top-level `export` is a module whatever its extension
    /// says. Reading it as a classic script makes the parse check reject every
    /// legitimate rewrite on it.
    func testTopLevelExportMakesAJavaScriptFileAModule() {
        XCTAssertEqual(
            ScriptLanguage.detect(path: "a.js", bytes: Array("export const a = 1;".utf8)),
            .module
        )
        XCTAssertEqual(
            ScriptLanguage.detect(path: "a.js", bytes: Array("import fs from \"node:fs\";".utf8)),
            .module
        )
    }

    func testDynamicImportDoesNotMakeAFileAModule() {
        XCTAssertEqual(
            ScriptLanguage.detect(path: "a.js", bytes: Array("const m = await import(\"x\");".utf8)),
            .javascript
        )
    }

    func testImportAsAPropertyDoesNotMakeAFileAModule() {
        XCTAssertEqual(
            ScriptLanguage.detect(path: "a.js", bytes: Array("obj.import(\"x\");".utf8)),
            .javascript
        )
    }

    func testImportInsideAFunctionOrAStringDoesNotMakeAFileAModule() {
        XCTAssertEqual(
            ScriptLanguage.detect(
                path: "a.js",
                bytes: Array("function f() { import(\"x\"); }".utf8)
            ),
            .javascript
        )
        XCTAssertEqual(
            ScriptLanguage.detect(path: "a.js", bytes: Array("const s = \"import x\";".utf8)),
            .javascript
        )
    }

    func testAnExplicitModuleExtensionIsAModuleWithoutLookingAtTheBytes() {
        XCTAssertEqual(ScriptLanguage.detect(path: "a.mjs", bytes: Array("var a = 1;".utf8)), .module)
        XCTAssertEqual(ScriptLanguage.detect(path: "a.css", bytes: Array("a{}".utf8)), .css)
        XCTAssertEqual(ScriptLanguage.detect(path: "a.txt", bytes: Array("x".utf8)), nil)
    }

    /// An unchecked rewrite must not be reported as verified. The runner records
    /// the degradation instead of silently treating `unavailable` as a pass.
    func testAnUncheckedRewriteIsReportedAsADegradation() throws {
        // An anonymous default export is the one module form that cannot be
        // parsed as a script, so it is the one that stays unchecked.
        let source = """
        export default function () {
          return `chrome-extension://${chrome.runtime.id}`;
        }
        """
        let input = TransformInput(
            path: "a.js",
            bytes: Array(source.utf8),
            language: .module,
            facts: ManifestFacts()
        )
        let output = try runner.run(RuntimeIdOriginTransform(), on: input)

        XCTAssertFalse(output.changes.isEmpty, "the fixture has to be rewritten to test this")
        XCTAssertTrue(
            output.degradations.contains { $0.reason == "PARSE_CHECK_UNAVAILABLE" },
            "an unchecked rewrite was reported without a degradation"
        )
    }

    /// A module whose declarations can be blanked **is** checked, so it carries
    /// no degradation. Without this, the test above would pass for the wrong
    /// reason — it would look like modules are never checked.
    func testACheckedModuleRewriteCarriesNoDegradation() throws {
        let source = """
        import { x } from "./x.js";
        export const u = `chrome-extension://${chrome.runtime.id}`;
        """
        let input = TransformInput(
            path: "a.js",
            bytes: Array(source.utf8),
            language: .module,
            facts: ManifestFacts()
        )
        let output = try runner.run(RuntimeIdOriginTransform(), on: input)

        XCTAssertFalse(output.changes.isEmpty)
        XCTAssertEqual(output.degradations, [])
    }

    /// A classic script is checked by `JSCheckScriptSyntax` directly, so it
    /// carries no degradation either.
    func testACheckedRewriteCarriesNoDegradation() throws {
        let input = TransformInput(
            path: "a.js",
            bytes: Array("const u = `chrome-extension://${chrome.runtime.id}`;".utf8),
            language: .javascript,
            facts: ManifestFacts()
        )
        let output = try runner.run(RuntimeIdOriginTransform(), on: input)

        XCTAssertFalse(output.changes.isEmpty)
        XCTAssertEqual(output.degradations, [])
    }
}

// MARK: - Deliberately broken transforms

private struct NoPostConditionsTransform: Transform {
    let id = TransformID("test.no-post-conditions")
    let languages: Set<ScriptLanguage> = [.javascript]
    var postConditions: [PostCondition] { [] }
    func appliesWhen(_ input: TransformInput) -> Bool { true }
    func apply(_ input: TransformInput) throws -> TransformOutput { .unchanged(input) }
}

private struct GreedyBudgetTransform: Transform {
    let id = TransformID("test.greedy-budget")
    let languages: Set<ScriptLanguage> = [.javascript]
    var postConditions: [PostCondition] {
        [.parses(.javascript), .idempotent, .diffBudget(fraction: 0.5)]
    }
    func appliesWhen(_ input: TransformInput) -> Bool { true }
    func apply(_ input: TransformInput) throws -> TransformOutput { .unchanged(input) }
}

private struct BreaksSyntaxTransform: Transform {
    let id = TransformID("test.breaks-syntax")
    let languages: Set<ScriptLanguage> = [.javascript]
    func appliesWhen(_ input: TransformInput) -> Bool { true }
    func apply(_ input: TransformInput) throws -> TransformOutput {
        var edits = EditList()
        for range in input.bytes.ranges(of: Array("foo".utf8)) {
            edits.replace(range, with: "foo(")
        }
        return try edits.apply(to: input.bytes, file: input.path, transform: id, quirk: nil)
    }
}

private struct NotIdempotentTransform: Transform {
    let id = TransformID("test.not-idempotent")
    let languages: Set<ScriptLanguage> = [.javascript]
    func appliesWhen(_ input: TransformInput) -> Bool { true }
    func apply(_ input: TransformInput) throws -> TransformOutput {
        var edits = EditList()
        // Appends a comment every pass, so the second pass always finds work.
        edits.replace(input.bytes.count..<input.bytes.count, with: "// x\n")
        return try edits.apply(to: input.bytes, file: input.path, transform: id, quirk: nil)
    }
}

private struct OverBudgetTransform: Transform {
    let id = TransformID("test.over-budget")
    let languages: Set<ScriptLanguage> = [.javascript]
    func appliesWhen(_ input: TransformInput) -> Bool { true }
    func apply(_ input: TransformInput) throws -> TransformOutput {
        var edits = EditList()
        // Rewrites the whole file, which is 100% — far past the 5% ceiling.
        edits.replace(0..<input.bytes.count, with: "const a = 1;")
        return try edits.apply(to: input.bytes, file: input.path, transform: id, quirk: nil)
    }
}

/// Two edits claiming the same byte. Dropping one would ship an extension with a
/// rewrite missing and report success, so the list refuses to apply.
private struct OverlappingEditsTransform: Transform {
    let id = TransformID("test.overlapping-edits")
    let languages: Set<ScriptLanguage> = [.javascript]
    func appliesWhen(_ input: TransformInput) -> Bool { true }
    func apply(_ input: TransformInput) throws -> TransformOutput {
        var edits = EditList()
        edits.replace(0..<3, with: "aaa")
        edits.replace(1..<4, with: "bbb")
        return try edits.apply(to: input.bytes, file: input.path, transform: id, quirk: nil)
    }
}
