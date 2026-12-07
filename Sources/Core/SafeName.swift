import Foundation

/// Turns a name from outside the app (a URL parameter, a manifest, a migration
/// file) into one file-name component that cannot leave its folder.
enum SafeName {
    /// Used when nothing printable is left after sanitizing.
    static let fallback = "extension"

    /// Leaves room under the 255-byte file-name limit for the extension and any
    /// suffix the archive adds.
    static let maxBytes = 120

    /// A single path component: no separators, no leading dots (so no "." or
    /// ".." and no hidden files) or leading hyphens (so no value that a CLI
    /// parser reads as a flag), single spaces between words, at most
    /// `maxBytes` of UTF-8, and never empty.
    ///
    /// The result is Unicode-normalized to the precomposed (NFC) form: the same
    /// display name arrives from Chrome manifests in either NFC or NFD depending
    /// on how the extension's author saved the file, and the name feeds file
    /// names, bundle-id digests and history keys — all of which compare strings
    /// byte for byte, so the two spellings must collapse to one here.
    static func fileName(_ raw: String) -> String {
        var scalars = String.UnicodeScalarView()
        for scalar in raw.precomposedStringWithCanonicalMapping.unicodeScalars {
            // Whitespace (tabs and newlines included) becomes a space so that
            // words on either side of it stay apart.
            if scalar.properties.isWhitespace {
                scalars.append(" ")
            } else if scalar == "/" || scalar == ":" || CharacterSet.controlCharacters.contains(scalar) {
                // Path separators and control characters are dropped outright.
                continue
            } else {
                scalars.append(scalar)
            }
        }

        // Splitting on spaces drops empty runs, which collapses whitespace and
        // trims both ends in one step.
        var name = String(scalars)
            .split(separator: " ")
            .joined(separator: " ")
        while name.hasPrefix(".") || name.hasPrefix("-") || name.hasPrefix(" ") {
            name.removeFirst()
        }

        // Whole characters only, so a multi-byte letter or emoji is never cut
        // in half.
        var capped = ""
        for character in name {
            if capped.utf8.count + String(character).utf8.count > maxBytes { break }
            capped.append(character)
        }
        let trimmed = capped.trimmingCharacters(in: .whitespaces)
        return trimmed.isEmpty ? fallback : trimmed
    }
}
