import Compression
import Foundation
@testable import EngineArchive

/// Builds zip archives in memory so the archive tests need no fixture files and
/// no external tool. Every byte of the format is written here explicitly, which
/// also documents the layout the reader depends on.
struct ZipBuilder {
    struct Entry {
        var name: String
        var data: [UInt8]
        /// 0 = stored, 8 = deflate.
        var method: UInt16
        /// The high 16 bits of the external attributes. `0o120777` is a symlink.
        var unixMode: UInt16
        /// When set, written instead of the real checksum, to test detection.
        var crcOverride: UInt32?
        /// When set, written instead of the real payload — an empty deflated
        /// entry whose stream is a 2-byte final empty block, as real CRX files
        /// have, cannot be produced by encoding zero bytes.
        var payloadOverride: [UInt8]?
    }

    private(set) var entries: [Entry] = []

    mutating func add(
        _ name: String,
        _ text: String,
        deflate: Bool = false,
        unixMode: UInt16 = 0o100644,
        crcOverride: UInt32? = nil
    ) {
        entries.append(Entry(
            name: name,
            data: Array(text.utf8),
            method: deflate ? 8 : 0,
            unixMode: unixMode,
            crcOverride: crcOverride,
            payloadOverride: nil
        ))
    }

    /// An empty entry stored deflated: its payload is the 2-byte final empty
    /// block `03 00`, which some CRX writers emit for zero-length files.
    mutating func addEmptyDeflated(_ name: String) {
        entries.append(Entry(
            name: name,
            data: [],
            method: 8,
            unixMode: 0o100644,
            crcOverride: nil,
            payloadOverride: [0x03, 0x00]
        ))
    }

    mutating func addSymlink(_ name: String, target: String) {
        entries.append(Entry(
            name: name,
            data: Array(target.utf8),
            method: 0,
            unixMode: 0o120777,
            crcOverride: nil,
            payloadOverride: nil
        ))
    }

    func build() -> [UInt8] {
        var output: [UInt8] = []
        var directory: [UInt8] = []

        for entry in entries {
            let localOffset = output.count
            let nameBytes = Array(entry.name.utf8)
            let payload = entry.payloadOverride
                ?? (entry.method == 8 ? ZipBuilder.deflate(entry.data) : entry.data)
            let crc = entry.crcOverride ?? CRC32.checksum(entry.data)

            output += ZipBuilder.le32(0x0403_4b50)
            output += ZipBuilder.le16(20)                    // version needed
            output += ZipBuilder.le16(0)                     // flags
            output += ZipBuilder.le16(Int(entry.method))
            output += ZipBuilder.le16(0)                     // mod time
            output += ZipBuilder.le16(0)                     // mod date
            output += ZipBuilder.le32(Int(crc))
            output += ZipBuilder.le32(payload.count)
            output += ZipBuilder.le32(entry.data.count)
            output += ZipBuilder.le16(nameBytes.count)
            output += ZipBuilder.le16(0)                     // extra length
            output += nameBytes
            output += payload

            directory += ZipBuilder.le32(0x0201_4b50)
            directory += ZipBuilder.le16(0x031E)             // made by: unix, 3.0
            directory += ZipBuilder.le16(20)                 // version needed
            directory += ZipBuilder.le16(0)                  // flags
            directory += ZipBuilder.le16(Int(entry.method))
            directory += ZipBuilder.le16(0)                  // mod time
            directory += ZipBuilder.le16(0)                  // mod date
            directory += ZipBuilder.le32(Int(crc))
            directory += ZipBuilder.le32(payload.count)
            directory += ZipBuilder.le32(entry.data.count)
            directory += ZipBuilder.le16(nameBytes.count)
            directory += ZipBuilder.le16(0)                  // extra length
            directory += ZipBuilder.le16(0)                  // comment length
            directory += ZipBuilder.le16(0)                  // disk start
            directory += ZipBuilder.le16(0)                  // internal attributes
            directory += ZipBuilder.le32(Int(entry.unixMode) << 16)
            directory += ZipBuilder.le32(localOffset)
            directory += nameBytes
        }

        let directoryOffset = output.count
        output += directory
        output += ZipBuilder.le32(0x0605_4b50)
        output += ZipBuilder.le16(0)                         // this disk
        output += ZipBuilder.le16(0)                         // disk with directory
        output += ZipBuilder.le16(entries.count)             // entries on this disk
        output += ZipBuilder.le16(entries.count)             // total entries
        output += ZipBuilder.le32(directory.count)
        output += ZipBuilder.le32(directoryOffset)
        output += ZipBuilder.le16(0)                         // comment length
        return output
    }

    /// Wraps a zip in a CRX v3 header, which is what Chrome ships.
    static func crx3(_ zip: [UInt8], headerLength: Int = 12) -> [UInt8] {
        var output = Array("Cr24".utf8)
        output += le32(3)
        output += le32(headerLength)
        output += [UInt8](repeating: 0xAB, count: headerLength)
        output += zip
        return output
    }

    static func crx2(_ zip: [UInt8], publicKeyLength: Int = 8, signatureLength: Int = 16) -> [UInt8] {
        var output = Array("Cr24".utf8)
        output += le32(2)
        output += le32(publicKeyLength)
        output += le32(signatureLength)
        output += [UInt8](repeating: 0xCD, count: publicKeyLength + signatureLength)
        output += zip
        return output
    }

    private static func deflate(_ input: [UInt8]) -> [UInt8] {
        guard !input.isEmpty else { return [] }
        var output = [UInt8](repeating: 0, count: input.count + 1024)
        let capacity = output.count
        let written = input.withUnsafeBufferPointer { source in
            output.withUnsafeMutableBufferPointer { destination in
                compression_encode_buffer(
                    destination.baseAddress!, capacity,
                    source.baseAddress!, input.count,
                    nil, COMPRESSION_ZLIB
                )
            }
        }
        return Array(output.prefix(written))
    }

    private static func le16(_ value: Int) -> [UInt8] {
        [UInt8(value & 0xFF), UInt8((value >> 8) & 0xFF)]
    }

    private static func le32(_ value: Int) -> [UInt8] {
        [
            UInt8(value & 0xFF),
            UInt8((value >> 8) & 0xFF),
            UInt8((value >> 16) & 0xFF),
            UInt8((value >> 24) & 0xFF),
        ]
    }
}
