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
        XCTAssertEqual(
            try apply(NativeMessagingCallTransform(), #"chrome.runtime.connectNative("host")"#),
            #"chrome.runtime.__viaductConnectNative("host")"#
        )
    }

    func testSendNativeMessageCallSiteIsRedirected() throws {
        XCTAssertEqual(
            try apply(NativeMessagingCallTransform(), #"chrome.runtime.sendNativeMessage("h", m)"#),
            #"chrome.runtime.__viaductSendNativeMessage("h", m)"#
        )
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
    }

    func testNativeMessagingInsideAStringIsLeftAlone() throws {
        let source = #"const s = "chrome.runtime.connectNative(";"#
        XCTAssertEqual(try apply(NativeMessagingCallTransform(), source), source)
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

    // MARK: - Parse check

    func testParseCheckAcceptsValidJavaScript() {
        XCTAssertEqual(ParseCheck.check(Array("const a = 1;".utf8), language: .javascript), .ok)
    }

    func testParseCheckRejectsBrokenJavaScript() {
        guard case .failed = ParseCheck.check(Array("const a = ;".utf8), language: .javascript) else {
            return XCTFail("expected a parse failure")
        }
    }

    /// A module cannot be checked without evaluating it, and reporting it as
    /// checked would be a lie. `unavailable` is the honest answer.
    func testParseCheckReportsModulesAsUnavailable() {
        guard case .unavailable = ParseCheck.check(Array("export const a = 1;".utf8), language: .module) else {
            return XCTFail("expected unavailable")
        }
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
        let input = TransformInput(
            path: "a.js",
            bytes: Array("const u = `chrome-extension://${chrome.runtime.id}`;".utf8),
            language: .module,
            facts: ManifestFacts()
        )
        let output = try runner.run(RuntimeIdOriginTransform(), on: input)

        XCTAssertFalse(output.changes.isEmpty, "the fixture has to be rewritten to test this")
        XCTAssertTrue(
            output.degradations.contains { $0.reason == "PARSE_CHECK_UNAVAILABLE" },
            "a module rewrite was reported without a degradation"
        )
    }

    /// The same rewrite on a classic script is checked, so it carries no
    /// degradation. Otherwise the test above would pass for the wrong reason.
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
        return edits.apply(to: input.bytes, file: input.path, transform: id, quirk: nil)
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
        return edits.apply(to: input.bytes, file: input.path, transform: id, quirk: nil)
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
        return edits.apply(to: input.bytes, file: input.path, transform: id, quirk: nil)
    }
}
