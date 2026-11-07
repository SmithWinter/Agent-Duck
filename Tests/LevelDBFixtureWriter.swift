import Foundation

/// Writes LevelDB files byte for byte, following the on-disk layout Chromium's
/// LevelDB uses: 32 KiB log blocks of checksummed fragments, WriteBatch records,
/// sorted tables with a footer and a masked CRC-32C per block, and VersionEdit
/// records in the MANIFEST. The fixtures are built at test time, so the reader is
/// checked against the format itself and not against its own output.
enum LevelDBFixtureWriter {
    /// One key change: a put, or a deletion when `value` is nil.
    struct Write {
        let key: String
        let value: [UInt8]?

        static func put(_ key: String, _ value: String) -> Write {
            Write(key: key, value: Array(value.utf8))
        }

        static func put(_ key: String, bytes: [UInt8]) -> Write {
            Write(key: key, value: bytes)
        }

        static func delete(_ key: String) -> Write {
            Write(key: key, value: nil)
        }
    }

    // MARK: - Encoding helpers

    /// CRC-32C (Castagnoli), bit by bit. Written separately from the reader's
    /// table-driven copy so the two can disagree if either is wrong.
    static func crc32c(_ bytes: [UInt8]) -> UInt32 {
        var crc: UInt32 = 0xffff_ffff
        for byte in bytes {
            crc ^= UInt32(byte)
            for _ in 0..<8 {
                crc = crc & 1 == 1 ? (crc >> 1) ^ 0x82f6_3b78 : crc >> 1
            }
        }
        return crc ^ 0xffff_ffff
    }

    /// LevelDB's masking of a CRC before it is stored next to the data it covers.
    static func masked(_ bytes: [UInt8]) -> UInt32 {
        let crc = crc32c(bytes)
        return ((crc >> 15) | (crc << 17)) &+ 0xa282_ead8
    }

    static func littleEndian(_ value: UInt64, bytes count: Int) -> [UInt8] {
        (0..<count).map { UInt8(truncatingIfNeeded: value >> (8 * UInt64($0))) }
    }

    static func varint(_ value: UInt64) -> [UInt8] {
        var v = value
        var out: [UInt8] = []
        while v >= 0x80 {
            out.append(UInt8(v & 0x7f) | 0x80)
            v >>= 7
        }
        out.append(UInt8(v))
        return out
    }

    static func lengthPrefixed(_ bytes: [UInt8]) -> [UInt8] {
        varint(UInt64(bytes.count)) + bytes
    }

    // MARK: - Log files and WriteBatch records

    static let blockSize = 32 * 1024

    /// Writes each record as one or more fragments, filling 32 KiB blocks the way
    /// LevelDB does: a block with fewer than 7 bytes left is zero-padded.
    static func logFile(records: [[UInt8]]) -> [UInt8] {
        var out: [UInt8] = []
        for record in records {
            var rest = record[...]
            var first = true
            repeat {
                var room = blockSize - out.count % blockSize
                if room < 7 {
                    out += [UInt8](repeating: 0, count: room)
                    room = blockSize
                }
                let take = min(rest.count, room - 7)
                let last = take == rest.count
                let type: UInt8 = first ? (last ? 1 : 2) : (last ? 4 : 3)
                let payload = Array(rest.prefix(take))
                out += fragmentHeader(type: type, payload: payload)
                out += payload
                rest = rest.dropFirst(take)
                first = false
            } while !rest.isEmpty
        }
        return out
    }

    private static func fragmentHeader(type: UInt8, payload: [UInt8]) -> [UInt8] {
        let crc = masked([type] + payload)
        return littleEndian(UInt64(crc), bytes: 4)
            + littleEndian(UInt64(payload.count), bytes: 2)
            + [type]
    }

