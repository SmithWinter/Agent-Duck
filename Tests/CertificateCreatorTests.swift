import XCTest
@testable import Vibeduck

/// The certificate probe: the dummy project it writes, the xcodebuild
/// invocation, and the outcome mapping. `runner` and `teams` are injected, so
/// no test launches xcodebuild or reads the real keychain.
final class CertificateCreatorTests: XCTestCase {
    private typealias Team = SigningAccount.Team

    private var root: URL!

    override func setUpWithError() throws {
        root = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("vibeduck-cert-creator-tests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: root)
    }

    private func result(exitCode: Int32, output: String) -> ProcessResult {
        ProcessResult(outcome: .exited,
                      exitCode: exitCode,
                      stdout: Data(),
                      stderr: Data(),
                      output: Data(output.utf8),
                      truncated: false)
    }

    // MARK: - The invocation

    func testBuildArgumentsRunAnAutomaticSigningBuildOfTheProbeScheme() {
        let project = URL(fileURLWithPath: "/tmp/probe/CertProbe.xcodeproj")
        XCTAssertEqual(
            CertificateCreator.buildArguments(project: project),
            ["-project", "/tmp/probe/CertProbe.xcodeproj",
             "-scheme", "CertProbe",
             "-configuration", "Release",
             "CODE_SIGN_STYLE=Automatic",
             "-allowProvisioningUpdates",
             "build"]
        )
    }

    func testTheProbeProjectIsOneSourceFileAndOnePbxproj() throws {
        let files = CertificateCreator.projectFiles()
        XCTAssertEqual(Set(files.keys),
                       ["CertProbe.xcodeproj/project.pbxproj", "CertProbe/main.swift"])

        let pbxproj = files["CertProbe.xcodeproj/project.pbxproj"]!
        XCTAssertTrue(pbxproj.contains("productType = \"com.apple.product-type.application\""))
        XCTAssertTrue(pbxproj.contains("CODE_SIGN_STYLE = Automatic"))
        XCTAssertTrue(pbxproj.contains("SWIFT_VERSION = 5.0"))
        XCTAssertTrue(pbxproj.contains(CertificateCreator.bundleIdentifier))
        XCTAssertTrue(pbxproj.contains("rootObject = "))
    }

    func testWriteProjectCreatesTheFilesOnDisk() throws {
        let project = try CertificateCreator.writeProject(into: root)
        XCTAssertTrue(FileManager.default.fileExists(
            atPath: project.appendingPathComponent("project.pbxproj").path))
        XCTAssertTrue(FileManager.default.fileExists(
            atPath: root.appendingPathComponent("CertProbe/main.swift").path))
    }

    // MARK: - The tail

    func testTailKeepsTheLastNonEmptyLines() {
        let output = (1...30).map { "line \($0)" }.joined(separator: "\n") + "\n\n"
        let tail = CertificateCreator.tail(of: output, lines: 15)
        XCTAssertEqual(tail.split(separator: "\n").first, "line 16")
        XCTAssertEqual(tail.split(separator: "\n").last, "line 30")
        XCTAssertEqual(tail.split(separator: "\n").count, 15)
    }

    // MARK: - The outcome

    func testASuccessfulBuildWithAnIdentityInTheKeychainCreatesTheCertificate() {
        var ranWith: (exe: URL, args: [String], timeout: TimeInterval)?
        let outcome = CertificateCreator.createCertificate(
            runner: { exe, args, timeout in
                ranWith = (exe, args, timeout)
                return self.result(exitCode: 0, output: "** BUILD SUCCEEDED **")
            },
            teams: { [Team(id: "TEAMID", account: nil)] }
        )

        XCTAssertTrue(outcome.created)
        XCTAssertEqual(outcome.exitCode, 0)
        XCTAssertEqual(ranWith?.exe.path, CertificateCreator.xcodebuild)
        XCTAssertEqual(ranWith?.args.first, "-project")
        XCTAssertTrue(ranWith?.args.contains("CODE_SIGN_STYLE=Automatic") == true)
        XCTAssertEqual(ranWith?.timeout, CertificateCreator.buildTimeout)
    }

    /// xcodebuild signs the probe ad-hoc when it can't resolve a team and still
    /// exits 0, so the exit code alone must not count as created — only the
    /// keychain does.
    func testASuccessfulBuildWithoutAnIdentityIsNotCreated() {
        let outcome = CertificateCreator.createCertificate(
            runner: { _, _, _ in self.result(exitCode: 0, output: "** BUILD SUCCEEDED **") },
            teams: { [] }
        )
        XCTAssertFalse(outcome.created)
        XCTAssertEqual(outcome.exitCode, 0)
    }

    func testAFailedBuildReportsTheOutputTail() {
        let output = (1...30).map { "noise \($0)" }.joined(separator: "\n")
            + "\nerror: No signing certificate found\n"
        let outcome = CertificateCreator.createCertificate(
            runner: { _, _, _ in self.result(exitCode: 65, output: output) },
            teams: { [] }
        )
        XCTAssertFalse(outcome.created)
        XCTAssertEqual(outcome.exitCode, 65)
        XCTAssertTrue(outcome.outputTail.contains("No signing certificate found"))
        let lines = outcome.outputTail.split(separator: "\n")
        XCTAssertEqual(lines.count, 15)
        XCTAssertEqual(lines.first, "noise 17")
    }

    func testAnUnlaunchableXcodebuildReportsNilExit() {
        let outcome = CertificateCreator.createCertificate(
            runner: { _, _, _ in nil },
            teams: { [Team(id: "TEAMID", account: nil)] }
        )
        XCTAssertFalse(outcome.created)
        XCTAssertNil(outcome.exitCode)
    }

    /// The probe project lives in a temp folder that must not survive the run,
    /// whether the build succeeded or not.
    func testTheTempProjectFolderIsRemovedAfterwards() {
        var projectPath: String?
        _ = CertificateCreator.createCertificate(
            runner: { _, args, _ in
                projectPath = args[1]
                return self.result(exitCode: 0, output: "done")
            },
            teams: { [] }
        )
        let folder = URL(fileURLWithPath: projectPath!).deletingLastPathComponent()
        XCTAssertFalse(FileManager.default.fileExists(atPath: folder.path),
                       "the probe project must be cleaned up: \(folder.path)")
    }
}
