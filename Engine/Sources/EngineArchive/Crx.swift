import Foundation

/// The Chrome extension container: a small header followed by a plain zip.
///
/// Chrome ships `.crx` from the Web Store; a user's own build is usually a
/// `.zip`. Both arrive here, and only the offset differs.
public enum Crx {
    static let magic: [UInt8] = Array("Cr24".utf8)

    public static func isCrx(_ bytes: [UInt8]) -> Bool {
        bytes.count >= 4 && Array(bytes[0..<4]) == magic
    }

    /// The offset where the embedded zip starts.
    public static func zipOffset(in bytes: [UInt8]) throws -> Int {
        guard isCrx(bytes) else { throw ArchiveError.notAnArchive }
        let reader = Reader(bytes: bytes)
        guard bytes.count >= 8 else {
            throw ArchiveError.truncated("CRX header")
        }
        let version = try reader.u32(4)

        let start: Int
        switch version {
        case 2:
            // magic(4) version(4) pubKeyLen(4) sigLen(4)
            guard bytes.count >= 16 else { throw ArchiveError.truncated("CRX v2 header") }
            let publicKeyLength = try reader.u32(8)
            let signatureLength = try reader.u32(12)
            start = 16 + publicKeyLength + signatureLength
        case 3:
            // magic(4) version(4) headerLen(4)
            guard bytes.count >= 12 else { throw ArchiveError.truncated("CRX v3 header") }
            let headerLength = try reader.u32(8)
            start = 12 + headerLength
        default:
            throw ArchiveError.unsupportedCrxVersion(UInt32(version))
        }

        // `>=` rather than `>`: a header that fills the whole file leaves a
        // zero-byte zip, which would fail later with a vague message.
        guard start >= 0, start < bytes.count else {
            throw ArchiveError.corrupt("CRX has no zip payload after its header")
        }
        return start
    }
}
