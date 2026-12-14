import XCTest
import EngineManifest
@testable import EngineCore

/// The project patch, in isolation from every tool.
///
/// Two formats, two reasons. Xcode 26 and later write `project.xcproj` (JSON with
/// trailing commas); earlier Xcodes write `project.pbxproj`. A converted app is
/// built on whichever the user has, so both are patched, and both are checked
/// against a fixture that looks like the real output.
final class XcodeProjectTests: XCTestCase {
    private func makeProject(_ files: [String: String], name: String = "Demo.xcodeproj") throws -> URL {
        let root = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("vibeduck-project-\(UUID().uuidString)")
        let project = root.appendingPathComponent(name, isDirectory: true)
        try FileManager.default.createDirectory(at: project, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: root) }
        for (file, contents) in files {
            try contents.write(
                to: project.appendingPathComponent(file),
                atomically: true,
                encoding: .utf8
            )
        }
        return project
    }

    private static let identifiers = XcodeProject.Identifiers(
        app: "com.example.demo",
        appex: "com.example.demo.appex"
    )

    // MARK: - Versions

    /// `CFBundleShortVersionString` is shown to the user and documented as
    /// `x.y.z`; `CFBundleVersion` keeps the fourth component so `1.0.0.4` still
    /// looks newer than `1.0.0.3`.
    func testVersionIsSplitIntoMarketingAndBuild() {
        let cases: [(String, String, String)] = [
            ("1.2.3", "1.2.3", "1.2.3"),
            ("1.0", "1.0", "1.0"),
            ("2.1.0.4", "2.1.0", "2.1.0.4"),
            ("1.0.0-beta", "1.0.0", "1.0.0"),
            ("0.9.12.1.7", "0.9.12", "0.9.12.1"),
        ]
        for (raw, marketing, build) in cases {
            let version = XcodeProject.Version(manifestVersion: raw)
            XCTAssertEqual(version.marketing, marketing, raw)
            XCTAssertEqual(version.build, build, raw)
        }
    }

    /// A version with no digits at all cannot be written into a project, and
    /// failing the build over it would be worse than building.
    func testVersionWithoutDigitsFallsBack() {
        let version = XcodeProject.Version(manifestVersion: "beta")
        XCTAssertEqual(version.marketing, "1.0")
        XCTAssertEqual(version.build, "1")
    }

    // MARK: - JSON project

    func testJSONProjectGetsTheRequestedIDsAndVersion() throws {
        let project = try makeProject([
            "project.xcproj": ScriptedToolchain.projectText(
                appName: "Demo",
                appBundleID: "com.agentduck.Demo",
                appexBundleID: "com.example.demo.Extension"
            )
        ])

        try XcodeProject.patch(
            project: project,
            identifiers: Self.identifiers,
            version: XcodeProject.Version(manifestVersion: "2.1.0.4")
        )

        let text = try String(
            contentsOf: project.appendingPathComponent("project.xcproj"),
            encoding: .utf8
        )
        let document = try JSONC.parse(text)
        let targets = try XCTUnwrap(document["targets"]?.arrayValue)
        XCTAssertEqual(targets.count, 2)
        XCTAssertEqual(
            targets[0]["build-settings"]?["PRODUCT_BUNDLE_IDENTIFIER"]?.stringValue,
            "com.example.demo"
        )
        XCTAssertEqual(
            targets[1]["build-settings"]?["PRODUCT_BUNDLE_IDENTIFIER"]?.stringValue,
            "com.example.demo.appex"
        )
        for target in targets {
            XCTAssertEqual(
                target["build-settings"]?["MARKETING_VERSION"]?.stringValue,
                "2.1.0"
            )
            XCTAssertEqual(
                target["build-settings"]?["CURRENT_PROJECT_VERSION"]?.stringValue,
                "2.1.0.4"
            )
        }
    }

    /// The patch rewrites three values per target and nothing else: a packager
    /// update that adds a setting must not lose it.
    func testJSONProjectKeepsEverythingItDoesNotOwn() throws {
        let project = try makeProject([
            "project.xcproj": ScriptedToolchain.projectText(
                appName: "Demo",
                appBundleID: "com.agentduck.Demo",
                appexBundleID: "com.agentduck.demo.Extension"
            )
        ])

        try XcodeProject.patch(
            project: project,
            identifiers: Self.identifiers,
            version: XcodeProject.Version(manifestVersion: "1.0")
        )

        let text = try String(
            contentsOf: project.appendingPathComponent("project.xcproj"),
            encoding: .utf8
        )
        let document = try JSONC.parse(text)
        XCTAssertEqual(document["default-configuration"]?.stringValue, "Release")
        let targets = try XCTUnwrap(document["targets"]?.arrayValue)
        XCTAssertEqual(
            targets[0]["build-settings"]?["ENABLE_APP_SANDBOX"]?.stringValue,
            "YES"
        )
        XCTAssertEqual(
            targets[1]["build-settings"]?["SKIP_INSTALL"]?.stringValue,
            "YES"
        )
        XCTAssertEqual(targets[0]["name"]?.stringValue, "Demo")
    }

    /// The file is written as strict JSON, so a plain parser reads it: the
    /// trailing-comma dialect Xcode accepts is not something to preserve.
    func testPatchedJSONIsStrictJSON() throws {
        let project = try makeProject([
            "project.xcproj": ScriptedToolchain.projectText(
                appName: "Demo",
                appBundleID: "com.agentduck.Demo",
                appexBundleID: "com.agentduck.demo.Extension"
            )
        ])

        try XcodeProject.patch(
            project: project,
            identifiers: Self.identifiers,
            version: XcodeProject.Version(manifestVersion: "1.0")
        )

        let data = try Data(contentsOf: project.appendingPathComponent("project.xcproj"))
        XCTAssertNoThrow(try JSONSerialization.jsonObject(with: data))
    }

    // MARK: - Legacy project

    private static let pbxproj = """
    // !$*UTF8*$!
    {
    \tobjects = {
    \t\tAA0000000000000000000001 /* Debug */ = {
    \t\t\tisa = XCBuildConfiguration;
    \t\t\tbuildSettings = {
    \t\t\t\tCODE_SIGN_STYLE = Automatic;
    \t\t\t\tCURRENT_PROJECT_VERSION = 1;
    \t\t\t\tMARKETING_VERSION = 1.0;
    \t\t\t\tPRODUCT_BUNDLE_IDENTIFIER = "com.agentduck.Demo";
    \t\t\t\tPRODUCT_NAME = "$(TARGET_NAME)";
    \t\t\t};
    \t\t\tname = Debug;
    \t\t};
    \t\tAA0000000000000000000002 /* Release */ = {
    \t\t\tisa = XCBuildConfiguration;
    \t\t\tbuildSettings = {
    \t\t\t\tCURRENT_PROJECT_VERSION = 1;
    \t\t\t\tMARKETING_VERSION = 1.0;
    \t\t\t\tPRODUCT_BUNDLE_IDENTIFIER = com.agentduck.demo.Extension;
    \t\t\t\tSKIP_INSTALL = YES;
    \t\t\t};
    \t\t\tname = Release;
    \t\t};
    \t};
    \trootObject = AA0000000000000000000000;
    }

    """

    func testLegacyProjectSplitsAppFromExtensionByItsSuffix() throws {
        let project = try makeProject(["project.pbxproj": Self.pbxproj])

        try XcodeProject.patch(
            project: project,
            identifiers: Self.identifiers,
            version: XcodeProject.Version(manifestVersion: "3.2.1")
        )

        let text = try String(
            contentsOf: project.appendingPathComponent("project.pbxproj"),
            encoding: .utf8
        )
        XCTAssertTrue(text.contains("PRODUCT_BUNDLE_IDENTIFIER = com.example.demo;"), text)
        XCTAssertTrue(text.contains("PRODUCT_BUNDLE_IDENTIFIER = com.example.demo.appex;"), text)
        XCTAssertFalse(text.contains("com.agentduck.Demo"), text)
        XCTAssertFalse(text.contains("com.agentduck.demo.Extension"), text)
        XCTAssertEqual(text.components(separatedBy: "MARKETING_VERSION = 3.2.1;").count - 1, 2)
        XCTAssertEqual(text.components(separatedBy: "CURRENT_PROJECT_VERSION = 3.2.1;").count - 1, 2)
        // Everything the patch does not own is byte-identical.
        XCTAssertTrue(text.contains("CODE_SIGN_STYLE = Automatic;"), text)
        XCTAssertTrue(text.contains("PRODUCT_NAME = \"$(TARGET_NAME)\";"), text)
        XCTAssertTrue(text.contains("SKIP_INSTALL = YES;"), text)
        XCTAssertTrue(text.hasSuffix("}\n"), text)
    }

    /// Patching twice must not flip the app id to the extension id: after the
    /// first pass the extension value already ends in the engine's suffix.
    func testLegacyPatchIsIdempotent() throws {
        let project = try makeProject(["project.pbxproj": Self.pbxproj])
        let version = XcodeProject.Version(manifestVersion: "1.0.0")

        try XcodeProject.patch(project: project, identifiers: Self.identifiers, version: version)
        let first = try String(
            contentsOf: project.appendingPathComponent("project.pbxproj"),
            encoding: .utf8
        )
        try XcodeProject.patch(project: project, identifiers: Self.identifiers, version: version)
        let second = try String(
            contentsOf: project.appendingPathComponent("project.pbxproj"),
            encoding: .utf8
        )

        XCTAssertEqual(first, second)
    }

    // MARK: - Failure modes

    func testMissingProjectFileIsReported() throws {
        let project = try makeProject(["README.txt": "not a project"])
        XCTAssertThrowsError(
            try XcodeProject.patch(
                project: project,
                identifiers: Self.identifiers,
                version: XcodeProject.Version(manifestVersion: "1.0")
            )
        ) { error in
            guard case XcodeProject.PatchError.notFound = error else {
                return XCTFail("expected notFound, got \(error)")
            }
        }
    }

    func testProjectWithNoTargetsIsRejected() throws {
        let project = try makeProject(["project.xcproj": "{\"targets\": []}"])
        XCTAssertThrowsError(
            try XcodeProject.patch(
                project: project,
                identifiers: Self.identifiers,
                version: XcodeProject.Version(manifestVersion: "1.0")
            )
        ) { error in
            guard case XcodeProject.PatchError.malformed = error else {
                return XCTFail("expected malformed, got \(error)")
            }
        }
    }

    /// The packager wraps its output in a folder named after the app, so an app
    /// whose name contains a dot ("Raindrop.io") puts the project at
    /// `<location>/Raindrop.io/Raindrop.io.xcodeproj`. The folder's
    /// pathExtension is "io", not empty — the search must descend into real
    /// directories, not extension-less names, or it never finds the project.
    func testProjectIsFoundInsideAnAppFolderWhoseNameContainsADot() throws {
        let root = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("vibeduck-project-\(UUID().uuidString)")
        let project = root.appendingPathComponent("Raindrop.io/Raindrop.io.xcodeproj", isDirectory: true)
        try FileManager.default.createDirectory(at: project, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: root) }

        XCTAssertEqual(
            XcodeProject.project(in: root)?.resolvingSymlinksInPath(),
            project.resolvingSymlinksInPath()
        )
    }

    /// The packager names the project after the app, so the stage has to find it
    /// by extension rather than by guessing the name.
    func testProjectIsFoundByExtension() throws {
        let project = try makeProject(["project.xcproj": "{}"], name: "Some Name.xcodeproj")
        let root = project.deletingLastPathComponent()

        // `/var` is a symlink to `/private/var` on macOS and `contentsOfDirectory`
        // resolves it, so both sides are compared with symlinks resolved.
        XCTAssertEqual(
            XcodeProject.project(in: root)?.resolvingSymlinksInPath(),
            project.resolvingSymlinksInPath()
        )
        XCTAssertNil(XcodeProject.project(in: root.appendingPathComponent("missing")))
    }
}
