import Foundation

/// One entry in a zip central directory.
public struct ArchiveEntry: Sendable, Equatable {
    /// Normalised: forward slashes, no leading `./`, no leading `/`.
    public let path: String
    public let isDirectory: Bool
    public let uncompressedSize: Int
    public let compressedSize: Int
    public let method: UInt16
    public let crc32: UInt32
    public let localHeaderOffset: Int
    /// The high 16 bits of the external attributes, which is the Unix mode on
    /// archives written by a Unix tool.
    public let unixMode: UInt16

    /// A symlink in the archive is a zip-slip vector: the link itself stays
    /// inside the tree, but anything that later copies the tree follows it out.
    public var isSymlink: Bool { (unixMode & 0xF000) == 0xA000 }
}

public enum ArchiveError: Error, Equatable {
    case notAnArchive
    case truncated(String)
    case unsupportedCompression(method: UInt16, path: String)
    case unsupportedZip64
    case tooManyEntries(limit: Int, found: Int)
    case tooLarge(limit: Int, found: Int)
    case unsafePath(String)
    case symlink(String)
    case corrupt(String)
    case checksumMismatch(path: String, expected: UInt32, actual: UInt32)
    case unsupportedCrxVersion(UInt32)
}

/// A zip archive read straight from bytes.
///
/// The old engine shells out to `ditto -x -k` and then walks the result looking
/// for escapes. Reading the central directory first is what lets the limits be
/// enforced *before* a single byte is written: a 40 GB zip bomb is rejected by
/// arithmetic, not by filling the disk and then noticing.
public struct ZipArchive: Sendable {
    public let entries: [ArchiveEntry]
    private let bytes: [UInt8]

    public init(bytes: [UInt8]) throws {
        self.bytes = bytes
        self.entries = try ZipArchive.readDirectory(bytes)
    }

    /// The decompressed bytes of one entry, with the CRC checked.
    public func contents(of entry: ArchiveEntry) throws -> [UInt8] {
        let reader = Reader(bytes: bytes)
        let local = entry.localHeaderOffset
        guard try reader.u32(local) == 0x0403_4b50 else {
            throw ArchiveError.corrupt("bad local header signature at \(local)")
        }
        let nameLength = try reader.u16(local + 26)
        let extraLength = try reader.u16(local + 28)
        let start = local + 30 + nameLength + extraLength
        guard start >= 0, entry.compressedSize >= 0, start + entry.compressedSize <= bytes.count else {
            throw ArchiveError.truncated("entry data for \(entry.path)")
        }
        let compressed = Array(bytes[start..<(start + entry.compressedSize)])

        let output: [UInt8]
        switch entry.method {
        case 0:
            output = compressed
        case 8:
            output = try Inflate.raw(compressed, expectedSize: entry.uncompressedSize)
        default:
            throw ArchiveError.unsupportedCompression(method: entry.method, path: entry.path)
        }

        guard output.count == entry.uncompressedSize else {
            throw ArchiveError.corrupt(
                "\(entry.path): expected \(entry.uncompressedSize) bytes, got \(output.count)"
            )
        }
        let actual = CRC32.checksum(output)
        guard actual == entry.crc32 else {
            throw ArchiveError.checksumMismatch(
                path: entry.path, expected: entry.crc32, actual: actual
            )
        }
        return output
    }

    // MARK: - Central directory

