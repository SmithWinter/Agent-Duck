@testable import EngineCore
import EngineJSTokenizer
import XCTest

/// The corpus test: real JavaScript, not fixtures.
///
/// Exit condition 4 of `docs/architecture/migration.md` §5 — "corpus extension
/// thật chạy qua được, tỉ lệ file fail parse check dưới 2%".
///
/// Two sources:
///
/// - `Resources/engine/dist` — 32 bundles, 1.1 MB, written by a different
///   toolchain than this one. All ES modules, so they exercise the module
///   neutralisation in `ParseCheck` as well as the tokenizer.
/// - `Extension/Resources` — the app's own two classic scripts, which go through
///   `JSCheckScriptSyntax` directly.
///
/// 47 transform runs are parse-checked across the two, none unavailable.
final class CorpusTests: XCTestCase {
    private var root: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent() // EngineCLITests
            .deletingLastPathComponent() // Tests
            .deletingLastPathComponent() // Engine
            .deletingLastPathComponent() // repo root
    }

    private var dist: URL { root.appendingPathComponent("Resources/engine/dist") }
    private var extensionResources: URL { root.appendingPathComponent("Extension/Resources") }

    /// Every `.js` in the corpus, as `(path, bytes)`.
    private func corpus() throws -> [(path: String, bytes: [UInt8])] {
        guard FileManager.default.fileExists(atPath: dist.path) else {
            throw XCTSkip("the old engine's dist is not present")
        }
        var files: [(String, [UInt8])] = []

        for sub in try FileManager.default.subpathsOfDirectory(atPath: dist.path)
            .filter({ $0.hasSuffix(".js") }).sorted()
        {
            files.append(("dist/\(sub)", [UInt8](try Data(contentsOf: dist.appendingPathComponent(sub)))))
        }
        for sub in try FileManager.default.subpathsOfDirectory(atPath: extensionResources.path)
            .filter({ $0.hasSuffix(".js") }).sorted()
        {
            files.append((
                "Extension/Resources/\(sub)",
                [UInt8](try Data(contentsOf: extensionResources.appendingPathComponent(sub)))
            ))
        }
        return files
    }

    /// The tokenizer must account for every byte exactly once. A gap would hide
    /// code from a transform; an overlap would let one byte be rewritten twice.
    func testTokenizerTilesEveryRealBundle() throws {
        for file in try corpus() {
            var cursor = 0
            for token in JSTokenizer.tokenize(file.bytes) {
                XCTAssertEqual(
                    token.range.lowerBound,
                    cursor,
                    "\(file.path): gap or overlap at \(token)"
                )
                cursor = token.range.upperBound
            }
            XCTAssertEqual(cursor, file.bytes.count, "\(file.path): tokenizer stopped early")
        }
    }

    /// Every transform, over every real file it claims to handle. The measure is
    /// how often the parse check rejects the output.
    ///
    /// Modules are checked too: `ParseCheck` blanks the `import`/`export`
    /// declarations — which no transform touches — and parses the rest. So the
    /// 2% figure below is measured on 1.1 MB of real module code, not on two
    /// hand-written scripts.
    func testRealBundlesSurviveEveryTransform() throws {
        let registry = try TransformRegistry.standard()
        let runner = TransformRunner()
        // No content scripts: the lexical transform would demote every top-level
        // `const` in a 1 MB bundle, which is a different experiment.
        let facts = ManifestFacts()

        var attempted = 0
        var checked = 0
        var unavailable: [String] = []
        var changed = 0
        var parseFailures: [String] = []
        var otherRejections: [String] = []

        for file in try corpus() {
            guard let language = ScriptLanguage.detect(path: file.path, bytes: file.bytes)
            else { continue }

            for transform in registry.transforms {
                let input = TransformInput(
                    path: file.path,
                    bytes: file.bytes,
                    language: language,
                    facts: facts
                )
                guard transform.appliesWhen(input) else { continue }
                attempted += 1

                do {
                    let output = try runner.run(transform, on: input)
                    if !output.changes.isEmpty { changed += 1 }
                    if output.degradations.contains(where: {
                        $0.reason == "PARSE_CHECK_UNAVAILABLE"
                    }) {
                        unavailable.append("\(transform.id) on \(file.path)")
                    } else {
                        checked += 1
                    }
                } catch let rejection as TransformRejection {
                    switch rejection {
                    case .doesNotParse:
                        // The check ran and said no. That is a checked run.
                        checked += 1
                        parseFailures.append("\(transform.id) on \(file.path)")
                    default:
                        otherRejections.append("\(transform.id) on \(file.path): \(rejection)")
                    }
                }
            }
        }

        XCTAssertGreaterThan(attempted, 0, "no transform claimed any file")
        XCTAssertGreaterThan(changed, 0, "no file was changed at all")

        // Every file in the corpus is a language the engine can check. If one
        // stops being checkable, the 2% rate silently stops covering it.
        XCTAssertEqual(
            unavailable,
            [],
            "these rewrites went unchecked: " + unavailable.joined(separator: ", ")
        )
        XCTAssertGreaterThanOrEqual(
            checked,
            40,
            "only \(checked) runs were parse-checked; the 2% rate is vacuous"
        )

        let rate = Double(parseFailures.count) / Double(checked)
        XCTAssertLessThan(
            rate,
            0.02,
            "\(parseFailures.count)/\(checked) broke the parse check: "
                + parseFailures.joined(separator: ", ")
        )
        XCTAssertEqual(
            otherRejections,
            [],
            "a budget or idempotency rejection on real code is a bug: "
                + otherRejections.joined(separator: ", ")
        )
    }

    /// Rebuild each output from the spans the transform reported, and compare.
    ///
    /// This is the check that works on modules too: it does not need a parser,
    /// only the claim that "these bytes, and no others, changed". If a transform
    /// touched a byte it did not report, the rebuild will not match — which is
    /// exactly the failure that would make a report lie about what it did.
    func testEveryRewriteIsConfinedToItsReportedSpans() throws {
        let registry = try TransformRegistry.standard()
        let runner = TransformRunner()
        let facts = ManifestFacts()

        var verified = 0
        for file in try corpus() {
            guard let language = ScriptLanguage.detect(path: file.path, bytes: file.bytes)
            else { continue }

            for transform in registry.transforms {
                let input = TransformInput(
                    path: file.path,
                    bytes: file.bytes,
                    language: language,
                    facts: facts
                )
                guard transform.appliesWhen(input) else { continue }
                guard let output = try? runner.run(transform, on: input),
                      !output.changes.isEmpty
                else { continue }
                verified += 1

                var rebuilt: [UInt8] = []
                var cursor = 0
                for change in output.changes.sorted(by: { $0.range.lowerBound < $1.range.lowerBound }) {
                    XCTAssertGreaterThanOrEqual(
                        change.range.lowerBound,
                        cursor,
                        "\(file.path): \(transform.id) reported overlapping spans"
                    )
                    rebuilt += file.bytes[cursor..<change.range.lowerBound]
                    XCTAssertEqual(
                        String(decoding: file.bytes[change.range], as: UTF8.self),
                        change.before,
                        "\(file.path): \(transform.id) reported a `before` that is not at \(change.range)"
                    )
                    rebuilt += Array(change.after.utf8)
                    cursor = change.range.upperBound
                }
                rebuilt += file.bytes[cursor...]

                XCTAssertEqual(
                    rebuilt,
                    output.bytes,
                    "\(file.path): \(transform.id) changed bytes outside its reported spans"
                )
            }
        }

        XCTAssertGreaterThan(verified, 0, "no rewrite to verify")
    }
}
