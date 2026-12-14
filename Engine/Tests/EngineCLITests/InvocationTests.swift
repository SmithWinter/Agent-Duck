import XCTest
@testable import EngineCLI

final class InvocationTests: XCTestCase {
    /// The exact argv from §9.
    func testParsesTheContractExample() throws {
        let invocation = try Invocation.parse([
            "/tmp/demo.zip",
            "--install",
            "--team", "auto",
            "--app-name", "Demo",
            "--bundle-id", "com.agentduck.demo",
            "--contract-version", "1",
        ])
        XCTAssertEqual(invocation.inputPath, "/tmp/demo.zip")
        XCTAssertTrue(invocation.install)
        XCTAssertEqual(invocation.team, "auto")
        XCTAssertEqual(invocation.appName, "Demo")
        XCTAssertEqual(invocation.bundleID, "com.agentduck.demo")
        XCTAssertEqual(invocation.contractVersion, 1)
        XCTAssertFalse(invocation.probe)
        XCTAssertFalse(invocation.help)
    }

    /// §2: no `--contract-version` means prose mode, and that is a valid parse.
    func testContractVersionIsOptional() throws {
        let invocation = try Invocation.parse(["/tmp/demo.zip"])
        XCTAssertNil(invocation.contractVersion)
    }

    /// `adhoc` is the only way to force an ad-hoc signature on a Mac that has
    /// identities, so it has to reach the packaging stage as nil — the value it
    /// already reads as ad-hoc.
    func testAdhocTeamKeywordBecomesNil() throws {
        XCTAssertNil(try Invocation.parse(["--team", "adhoc"]).team)
        XCTAssertNil(try Invocation.parse(["--team", "ADHOC"]).team)
    }

    /// An explicit team id is not a keyword: it must survive parsing untouched,
    /// or the packaging stage would sign with the wrong certificate.
    func testExplicitTeamPassesThrough() throws {
        XCTAssertEqual(try Invocation.parse(["--team", "CS3U3MX3Z4"]).team, "CS3U3MX3Z4")
    }

    func testProbeAndHelpNeedNoInput() throws {
        XCTAssertTrue(try Invocation.parse(["--probe"]).probe)
        XCTAssertTrue(try Invocation.parse(["--help"]).help)
        XCTAssertTrue(try Invocation.parse(["-h"]).help)
    }

    /// An unknown flag means the app and the engine are out of step. Dropping it
    /// would run a conversion the caller did not ask for.
    func testUnknownFlagIsAnError() {
        XCTAssertThrowsError(try Invocation.parse(["--nope"])) { error in
            XCTAssertEqual(error as? InvocationError, .unknownFlag("--nope"))
        }
    }

    func testMissingValueIsAnError() {
        XCTAssertThrowsError(try Invocation.parse(["--team"])) { error in
            XCTAssertEqual(error as? InvocationError, .missingValue("--team"))
        }
    }

    func testNonNumericContractVersionIsAnError() {
        XCTAssertThrowsError(try Invocation.parse(["--contract-version", "one"])) { error in
            XCTAssertEqual(
                error as? InvocationError,
                .invalidValue(flag: "--contract-version", value: "one")
            )
        }
    }

    func testTwoInputsIsAnError() {
        XCTAssertThrowsError(try Invocation.parse(["a.zip", "b.zip"])) { error in
            XCTAssertEqual(error as? InvocationError, .tooManyInputs)
        }
    }

    /// ADR-0007's flag. Left out, the engine keeps its own default — the template
    /// route — so "not given" has to stay distinguishable from "given as xcode",
    /// which still asks for the xcodebuild route by name.
    func testPackagingModeIsOptional() throws {
        XCTAssertNil(try Invocation.parse(["a.zip"]).packaging)
        XCTAssertEqual(try Invocation.parse(["a.zip", "--packaging", "template"]).packaging, .template)
        XCTAssertEqual(try Invocation.parse(["a.zip", "--packaging", "xcode"]).packaging, .xcode)
    }

    /// A mode the engine does not implement is refused at argv time: silently
    /// falling back would run a conversion the caller did not ask for.
    func testUnknownPackagingModeIsAnError() {
        XCTAssertThrowsError(try Invocation.parse(["--packaging", "rosetta"])) { error in
            XCTAssertEqual(
                error as? InvocationError,
                .invalidValue(flag: "--packaging", value: "rosetta")
            )
        }
    }

    func testHostTemplateTakesAPath() throws {
        XCTAssertEqual(
            try Invocation.parse(["a.zip", "--host-template", "/tmp/host-template"]).hostTemplate,
            "/tmp/host-template"
        )
        XCTAssertThrowsError(try Invocation.parse(["a.zip", "--host-template"])) { error in
            XCTAssertEqual(error as? InvocationError, .missingValue("--host-template"))
        }
    }
}
