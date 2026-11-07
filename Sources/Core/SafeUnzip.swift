import Foundation

/// Unpacks an archive that came from outside the app: a zip, or a .crx, which
/// is a zip behind a short header.
///
/// Every archive read goes through `extract`. The listing is checked before
/// anything is written (entry count, declared size, path shape). The archive
/// is unpacked into a new folder. Symlinks that point outside that folder are
/// removed and logged. The size is measured again after unpacking, because
/// declared sizes can be wrong.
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
            try unzip(archive, into: destination)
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
        let names = try run("/usr/bin/zipinfo", ["-1", archive.path])
        guard names.status <= 1 else { throw Failure.unreadable }
        let entries = names.stdout.split(separator: "\n")
        guard entries.count <= limits.maxEntries else { throw Failure.tooManyEntries }
        guard !entries.contains(where: isUnsafeEntryName) else { throw Failure.unsafeEntry }

        let totals = try run("/usr/bin/zipinfo", ["-t", archive.path])
        guard totals.status <= 1, let declared = declaredUncompressedBytes(in: totals.stdout) else {
            throw Failure.unreadable
        }
        guard declared <= limits.maxUncompressedBytes else { throw Failure.tooLarge }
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

    /// Runs unzip. Status 1 is a warning, which a .crx header causes. Status 2
    /// is accepted only when every complaint is a symlink unzip refused, since
    /// it refuses links that point outside the folder. Any other complaint is
    /// a failed extraction.
    private static func unzip(_ archive: URL, into destination: URL) throws {
        let result = try run("/usr/bin/unzip", ["-o", "-qq", archive.path, "-d", destination.path])
        switch result.status {
        case 0, 1:
            return
        case 2 where result.stderr.allSatisfy(isToleratedUnzipComplaint):
            let refused = result.stderr.filter { $0.hasPrefix("symlink error:") }.count
            if refused > 0 {
                NSLog("SafeUnzip: unzip refused %d symbolic links that point outside the archive.", refused)
            }
            return
        default:
            throw Failure.extractionFailed
        }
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
        guard let walker = FileManager.default.enumerator(
            at: root, includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey]) else { return }
        var total: Int64 = 0
        for case let url as URL in walker {
            let values = try url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
            guard values.isRegularFile == true else { continue }
            total += Int64(values.fileSize ?? 0)
            guard total <= limit else { throw Failure.tooLarge }
        }
    }

    // MARK: - Process

    private struct ToolResult {
        let status: Int32
        let stdout: String
        /// One entry per line of stderr.
        let stderr: [String]
    }

    /// Runs a tool and returns its output. Stdout is read to the end before
    /// waiting. Stderr goes to a temporary file, so a tool that writes a lot to
    /// it cannot fill a pipe and stall the read.
    private static func run(_ tool: String, _ arguments: [String]) throws -> ToolResult {
        let fm = FileManager.default
        let errorLog = fm.temporaryDirectory.appendingPathComponent("safe-unzip-\(UUID().uuidString).err")
        guard fm.createFile(atPath: errorLog.path, contents: nil) else { throw Failure.extractionFailed }
        defer { try? fm.removeItem(at: errorLog) }
        let errorHandle = try FileHandle(forWritingTo: errorLog)

        let process = Process()
        process.executableURL = URL(fileURLWithPath: tool)
        process.arguments = arguments
        let stdout = Pipe()
        process.standardOutput = stdout
        process.standardError = errorHandle
        do {
            try process.run()
        } catch {
            try? errorHandle.close()
            throw Failure.extractionFailed
        }
        let output = stdout.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        try? errorHandle.close()

        let errorText = (try? String(contentsOf: errorLog, encoding: .utf8)) ?? ""
        return ToolResult(
            status: process.terminationStatus,
            stdout: String(decoding: output, as: UTF8.self),
            stderr: errorText.split(separator: "\n", omittingEmptySubsequences: false).map(String.init))
    }
}
