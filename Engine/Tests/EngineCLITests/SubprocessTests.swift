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

    /// The child must lead its own process group (armed at spawn via
    /// POSIX_SPAWN_SETPGROUP) — otherwise the watchdog's group kill cannot
    /// reach grandchildren. `$$` is the shell's pid and, as group leader,
    /// also its pgid.
    func testChildLeadsItsOwnProcessGroup() throws {
        let result = try Subprocess.run("/bin/sh", ["-c", "echo $$; ps -o pgid= -p $$"], timeout: 10)
        let lines = result.stdout.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
        XCTAssertEqual(lines.count, 2, result.stdout)
        XCTAssertEqual(lines[0], lines[1], "pgid must equal the child's own pid: \(result.stdout)")
        XCTAssertNotEqual(Int(lines[0]), Int(getpgid(0)), "the child must not share this process's group")
    }

    /// The watchdog's group kill must reap a grandchild too: the shell's
    /// `sleep 30 &` survives only if the kill missed the group. The shell
    /// writes its pgid out first so the test can probe the group afterwards.
    func testTimeoutKillsTheWholeGroupNotJustTheChild() throws {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("vibeduck-subprocess-test-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let pgidPath = dir.appendingPathComponent("pgid").path

        let result = try Subprocess.run(
            "/bin/sh", ["-c", "echo $$ > \(pgidPath); sleep 30 & wait"], timeout: 1)
        XCTAssertTrue(result.stderr.contains("timed out after 1s"), result.stderr)

        let pgid = Int(try String(contentsOfFile: pgidPath, encoding: .utf8)
            .trimmingCharacters(in: .whitespacesAndNewlines))!
        // Give the SIGTERM/SIGKILL a moment to land, then the group must be gone.
        Thread.sleep(forTimeInterval: 1)
        XCTAssertNotEqual(kill(pid_t(-pgid), 0), 0,
                          "process group \(pgid) still has members after the timeout kill")
    }
}
