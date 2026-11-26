import Foundation

/// Unpacks an archive that came from outside the app: a zip, or a .crx, which
/// is a zip behind a short header.
///
/// Every archive read goes through `extract`. The listing is checked before
/// anything is written (entry count, declared size, path shape). The archive
/// is unpacked into a new folder. Symlinks that point outside that folder are
/// removed and logged.
///
/// The declared size in a zip's central directory is written by whoever built
/// the archive, so it is a hint, not a guarantee: a 200 KB archive can declare
/// 1 KB and unpack to 200 MB. Two layers cover that. A watchdog measures the
/// destination folder while `unzip` writes and stops the run once it passes the
/// limit, which bounds the peak on disk. `checkExtractedSize` then confirms the
/// final total, so a run that slipped past the watchdog still fails.
enum SafeUnzip {
    struct Limits: Equatable {
        var maxEntries: Int
        var maxUncompressedBytes: Int64

        static let standard = Limits(maxEntries: 20_000, maxUncompressedBytes: 500 * 1024 * 1024)
    }

    enum Failure: LocalizedError, Equatable {
        case unreadable
        case tooManyEntries
        case tooLarge
        case unsafeEntry
        case destinationNotEmpty
        case extractionFailed
        /// The archive's file list was longer than the capture cap holds, so the
        /// pre-checks no longer see every entry and refusing it is the only safe answer.
        case listingTooLong

        var errorDescription: String? {
            switch self {
            case .unreadable:
                return String(localized: "The archive can't be read.")
            case .tooManyEntries:
                return String(localized: "The archive has more than 20,000 files.")
            case .tooLarge:
                return String(localized: "The archive would unpack to more than 500 MB.")
            case .unsafeEntry:
                return String(localized: "The archive has a file path that leaves its folder.")
            case .destinationNotEmpty:
                return String(localized: "The folder to unpack into isn't empty.")
            case .extractionFailed:
                return String(localized: "The archive couldn't be unpacked.")
            case .listingTooLong:
                return String(localized: "The archive's file list is too long to check, so it wasn't unpacked.")
            }
        }
    }

    /// Unpacks `archive` into `destination`, which is created when missing and
    /// must otherwise be an empty folder. Returns the relative paths of the
    /// symlinks removed for pointing outside the folder. On failure the
    /// destination is removed, so nothing partial is left behind.
    @discardableResult
    static func extract(_ archive: URL, to destination: URL) throws -> [String] {
        try extract(archive, to: destination, limits: .standard)
    }

    @discardableResult
    static func extract(_ archive: URL, to destination: URL, limits: Limits) throws -> [String] {
        try checkListing(of: archive, limits: limits)
        try prepareDestination(destination)
        do {
            try unzip(archive, into: destination, limit: limits.maxUncompressedBytes)
            let removed = try removeEscapingSymlinks(in: destination)
            try checkExtractedSize(of: destination, limit: limits.maxUncompressedBytes)
            return removed
        } catch {
            try? FileManager.default.removeItem(at: destination)
            throw error
        }
    }

    // MARK: - Listing

    private static func checkListing(of archive: URL, limits: Limits) throws {
        let names = try run("/usr/bin/zipinfo", ["-1", archive.path],
                            timeout: listingTimeout, failure: .unreadable)
        guard names.status <= 1 else { throw Failure.unreadable }
        let entries = names.stdout.split(separator: "\n")
        if let failure = listingFailure(entries: entries, truncated: names.truncated, limits: limits) {
            throw failure
        }

        let totals = try run("/usr/bin/zipinfo", ["-t", archive.path],
                             timeout: listingTimeout, failure: .unreadable)
        guard totals.status <= 1, let declared = declaredUncompressedBytes(in: totals.stdout) else {
            throw Failure.unreadable
        }
        guard declared <= limits.maxUncompressedBytes else { throw Failure.tooLarge }
    }

    /// The checks on the archive's own file list, before anything is written: the
    /// entry count and the path shape. A list the capture cap had to cut short is
    /// refused, because a count or a path it no longer shows would pass unnoticed.
    static func listingFailure(entries: [Substring], truncated: Bool, limits: Limits) -> Failure? {
        guard !truncated else { return .listingTooLong }
        guard entries.count <= limits.maxEntries else { return .tooManyEntries }
        guard !entries.contains(where: isUnsafeEntryName) else { return .unsafeEntry }
        return nil
    }

