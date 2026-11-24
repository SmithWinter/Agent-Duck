import Foundation

/// One run of an external tool.
public struct ToolResult: Sendable, Equatable {
    public var exitCode: Int32
    public var stdout: String
    public var stderr: String

    public init(exitCode: Int32, stdout: String, stderr: String) {
        self.exitCode = exitCode
        self.stdout = stdout
        self.stderr = stderr
    }
}

/// How the engine runs an external tool: `(tool, arguments, working directory,
/// environment)`. Injected everywhere so a test can substitute a fake and never
/// spawn a real `xcodebuild` (ADR 0003 keeps the process boundary; the launcher
/// is the seam that makes it testable).
///
/// `@Sendable` because the production launcher is a `static let`: without it the
/// shared closure could capture mutable state, and the compiler refuses the
/// declaration.
public typealias ToolLauncher = @Sendable (String, [String], URL?, [String: String]) throws -> ToolResult

/// Absolute paths of the Apple tools the emit stage drives. They all live in
/// `/usr/bin`, which is on the safe PATH, so pinning PATH is also what lets
/// their own children (`xcrun` spawning the packager, `xcodebuild` spawning
/// the compiler) resolve correctly.
public enum SystemTool: Sendable {
    public static let xcrun = "/usr/bin/xcrun"
    public static let xcodebuild = "/usr/bin/xcodebuild"
    public static let codesign = "/usr/bin/codesign"
    public static let security = "/usr/bin/security"
}

/// Runs external tools through `Process` with a pinned PATH.
///
/// The engine builds and signs with the user's own certificates by shelling out
/// to Apple's tools, so the environment those tools see is part of the security
/// boundary, not a convenience: `PATH` is always exactly `safePATH`. Nothing
/// from the caller's shell — a login-script-injected directory, a Homebrew
/// shim — can shadow `xcodebuild` or `codesign`. The app already cleans PATH
/// before spawning the engine (`Sources/CLIRunner.swift:469-481`); the engine
/// re-pins it for every child because it cannot trust what it inherited.
/// See `docs/architecture/overview.md` §3.
public enum Subprocess {
    /// The only PATH value the engine ever passes to a child process.
    public static let safePATH = "/usr/bin:/bin:/usr/sbin:/sbin"

    /// The engine's own environment with PATH pinned to `safePATH`. Everything
    /// else (HOME, TMPDIR, …) is inherited so `xcodebuild` still works.
    public static func safeEnvironment() -> [String: String] {
        var environment = ProcessInfo.processInfo.environment
        environment["PATH"] = safePATH
        return environment
    }

    /// The production launcher: a real `Process`.
    public static let system: ToolLauncher = { tool, arguments, directory, environment in
        let process = Process()
        process.executableURL = URL(fileURLWithPath: tool)
        process.arguments = arguments
        if let directory { process.currentDirectoryURL = directory }
        process.environment = environment

        let stdoutPipe = Pipe()
        let stderrPipe = Pipe()
        process.standardOutput = stdoutPipe
        process.standardError = stderrPipe

        try process.run()

        // Drain both pipes on background queues before waiting. Reading only
        // after `waitUntilExit` would deadlock a chatty `xcodebuild` once the
        // 64 KB pipe buffer fills.
        //
        // The two read blocks run at once and each writes its own channel, so the
        // buffers live behind a lock instead of being captured `var`s.
        let drained = DispatchGroup()
        let buffer = OutputBuffer()
        drained.enter()
        DispatchQueue.global().async {
            buffer.setStandard(stdoutPipe.fileHandleForReading.readDataToEndOfFile())
            drained.leave()
        }
        drained.enter()
        DispatchQueue.global().async {
            buffer.setError(stderrPipe.fileHandleForReading.readDataToEndOfFile())
            drained.leave()
        }
        process.waitUntilExit()
        drained.wait()

        return ToolResult(
            exitCode: process.terminationStatus,
            stdout: String(decoding: buffer.standard, as: UTF8.self),
            stderr: String(decoding: buffer.error, as: UTF8.self)
        )
    }

    /// Runs `tool` with `arguments`, pinning PATH to `safePATH` unless a whole
    /// environment is supplied explicitly.
    public static func run(
        _ tool: String,
        _ arguments: [String],
        in directory: URL? = nil,
        environment: [String: String]? = nil,
        launcher: ToolLauncher = system
    ) throws -> ToolResult {
        try launcher(tool, arguments, directory, environment ?? safeEnvironment())
    }
}

/// Collects the two channels of one child process from two threads.
private final class OutputBuffer: @unchecked Sendable {
    private let lock = NSLock()
    private var standardData = Data()
    private var errorData = Data()

    func setStandard(_ data: Data) {
        lock.lock()
        standardData = data
        lock.unlock()
    }

    func setError(_ data: Data) {
        lock.lock()
        errorData = data
        lock.unlock()
    }

    var standard: Data {
        lock.lock()
        defer { lock.unlock() }
        return standardData
    }

    var error: Data {
        lock.lock()
        defer { lock.unlock() }
        return errorData
    }
}
