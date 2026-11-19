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
        if expectedSize == 0 {
            guard input.isEmpty else {
                throw ArchiveError.corrupt("deflate stream for an empty entry")
            }
            return []
        }
        guard !input.isEmpty else {
            throw ArchiveError.corrupt("empty deflate stream for \(expectedSize) bytes")
        }

        var output = [UInt8](repeating: 0, count: expectedSize)
        let written = input.withUnsafeBufferPointer { source in
            output.withUnsafeMutableBufferPointer { destination in
                compression_decode_buffer(
                    destination.baseAddress!, expectedSize,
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
        return output
    }
}