    private static func readDirectory(_ bytes: [UInt8]) throws -> [ArchiveEntry] {
        let reader = Reader(bytes: bytes)
        guard bytes.count >= 22 else { throw ArchiveError.notAnArchive }

        // The EOCD is the last thing in the file, but a trailing comment of up to
        // 65535 bytes may follow it, so scan backwards for the signature.
        var eocd = -1
        let lowest = max(0, bytes.count - 22 - 65_535)
        var cursor = bytes.count - 22
        while cursor >= lowest {
            if (try? reader.u32(cursor)) == 0x0605_4b50 {
                eocd = cursor
                break
            }
            cursor -= 1
        }
        guard eocd >= 0 else { throw ArchiveError.notAnArchive }

        let total = try reader.u16(eocd + 10)
        let directorySize = try reader.u32(eocd + 12)
        let directoryOffset = try reader.u32(eocd + 16)

        // Zip64 marks "the real value is elsewhere". Extensions are nowhere near
        // 4 GB, so refuse rather than misread a truncated count as the truth.
        if total == 0xFFFF || directoryOffset == 0xFFFF_FFFF || directorySize == 0xFFFF_FFFF {
            throw ArchiveError.unsupportedZip64
        }
        guard directoryOffset + directorySize <= bytes.count else {
            throw ArchiveError.truncated("central directory")
        }

        var entries: [ArchiveEntry] = []
        entries.reserveCapacity(total)
        var offset = directoryOffset
        for _ in 0..<total {
            guard try reader.u32(offset) == 0x0201_4b50 else {
                throw ArchiveError.corrupt("bad central directory signature at \(offset)")
            }
            let method = try reader.u16(offset + 10)
            let crc = try reader.u32(offset + 16)
            let compressedSize = try reader.u32(offset + 20)
            let uncompressedSize = try reader.u32(offset + 24)
            let nameLength = try reader.u16(offset + 28)
            let extraLength = try reader.u16(offset + 30)
            let commentLength = try reader.u16(offset + 32)
            let externalAttributes = try reader.u32(offset + 38)
            let localOffset = try reader.u32(offset + 42)

            guard offset + 46 + nameLength <= bytes.count else {
                throw ArchiveError.truncated("central directory entry name")
            }
            let rawName = String(decoding: bytes[(offset + 46)..<(offset + 46 + nameLength)], as: UTF8.self)
            let path = try normalise(rawName)
            let isDirectory = rawName.hasSuffix("/") || rawName.hasSuffix("\\")

            entries.append(ArchiveEntry(
                path: path,
                isDirectory: isDirectory,
                uncompressedSize: uncompressedSize,
                compressedSize: compressedSize,
                method: UInt16(method),
                crc32: UInt32(crc),
                localHeaderOffset: localOffset,
                unixMode: UInt16((externalAttributes >> 16) & 0xFFFF)
            ))

            offset += 46 + nameLength + extraLength + commentLength
        }
        return entries
    }

    /// Rejects anything that could land outside the extraction root.
    ///
    /// The old engine relied on `ditto` sanitising `../` and then walked the
    /// result for symlinks. Checking the name before extraction is both earlier
    /// and cheaper, and it does not depend on an external tool's behaviour.
    static func normalise(_ rawName: String) throws -> String {
        var name = rawName.replacingOccurrences(of: "\\", with: "/")
        while name.hasPrefix("./") { name.removeFirst(2) }
        if name.hasSuffix("/") { name.removeLast() }

        guard !name.isEmpty else { throw ArchiveError.unsafePath(rawName) }
        guard !name.hasPrefix("/") else { throw ArchiveError.unsafePath(rawName) }
        // A Windows drive letter is absolute on the platform that wrote it.
        if name.count >= 2, name[name.index(name.startIndex, offsetBy: 1)] == ":" {
            throw ArchiveError.unsafePath(rawName)
        }
        for component in name.split(separator: "/", omittingEmptySubsequences: false) {
            if component.isEmpty || component == "." || component == ".." {
                throw ArchiveError.unsafePath(rawName)
            }
        }
        return name
    }
}

// MARK: - Bounds-checked little-endian reads

/// Every read is checked. A malformed archive must produce an error, never a
/// crash: the input is a file the user downloaded from the internet.
struct Reader {
    let bytes: [UInt8]

    func u16(_ offset: Int) throws -> Int {
        guard offset >= 0, offset + 2 <= bytes.count else {
            throw ArchiveError.truncated("u16 at \(offset)")
        }
        return Int(bytes[offset]) | Int(bytes[offset + 1]) << 8
    }

    func u32(_ offset: Int) throws -> Int {
        guard offset >= 0, offset + 4 <= bytes.count else {
            throw ArchiveError.truncated("u32 at \(offset)")
        }
        return Int(bytes[offset])
            | Int(bytes[offset + 1]) << 8
            | Int(bytes[offset + 2]) << 16
            | Int(bytes[offset + 3]) << 24
    }
}

// MARK: - CRC32

enum CRC32 {
    static let table: [UInt32] = (0..<256).map { index in
        var value = UInt32(index)
        for _ in 0..<8 {
            value = (value & 1) != 0 ? (0xEDB8_8320 ^ (value >> 1)) : (value >> 1)
        }
        return value
    }

    static func checksum(_ bytes: [UInt8]) -> UInt32 {
        var value: UInt32 = 0xFFFF_FFFF
        for byte in bytes {
            value = table[Int((value ^ UInt32(byte)) & 0xFF)] ^ (value >> 8)
        }
        return value ^ 0xFFFF_FFFF
    }
}
