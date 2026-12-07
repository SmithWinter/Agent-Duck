import Foundation

/// Zip, CRX and unpacked-folder extraction, with the app's declared limits.
///
/// Spec: `docs/architecture/pipeline.md`, stage `ingest`. An input that is a
/// directory (an unpacked extension, staged by the app) is copied as a tree
/// under the same limits; an archive is parsed as before.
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
    /// Callers that only want to know whether an *archive* is usable use this and
    /// never touch the disk. An unpacked folder is not an archive: this reads it
    /// as bytes and reports it corrupt, so a folder input belongs to `extract`,
    /// whose `copyTree` walk is what applies the same limits to it.
    public static func inspect(at path: String, limits: Limits = .standard) throws -> ZipArchive {
        let archive = try ZipArchive(bytes: try zipPayload(at: path))
        try validate(archive.entries, limits: limits)
        return archive
    }

    /// Extracts every entry under `destination`, creating it if needed.
    ///
    /// The input may also be an unpacked extension folder — the app stages one
    /// for browser imports and settings carry-over — in which case the tree is
    /// copied with the same limits and the same symlink refusal as an archive.
    @discardableResult
    public static func extract(
        at path: String,
        to destination: String,
        limits: Limits = .standard
    ) throws -> [ArchiveEntry] {
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory) else {
            throw ArchiveError.corrupt("cannot read \(path)")
        }
        if isDirectory.boolValue {
            try copyTree(at: path, to: destination, limits: limits)
            return []
        }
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

    /// Copies an unpacked extension tree under `destination`.
    ///
    /// The limits are enforced against the real files as the walk goes, so a
    /// folder with a million entries is refused at the limit instead of after
    /// listing all of them, and nothing is written until the whole walk passes —
    /// the same guarantee `validate` gives an archive. Symlinks are refused
    /// exactly like symlink entries in a zip. Files are written via `Data.write`,
    /// not `copyItem`, so a read-only source (store packages ship r-x files)
    /// still yields writable copies the transform stage can patch in place.
    static func copyTree(at path: String, to destination: String, limits: Limits) throws {
        let fm = FileManager.default
        let source = URL(fileURLWithPath: path, isDirectory: true).standardizedFileURL

        // Walk by hand, carrying each entry's relative path, instead of using
        // `enumerator(at:)`: enumerator URLs may come back symlink-resolved
        // (`/private/var/...`) while the caller's path says `/var/...`, and
        // deriving the relative path from `url.path` then silently flattens
        // nested files onto their last path component.
        var found: [(url: URL, relative: String, isDirectory: Bool)] = []
        var stack: [(url: URL, relative: String)] = [(source, "")]
        var totalBytes = 0
        while let (dir, relative) = stack.popLast() {
            // A folder that cannot be listed is unreadable, not empty: an
            // empty result must only come from a folder that listed fine.
            let names: [String]
            do { names = try fm.contentsOfDirectory(atPath: dir.path) } catch {
                throw ArchiveError.corrupt("cannot read \(dir.path)")
            }
            for name in names {
                let url = dir.appendingPathComponent(name)
                let childRelative = relative.isEmpty ? name : relative + "/" + name
                let values: URLResourceValues
                do {
                    values = try url.resourceValues(
                        forKeys: [.isDirectoryKey, .isSymbolicLinkKey, .fileSizeKey]
                    )
                } catch {
                    throw ArchiveError.corrupt("cannot read \(url.path)")
                }
                if values.isSymbolicLink == true {
                    throw ArchiveError.symlink(childRelative)
                }
                let isDirectory = values.isDirectory == true
                found.append((url, childRelative, isDirectory))
                // Counted here, not after the walk: an oversized folder must be
                // refused by the limit, not by how long its tree took to list.
                guard found.count <= limits.maxEntries else {
                    throw ArchiveError.tooManyEntries(limit: limits.maxEntries,
                                                      found: found.count)
                }
                guard !isDirectory else {
                    stack.append((url, childRelative))
                    continue
                }
                totalBytes += values.fileSize ?? 0
                guard totalBytes <= limits.maxUncompressedBytes else {
                    throw ArchiveError.tooLarge(limit: limits.maxUncompressedBytes,
                                                found: totalBytes)
                }
            }
        }

        let root = URL(fileURLWithPath: destination, isDirectory: true)
        try fm.createDirectory(at: root, withIntermediateDirectories: true)
        var writtenBytes = 0
        for entry in found {
            let target = root.appendingPathComponent(entry.relative)
            if entry.isDirectory {
                try fm.createDirectory(at: target, withIntermediateDirectories: true)
                continue
            }
            try fm.createDirectory(
                at: target.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            // Re-checked at read time, not trusted from the walk: a file swapped
            // for a symlink since must not be followed, a FIFO or device must
            // not block the read, and a file that grew (or reported no size)
            // must still respect the byte ceiling.
            let check: URLResourceValues
            do {
                check = try entry.url.resourceValues(
                    forKeys: [.isSymbolicLinkKey, .isRegularFileKey]
                )
            } catch {
                throw ArchiveError.corrupt("cannot read \(entry.url.path)")
            }
            if check.isSymbolicLink == true {
                throw ArchiveError.symlink(entry.relative)
            }
            guard check.isRegularFile == true else {
                throw ArchiveError.corrupt("not a regular file: \(entry.relative)")
            }
            let data: Data
            do { data = try Data(contentsOf: entry.url) } catch {
                throw ArchiveError.corrupt("cannot read \(entry.url.path)")
            }
            writtenBytes += data.count
            guard writtenBytes <= limits.maxUncompressedBytes else {
                throw ArchiveError.tooLarge(limit: limits.maxUncompressedBytes,
                                            found: writtenBytes)
            }
            try data.write(to: target)
        }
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
