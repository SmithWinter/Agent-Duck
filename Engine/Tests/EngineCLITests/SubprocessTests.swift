@testable import EngineCore
import XCTest

/// The watchdog half of `Subprocess`: a child that outlives its timeout is
/// killed and reported, and an ordinary child is untouched by one.
final class SubprocessTests: XCTestCase {
    func testTimeoutKillsAHungChild() throws {
        let start = Date()
        let result = try Subprocess.run("/bin/sleep", ["30"], timeout: 1)
        XCTAssertNotEqual(result.exitCode, 0)
        XCTAssertTrue(result.stderr.contains("timed out after 1s"), result.stderr)
        XCTAssertLessThan(Date().timeIntervalSince(start), 20)
    }

    func testFastChildFinishesWellWithinItsTimeout() throws {
        let result = try Subprocess.run("/bin/echo", ["ok"], timeout: 10)
        XCTAssertEqual(result.exitCode, 0)
        XCTAssertEqual(result.stdout.trimmingCharacters(in: .whitespacesAndNewlines), "ok")
        XCTAssertFalse(result.stderr.contains("timed out"))
    }

    func testNilTimeoutWaitsForTheChild() throws {
        let result = try Subprocess.run("/bin/sleep", ["1"])
        XCTAssertEqual(result.exitCode, 0)
    }

    /// A grandchild that inherits the pipe write ends must not hang the drain:
    /// after the direct child is killed, the pipes stay open until the grandchild
    /// exits, so without a group kill or a drain deadline the run blocks for the
    /// grandchild's whole lifetime.
    func testTimeoutDoesNotWaitForAGrandchildHoldingThePipes() throws {
        let start = Date()
        let result = try Subprocess.run("/bin/sh", ["-c", "sleep 30 & wait"], timeout: 1)
        XCTAssertNotEqual(result.exitCode, 0)
        XCTAssertTrue(result.stderr.contains("timed out after 1s"), result.stderr)
        XCTAssertLessThan(Date().timeIntervalSince(start), 15,
                          "the drain must not wait out the grandchild's 30s sleep")
    }

    func testPinnedPATHIsStillApplied() throws {
        let result = try Subprocess.run("/usr/bin/printenv", ["PATH"], timeout: 10)
        XCTAssertEqual(result.exitCode, 0)
        XCTAssertEqual(result.stdout.trimmingCharacters(in: .whitespacesAndNewlines), Subprocess.safePATH)
    }
}
