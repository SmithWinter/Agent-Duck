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

    /// When the drain cap wins (a grandchild holds the pipes past the kill), the
    /// output captured BEFORE the deadline must survive — a wedged tool at its
    /// timeout is exactly when the log matters, and the failure card says "copy
    /// the log".
    func testTimeoutKeepsTheOutputCapturedBeforeTheDeadline() throws {
        let result = try Subprocess.run(
            "/bin/sh", ["-c", "echo before-the-hang; sleep 30 & wait"], timeout: 1)
        XCTAssertTrue(result.stderr.contains("timed out after 1s"), result.stderr)
        XCTAssertTrue(result.stdout.contains("before-the-hang"),
                      "partial output must survive the drain cap: \(result.stdout)")
    }

    /// The child must not inherit the engine's fd table: POSIX_SPAWN_CLOEXEC_DEFAULT
    /// keeps every fd except the ones the file actions hand over out of the child.
    func testChildDoesNotInheritTheParentsOtherFileDescriptors() throws {
        let sentinel = FileManager.default.temporaryDirectory
            .appendingPathComponent("vibeduck-cloexec-sentinel-\(UUID().uuidString)")
        FileManager.default.createFile(atPath: sentinel.path, contents: nil)
        defer { try? FileManager.default.removeItem(at: sentinel) }
        let handle = try FileHandle(forReadingFrom: sentinel)
        defer { try? handle.close() }

        // `[ -e /dev/fd/N ]` is a shell builtin: it stats the fd without opening
        // any new one (unlike `ls /dev/fd`, which opens the directory itself).
        let result = try Subprocess.run(
            "/bin/sh",
            ["-c", "for fd in 0 1 2 3 4 5 6 7 8 9 10; do [ -e \"/dev/fd/$fd\" ] && echo \"$fd\"; done; exit 0"],
            timeout: 10)
        XCTAssertEqual(result.exitCode, 0, result.stderr)
        let open = result.stdout.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
        XCTAssertFalse(open.contains("\(handle.fileDescriptor)"),
                       "the parent's fd \(handle.fileDescriptor) leaked into the child: \(open)")
        // The handed-over pipes still work.
        XCTAssertTrue(["0", "1", "2"].allSatisfy { open.contains($0) }, "\(open)")
    }

    /// The forwarding guard's split, pinned purely: a live run is a full
    /// `signalGroup` target, a reaped one is group-only — its bare pid may
    /// already be recycled to a stranger.
    func testForwardingTargetsSplitsLiveFromReaped() {
        let targets = Subprocess.forwardingTargets([
            (pid: 100, reaped: false),
            (pid: 200, reaped: true),
            (pid: 300, reaped: false),
        ])
        XCTAssertEqual(targets.live, [100, 300])
        XCTAssertEqual(targets.reapedGroups, [200])
    }

    /// During the drain gap after a child is reaped (a grandchild still holds
    /// the pipes), the run is still registered but flagged reaped — exactly the
    /// state the forwarding handler consults so it never signals the bare pid of
    /// a possibly recycled process.
    func testAReapedRunStaysRegisteredAndFlaggedDuringTheDrainGap() throws {
        var sawLive = false
        var sawReaped = false
        let done = DispatchGroup()
        done.enter()
        DispatchQueue.global().async {
            defer { done.leave() }
            // The shell lives ~0.3s (so the live state is observable), then exits
            // while the backgrounded sleep keeps the pipe write ends: the drain
            // waits out its cap after the reap.
            _ = try? Subprocess.run("/bin/sh", ["-c", "sleep 30 & sleep 0.3; exit 0"])
        }
        let deadline = Date().addingTimeInterval(6)
        while Date() < deadline, !sawReaped {
            for run in Subprocess.inFlightRuns() {
                if run.reaped { sawReaped = true } else { sawLive = true }
            }
            Thread.sleep(forTimeInterval: 0.02)
        }
        done.wait()
        XCTAssertTrue(sawLive, "the run must be visible as live before the reap")
        XCTAssertTrue(sawReaped, "the reaped-but-still-registered window must be observable")
        XCTAssertTrue(Subprocess.inFlightRuns().isEmpty, "the entry is gone once the run returns")
    }
}
