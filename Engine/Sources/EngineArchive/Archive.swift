import Foundation

/// Zip and CRX extraction, with the app's declared limits.
///
/// Spec: `docs/architecture/pipeline.md`, stage `ingest`.
///
/// The limits are checked against the central directory before anything is
/// written. That is the whole reason this module parses zip itself instead of
/// shelling out to `ditto`: an extractor that discovers a zip bomb while
/// unpacking it has already filled the volume.
public enum Archive {
    public struct Limits: Sendable {
        public var maxEntries: Int
        public var maxUncompressedBytes: Int

        /// Mirrors `SafeUnzip.Limits.standard` (`Sources/Core/SafeUnzip.swift:22`).
        public static let standard = Limits(
            maxEntries: 20_000,
            maxUncompressedBytes: 500 * 1024 * 1024
        )

        public init(maxEntries: Int, maxUncompressedBytes: Int) {
            self.maxEntries = maxEntries
            self.maxUncompressedBytes = maxUncompressedBytes
        }
    }

    /// The zip payload of a `.zip` or `.crx`, with the CRX header removed.
    public static func zipPayload(at path: String) throws -> [UInt8] {
        guard let data = FileManager.default.contents(atPath: path) else {
            throw ArchiveError.corrupt("cannot read \(path)")
        }
        let bytes = [UInt8](data)
        guard Crx.isCrx(bytes) else { return bytes }
        let start = try Crx.zipOffset(in: bytes)
        return Array(bytes[start...])
    }

    /// Parses the archive and enforces every limit, without writing anything.
    ///
    /// Callers that only want to know whether an input is usable — the app's
    /// preflight, for instance — use this and never touch the disk.
    public static func inspect(at path: String, limits: Limits = .standard) throws -> ZipArchive {
        let archive = try ZipArchive(bytes: try zipPayload(at: path))
        try validate(archive.entries, limits: limits)
        return archive
    }

    /// Extracts every entry under `destination`, creating it if needed.
    @discardableResult
    public static func extract(
        at path: String,
        to destination: String,
        limits: Limits = .standard
    ) throws -> [ArchiveEntry] {
        let archive = try ZipArchive(bytes: try zipPayload(at: path))
        try validate(archive.entries, limits: limits)

        let root = URL(fileURLWithPath: destination, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)

        for entry in archive.entries {
            let target = root.appendingPathComponent(entry.path)
            if entry.isDirectory {
                try FileManager.default.createDirectory(at: target, withIntermediateDirectories: true)
                continue
            }
            try FileManager.default.createDirectory(
                at: target.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try Data(try archive.contents(of: entry)).write(to: target)
        }
        return archive.entries
    }

    /// The checks that must pass before a single byte is written.
    static func validate(_ entries: [ArchiveEntry], limits: Limits) throws {
        guard entries.count <= limits.maxEntries else {
            throw ArchiveError.tooManyEntries(limit: limits.maxEntries, found: entries.count)
        }
        var total = 0
        for entry in entries {
            guard !entry.isSymlink else { throw ArchiveError.symlink(entry.path) }
            total += entry.uncompressedSize
            guard total <= limits.maxUncompressedBytes else {
                throw ArchiveError.tooLarge(limit: limits.maxUncompressedBytes, found: total)
            }
        }
    }
}
