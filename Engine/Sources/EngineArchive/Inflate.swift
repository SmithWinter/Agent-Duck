import Compression
import Foundation

/// Raw DEFLATE, which is what a zip entry holds.
///
/// Apple's `COMPRESSION_ZLIB` decodes the bare DEFLATE stream a zip stores, not
/// a zlib-wrapped one — verified against an archive written by `/usr/bin/zip`.
/// The output size is known from the central directory, so this is a single
/// call rather than a streaming loop.
enum Inflate {
    static func raw(_ input: [UInt8], expectedSize: Int) throws -> [UInt8] {
        guard !input.isEmpty else {
            if expectedSize == 0 { return [] }
            throw ArchiveError.corrupt("empty deflate stream for \(expectedSize) bytes")
        }

        // A zero-length entry can still carry a valid deflate stream that
        // inflates to nothing — real CRX files from the Chrome Web Store have
        // entries like this (2-byte final empty block) — so decode into a
        // scratch capacity instead of refusing up front, and let the byte
        // count (and the caller's CRC check) decide. The +1 makes truncation
        // always visible: compression_decode_buffer returns the destination
        // capacity both on an exact fit and on a cut-off decode, so without it
        // an over-long stream would read as "exactly expectedSize".
        let capacity = max(expectedSize, 64) + 1
        var output = [UInt8](repeating: 0, count: capacity)
        let written = input.withUnsafeBufferPointer { source in
            output.withUnsafeMutableBufferPointer { destination in
                compression_decode_buffer(
                    destination.baseAddress!, capacity,
                    source.baseAddress!, input.count,
                    nil, COMPRESSION_ZLIB
                )
            }
        }
        guard written == expectedSize else {
            throw ArchiveError.corrupt(
                "inflate produced \(written) of \(expectedSize) bytes"
            )
        }
        return Array(output.prefix(expectedSize))
    }
}
