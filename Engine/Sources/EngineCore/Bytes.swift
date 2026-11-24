import Foundation

/// Byte-level search helpers.
///
/// The transforms work on `[UInt8]` rather than `String` because a byte offset is
/// what `Change.range` and the diff budget are measured in, and because a
/// multi-megabyte bundle should not be decoded into a `String` per transform.
extension Array where Element == UInt8 {
    /// True when `needle` occurs anywhere in the receiver.
    func containsSequence(_ needle: [UInt8]) -> Bool {
        !ranges(of: needle).isEmpty
    }

    /// Every occurrence of `needle`, left to right, non-overlapping.
    func ranges(of needle: [UInt8]) -> [Range<Int>] {
        guard !needle.isEmpty, count >= needle.count else { return [] }
        var found: [Range<Int>] = []
        var index = 0
        let last = count - needle.count
        while index <= last {
            if self[index] == needle[0] {
                var matched = true
                for offset in 1..<needle.count where self[index + offset] != needle[offset] {
                    matched = false
                    break
                }
                if matched {
                    found.append(index..<(index + needle.count))
                    index += needle.count
                    continue
                }
            }
            index += 1
        }
        return found
    }
}

extension UInt8 {
    /// `[A-Za-z0-9_]` — the `\w` of the regexes this engine replaces.
    var isWordByte: Bool {
        self == 0x5F || (self >= 0x30 && self <= 0x39)
            || (self >= 0x41 && self <= 0x5A) || (self >= 0x61 && self <= 0x7A)
    }
}
