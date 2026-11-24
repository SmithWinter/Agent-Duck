@testable import EngineCore
import EngineQuirks
import XCTest

/// The quirk loop's own test: every record in the registry has a fixture on
/// disk, and every fixture still produces what the record claims.
///
/// Spec: `docs/architecture/migration.md` §10 — "Test registry chạy **mọi**
/// fixture trong thư mục. Thêm bản ghi là thêm case, không thêm code test."
/// This file is that test, and it is the only one: adding a quirk means adding a
/// directory under `Engine/Tests/Fixtures/transforms/`, not editing this file.
final class QuirkFixtureTests: XCTestCase {
    private var root: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent() // EngineCLITests
            .deletingLastPathComponent() // Tests
            .deletingLastPathComponent() // Engine
            .deletingLastPathComponent() // repo root
    }

    /// A record whose fixture is missing is a record nobody can re-check, which
    /// is the same as no record at all.
    func testEveryQuirkRecordHasAFixtureOnDisk() {
        for quirk in Quirks.all {
            let directory = root.appendingPathComponent(quirk.testFixture)
            for name in ["before.js", "after.js"] {
                XCTAssertTrue(
                    FileManager.default.fileExists(
                        atPath: directory.appendingPathComponent(name).path
                    ),
                    "\(quirk.id): no \(name) at \(quirk.testFixture)"
                )
            }
        }
    }

    /// The fixture is the record's proof. If a transform changes and the fixture
    /// does not, this goes red — which is the point.
    func testEveryFixtureProducesWhatItsRecordClaims() throws {
        let registry = try TransformRegistry.standard()
        let runner = TransformRunner()

        for quirk in Quirks.all {
            let directory = root.appendingPathComponent(quirk.testFixture)
            let before = [UInt8](try Data(contentsOf: directory.appendingPathComponent("before.js")))
            let after = try String(
                contentsOf: directory.appendingPathComponent("after.js"),
                encoding: .utf8
            )

            guard let transform = registry.transform(TransformID(quirk.transform)) else {
                XCTFail("\(quirk.id): no transform named \(quirk.transform)")
                continue
            }

            let input = TransformInput(
                path: "before.js",
                bytes: before,
                language: ScriptLanguage.detect(path: "before.js", bytes: before) ?? .javascript,
                facts: try facts(in: directory)
            )
            XCTAssertTrue(
                transform.appliesWhen(input),
                "\(quirk.id): the fixture does not trigger its own transform"
            )

            let output = try runner.run(transform, on: input)
            XCTAssertEqual(
                String(decoding: output.bytes, as: UTF8.self),
                after,
                "\(quirk.id): the fixture no longer produces what the record claims"
            )
        }
    }

    /// Every record names a transform that exists, and every transform has a
    /// record. A transform with no record cannot report honestly, because its
    /// `quirk` and `budgetBytes` both come from the record.
    func testRecordsAndTransformsAreOneToOne() throws {
        let registry = try TransformRegistry.standard()
        let registered = Set(registry.transforms.map(\.id.rawValue))
        let recorded = Set(Quirks.all.map(\.transform))

        XCTAssertEqual(registered, recorded, "a transform and a record disagree")
        XCTAssertEqual(
            Quirks.all.count,
            Set(Quirks.all.map(\.id)).count,
            "two records share an id"
        )
    }

    /// `facts.json` is optional: most quirks do not care about the manifest.
    private func facts(in directory: URL) throws -> ManifestFacts {
        let url = directory.appendingPathComponent("facts.json")
        guard let data = try? Data(contentsOf: url) else { return ManifestFacts() }
        let decoded = try JSONDecoder().decode(FixtureFacts.self, from: data)
        return ManifestFacts(
            contentScripts: decoded.contentScripts.map {
                ManifestFacts.ContentScriptEntry(
                    path: $0,
                    world: "ISOLATED",
                    matches: ["<all_urls>"]
                )
            }
        )
    }

    private struct FixtureFacts: Decodable {
        let contentScripts: [String]
    }
}
