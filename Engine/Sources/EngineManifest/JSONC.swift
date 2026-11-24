import Foundation

public enum JSONCError: Error, Equatable {
    case invalid(String)
    case unsupportedValue(String)
}

/// JSON with comments and trailing commas, which is what Chrome accepts in
/// `manifest.json` and `messages.json`.
///
/// `JSONSerialization` rejects both, so the text is normalised first. The scan is
/// character-by-character rather than a regex because a `//` inside a string
/// literal is not a comment, and a `,` inside a string is not a trailing comma —
/// the old engine learned this the hard way and the scanner here is a port of
/// its behaviour, not a re-invention.
public enum JSONC {
    public static func parse(_ text: String) throws -> JSONValue {
        let stripped = strip(text)
        guard let data = stripped.data(using: .utf8) else {
            throw JSONCError.invalid("not UTF-8")
        }
        do {
            let any = try JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed])
            return try JSONValue.from(any)
        } catch let error as JSONCError {
            throw error
        } catch {
            throw JSONCError.invalid(error.localizedDescription)
        }
    }

    /// Removes a BOM, `//` and `/* */` comments, and trailing commas.
    ///
    /// A BOM is common in manifests edited on Windows and Chrome tolerates it, so
    /// matching Chrome means dropping it rather than failing.
    static func strip(_ text: String) -> String {
        var characters = Array(text)
        if characters.first == "\u{FEFF}" { characters.removeFirst() }

        var out = ""
        out.reserveCapacity(characters.count)
        var index = 0
        var inString = false
        var escaped = false

        while index < characters.count {
            let character = characters[index]
            let next: Character? = index + 1 < characters.count ? characters[index + 1] : nil

            if inString {
                out.append(character)
                if escaped {
                    escaped = false
                } else if character == "\\" {
                    escaped = true
                } else if character == "\"" {
                    inString = false
                }
                index += 1
                continue
            }

            if character == "\"" {
                inString = true
                out.append(character)
                index += 1
                continue
            }

            if character == "/", next == "/" {
                while index < characters.count, characters[index] != "\n" { index += 1 }
                // Keep one newline so a parse error still reports the right line,
                // and step past the real one so it is not written twice.
                out.append("\n")
                index += 1
                continue
            }

            if character == "/", next == "*" {
                index += 2
                while index < characters.count,
                      !(characters[index] == "*" && index + 1 < characters.count && characters[index + 1] == "/") {
                    index += 1
                }
                // Step past both `*` and `/`; leaving the `/` behind would write
                // it into the output and break the parse.
                index += 2
                continue
            }

            if character == "," {
                // Peek past whitespace and comments: drop the comma only when the
                // next significant character closes an object or array.
                var lookahead = index + 1
                while lookahead < characters.count {
                    let candidate = characters[lookahead]
                    if candidate == " " || candidate == "\t" || candidate == "\r" || candidate == "\n" {
                        lookahead += 1
                    } else if candidate == "/", lookahead + 1 < characters.count, characters[lookahead + 1] == "/" {
                        lookahead += 2
                        while lookahead < characters.count, characters[lookahead] != "\n" { lookahead += 1 }
                    } else if candidate == "/", lookahead + 1 < characters.count, characters[lookahead + 1] == "*" {
                        lookahead += 2
                        while lookahead < characters.count,
                              !(characters[lookahead] == "*" && lookahead + 1 < characters.count && characters[lookahead + 1] == "/") {
                            lookahead += 1
                        }
                        lookahead += 2
                    } else {
                        break
                    }
                }
                if lookahead < characters.count, characters[lookahead] == "}" || characters[lookahead] == "]" {
                    index += 1
                    continue
                }
            }

            out.append(character)
            index += 1
        }
        return out
    }
}