    /// Absolute paths and `..` components are refused outright. Unpacking
    /// would strip them, but a crafted name means the archive was built to
    /// escape, so the whole archive is rejected.
    static func isUnsafeEntryName(_ name: Substring) -> Bool {
        if name.hasPrefix("/") { return true }
        return name.split(separator: "/", omittingEmptySubsequences: false).contains("..")
    }

    /// The total from `zipinfo -t`, e.g. "8 files, 61 bytes uncompressed, ...".
    static func declaredUncompressedBytes(in totals: String) -> Int64? {
        for part in totals.components(separatedBy: ",") where part.contains("uncompressed") {
            let digits = part.trimmingCharacters(in: .whitespaces).prefix { $0.isNumber }
            return Int64(digits)
        }
        return nil
    }

    // MARK: - Extraction

    private static func prepareDestination(_ destination: URL) throws {
        let fm = FileManager.default
        guard fm.fileExists(atPath: destination.path) else {
            try fm.createDirectory(at: destination, withIntermediateDirectories: true)
            return
        }
        guard let contents = try? fm.contentsOfDirectory(atPath: destination.path), contents.isEmpty else {
            throw Failure.destinationNotEmpty
        }
    }

    /// Runs unzip under a size watchdog. Status 1 is a warning, which a .crx
    /// header causes. Status 2 is accepted only when the captured complaint
    /// stream is complete and every complaint is a symlink unzip refused, since
    /// it refuses links that point outside the folder. Any other complaint —
    /// or a complaint stream the capture cap cut short — is a failed extraction.
    ///
    /// The watchdog is what makes the declared size irrelevant: it measures the
    /// destination folder every `sizeCheckInterval` and cancels the run once the
    /// total passes `limit` plus `sizeSlack`. `unzip` dies on the SIGTERM that
    /// cancel sends, so the overshoot stays inside the slack.
    private static func unzip(_ archive: URL, into destination: URL, limit: Int64) throws {
        let box = UnzipOutcome()
        let done = DispatchSemaphore(value: 0)
        let run: ProcessRun
        do {
            run = try ProcessSupervisor.shared.start(
                URL(fileURLWithPath: "/usr/bin/unzip"),
                args: ["-o", "-qq", archive.path, "-d", destination.path],
                timeout: extractionTimeout
            ) { result in
                box.finish(result)
                done.signal()
            }
        } catch {
            throw Failure.extractionFailed
        }

        let budget = limit + sizeSlack
        let watchdog = Thread {
            while !box.isFinished {
                Thread.sleep(forTimeInterval: sizeCheckInterval)
                guard !box.isFinished else { return }
                guard directorySize(of: destination, cap: budget) > budget else { continue }
                box.markExceeded()
                run.cancel()
                return
            }
        }
        watchdog.start()

        done.wait()

        guard let result = box.result else { throw Failure.extractionFailed }
        if box.exceeded { throw Failure.tooLarge }
        switch result.exitCode {
        case 0, 1:
            return
        case 2 where toleratedExit2(stderrText: result.stderrText, truncated: result.truncated):
            let refused = result.stderrText.split(separator: "\n")
                .filter { $0.hasPrefix("symlink error:") }.count
            if refused > 0 {
                NSLog("SafeUnzip: unzip refused %d symbolic links that point outside the archive.", refused)
            }
            return
        default:
            throw Failure.extractionFailed
        }
    }

    /// Status 2 is accepted only when the capture is complete and every complaint
    /// is one unzip tolerates. A complaint stream the capture cap cut short is not
    /// a complete list, so no exit status can be read as "only tolerated
    /// complaints" — a real error in the dropped middle would wave the run through.
    static func toleratedExit2(stderrText: String, truncated: Bool) -> Bool {
        guard !truncated else { return false }
        return stderrText.split(separator: "\n", omittingEmptySubsequences: false)
            .map(String.init).allSatisfy(isToleratedUnzipComplaint)
    }

    private static func isToleratedUnzipComplaint(_ line: String) -> Bool {
        let text = line.trimmingCharacters(in: .whitespaces)
        return text.isEmpty
            || text.hasPrefix("symlink error:")
            || text.hasPrefix("warning [")
            || text == "(attempting to process anyway)"
    }

    // MARK: - Post-extraction checks