    /// A WriteBatch: the starting sequence number, the count, then each write
    /// taking the next sequence number.
    static func writeBatch(sequence: UInt64, _ writes: [Write]) -> [UInt8] {
        var out = littleEndian(sequence, bytes: 8) + littleEndian(UInt64(writes.count), bytes: 4)
        for write in writes {
            if let value = write.value {
                out += [1] + lengthPrefixed(Array(write.key.utf8)) + lengthPrefixed(value)
            } else {
                out += [0] + lengthPrefixed(Array(write.key.utf8))
            }
        }
        return out
    }

    // MARK: - Tables

    /// Writes a sorted table with one data block, an empty metaindex and an index
    /// block. Entries are keyed the way LevelDB keys them internally: the user key
    /// followed by (sequence << 8 | type), so the reader sees real trailers.
    static func table(_ entries: [(sequence: UInt64, write: Write)]) -> [UInt8] {
        let internalEntries = entries
            .map { (key: internalKey($0.write.key, sequence: $0.sequence, isPut: $0.write.value != nil),
                    value: $0.write.value ?? []) }
            .sorted { $0.key.lexicographicallyPrecedes($1.key) }

        var file: [UInt8] = []
        let data = appendBlock(blockContents(internalEntries), to: &file)
        let metaindex = appendBlock(blockContents([]), to: &file)
        let lastKey = internalEntries.last?.key ?? []
        let index = appendBlock(
            blockContents([(key: lastKey, value: varint(UInt64(data.offset)) + varint(UInt64(data.size)))]),
            to: &file)

        // The footer holds the metaindex and index handles, padded to 40 bytes,
        // then the table magic number.
        var footer = varint(UInt64(metaindex.offset)) + varint(UInt64(metaindex.size))
        footer += varint(UInt64(index.offset)) + varint(UInt64(index.size))
        footer += [UInt8](repeating: 0, count: 40 - footer.count)
        footer += littleEndian(0xdb47_7524_8b80_fb57, bytes: 8)
        file += footer
        return file
    }

    private static func internalKey(_ key: String, sequence: UInt64, isPut: Bool) -> [UInt8] {
        Array(key.utf8) + littleEndian((sequence << 8) | (isPut ? 1 : 0), bytes: 8)
    }

    /// A block with restart interval 1, so every entry is stored whole and the
    /// restart array lists each entry's offset.
    private static func blockContents(_ entries: [(key: [UInt8], value: [UInt8])]) -> [UInt8] {
        var body: [UInt8] = []
        var restarts: [UInt32] = []
        for entry in entries {
            restarts.append(UInt32(body.count))
            body += varint(0) + varint(UInt64(entry.key.count)) + varint(UInt64(entry.value.count))
            body += entry.key + entry.value
        }
        if restarts.isEmpty { restarts = [0] }
        for restart in restarts {
            body += littleEndian(UInt64(restart), bytes: 4)
        }
        return body + littleEndian(UInt64(restarts.count), bytes: 4)
    }

    /// Appends a block, its uncompressed type byte and its masked CRC.
    @discardableResult
    private static func appendBlock(_ contents: [UInt8], to file: inout [UInt8]) -> (offset: Int, size: Int) {
        let offset = file.count
        file += contents
        file.append(0)
        file += littleEndian(UInt64(masked(contents + [0])), bytes: 4)
        return (offset, contents.count)
    }

    // MARK: - MANIFEST

    /// A MANIFEST holding one VersionEdit: the current log, the tables added and
    /// removed, and optionally the previous log.
    static func manifest(logNumber: UInt64?,
                         prevLogNumber: UInt64? = nil,
                         added: [(number: UInt64, smallest: String, largest: String)] = [],
                         removed: [UInt64] = []) -> [UInt8] {
        var edit: [UInt8] = []
        if let logNumber { edit += varint(2) + varint(logNumber) }
        for number in removed { edit += varint(6) + varint(0) + varint(number) }
        for table in added {
            edit += varint(7) + varint(0) + varint(table.number) + varint(1000)
            edit += lengthPrefixed(Array(table.smallest.utf8)) + lengthPrefixed(Array(table.largest.utf8))
        }
        if let prevLogNumber { edit += varint(9) + varint(prevLogNumber) }
        return logFile(records: [edit])
    }
}