    /// Removes every symlink under `root` whose target, once links are
    /// resolved, lies outside `root`. Returns the relative paths removed and
    /// logs each one. Links are never followed while walking.
    static func removeEscapingSymlinks(in root: URL) throws -> [String] {
        let fm = FileManager.default
        let rootPath = root.standardizedFileURL.path
        let resolvedRoot = root.resolvingSymlinksInPath().standardizedFileURL.path
        guard let walker = fm.enumerator(at: root, includingPropertiesForKeys: [.isSymbolicLinkKey]) else {
            return []
        }
        var removed: [String] = []
        for case let url as URL in walker {
            guard try url.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink == true else { continue }
            let target = url.resolvingSymlinksInPath().standardizedFileURL.path
            guard target != resolvedRoot, !target.hasPrefix(resolvedRoot + "/") else { continue }
            let relative = String(url.standardizedFileURL.path.dropFirst(rootPath.count + 1))
            try fm.removeItem(at: url)
            NSLog("SafeUnzip: removed a symbolic link that points outside the archive: %@", relative)
            removed.append(relative)
        }
        return removed
    }

    /// Sums the regular files under `root` and fails once they pass `limit`.
    private static func checkExtractedSize(of root: URL, limit: Int64) throws {
        guard directorySize(of: root, cap: limit) <= limit else { throw Failure.tooLarge }
    }

    /// Sums the regular files under `root`, stopping as soon as the total passes
    /// `cap`. The result is exact only when it is at or below `cap`, which is all
    /// both callers need: one compares against the limit, the other only asks
    /// whether the folder has grown past the budget.
    private static func directorySize(of root: URL, cap: Int64) -> Int64 {
        guard let walker = FileManager.default.enumerator(
            at: root, includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey]) else { return 0 }
        var total: Int64 = 0
        for case let url as URL in walker {
            guard let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]),
                  values.isRegularFile == true else { continue }
            total += Int64(values.fileSize ?? 0)
            if total > cap { return total }
        }
        return total
    }

    // MARK: - Process

    /// What the watchdog and the completion handler share. The completion runs
    /// on the supervisor queue and the watchdog on its own thread, so both
    /// fields are behind a lock.
    private final class UnzipOutcome: @unchecked Sendable {
        private let lock = NSLock()
        private var stored: ProcessResult?
        private var passedBudget = false

        var result: ProcessResult? {
            lock.lock(); defer { lock.unlock() }
            return stored
        }

        var isFinished: Bool {
            lock.lock(); defer { lock.unlock() }
            return stored != nil
        }

        var exceeded: Bool {
            lock.lock(); defer { lock.unlock() }
            return passedBudget
        }

        func finish(_ result: ProcessResult) {
            lock.lock(); defer { lock.unlock() }
            stored = result
        }

        func markExceeded() {
            lock.lock(); defer { lock.unlock() }
            passedBudget = true
        }
    }

    private struct ToolResult {
        let status: Int32
        let stdout: String
        /// One entry per line of stderr.
        let stderr: [String]
        /// True when the supervisor's capture cap dropped bytes from the output.
        let truncated: Bool
    }

    /// Seconds a listing may take. Listing reads only the archive's directory.
    private static let listingTimeout: TimeInterval = 30
    /// Seconds an unpack may take. The size limit keeps a normal archive well inside this.
    private static let extractionTimeout: TimeInterval = 300
    /// How often the watchdog measures the destination folder while unzip writes.
    private static let sizeCheckInterval: TimeInterval = 0.25
    /// How far past the limit the folder may grow before the watchdog stops the
    /// run. The watchdog measures on a timer, so it cannot stop the write at the
    /// exact byte: the real bound is this slack plus whatever `unzip` writes in
    /// one `sizeCheckInterval`, which is tens of megabytes for a fast archive and
    /// still far below the hundreds of megabytes a bomb would otherwise reach.
    private static let sizeSlack: Int64 = 16 * 1024 * 1024

    /// Runs a tool to completion through the process supervisor, which drains
    /// both pipes, so a tool that writes a lot to stderr cannot stall the read.
    /// A tool that cannot start, or that runs past `timeout`, fails with `failure`.
    private static func run(_ tool: String, _ arguments: [String],
                            timeout: TimeInterval, failure: Failure) throws -> ToolResult {
        let result: ProcessResult
        do {
            result = try ProcessSupervisor.shared.runSync(URL(fileURLWithPath: tool),
                                                          args: arguments,
                                                          timeout: timeout)
        } catch {
            throw failure
        }
        return ToolResult(
            status: result.exitCode,
            stdout: result.stdoutText,
            stderr: result.stderrText.split(separator: "\n", omittingEmptySubsequences: false).map(String.init),
            truncated: result.truncated)
    }
}
