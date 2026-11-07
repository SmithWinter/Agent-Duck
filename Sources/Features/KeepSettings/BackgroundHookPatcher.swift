import Foundation

/// Hooks the seed into an extension's background, so the seed runs before the
/// extension's own code. Pure: the manifest and the background files come in as
/// bytes, and the files to write come out as bytes. Nothing here touches the disk.
///
/// Viaduct's converter rewrites backgrounds, and each hook here is chosen to
/// survive that:
/// - MV3 `service_worker`: the converter turns the worker into a generated
///   background page that runs its own runtime scripts and then the worker
///   file, as a classic script or, when it has import/export syntax, as a
///   module. Its own runtime goes first either way, so the seed has to travel
///   inside the worker file. A classic file gets the seed's source at the
///   top, unless it calls importScripts: the converter hoists every literal
///   importScripts target into the page as its own script ahead of the
///   worker, in call order, so code pulled in that way would run before an
///   inline seed. Such a worker gets an importScripts of the seed file
///   ahead of its own calls instead, which the converter hoists first. A
///   module would evaluate its imports before any code at its top, so it
///   imports the seed file first instead; modules evaluate their imports
///   in order. The converter decides module or classic from the same syntax
///   test used here, and the seed itself contains no module syntax, so the
///   decision doesn't change.
/// - MV2 `background.scripts`: the converter leaves the list alone and
///   Safari runs it in order, so the seed file goes first in it.
/// - MV2 `background.page`: a script tag for the seed goes in front of the
///   page's first script. The converter later puts its own runtime at the top
///   of the head, ahead of it, which is fine: the seed wraps what that runtime
///   leaves behind.
enum BackgroundHookPatcher {
    /// Files to write, keyed by path relative to the extension root.
    typealias Writes = [String: [UInt8]]

    private static let manifestName = "manifest.json"

    /// Plans the writes that make `seed` run first in the background that
    /// `manifest` names. `readFile` returns the bytes of a path relative to the
    /// extension root, or nil when that file is missing or may not be written.
    static func hookSeed(_ seed: String, manifest: [UInt8],
                         readFile: (String) -> [UInt8]?) throws -> Writes {
        guard var object = (try? JSONSerialization.jsonObject(with: Data(stripJSONComments(manifest))))
                as? [String: Any]
        else { throw ExtensionSettingsTransfer.TransferError.unreadableManifest }
        let background = object["background"] as? [String: Any]
        let seedBytes = Array(seed.utf8)
        let seedName = SeedScriptBuilder.fileName
        var writes: Writes = [:]

        if let worker = background?["service_worker"] as? String {
            guard var source = readFile(worker) else {
                throw ExtensionSettingsTransfer.TransferError.missingBackgroundFile(worker)
            }
            if hasModuleSyntax(String(decoding: source, as: UTF8.self)) {
                // A leading "/" resolves from the extension root for the converter, wherever the worker sits.
                writes[seedName] = seedBytes
                let bom = source.starts(with: [0xEF, 0xBB, 0xBF]) ? 3 : 0
                source.insert(contentsOf: Array("import \"/\(seedName)\";\n".utf8), at: bom)
            } else if String(decoding: source, as: UTF8.self)
                        .range(of: #"\bimportScripts\s*\("#, options: .regularExpression) != nil {
                writes[seedName] = seedBytes
                let at = directivePrologueEnd(source)
                let call = (at > 0 ? "\n" : "") + "importScripts(\"/\(seedName)\");\n"
                source.insert(contentsOf: Array(call.utf8), at: at)
            } else {
                let at = directivePrologueEnd(source)
                source.insert(contentsOf: Array(((at > 0 ? "\n" : "") + seed).utf8), at: at)
            }
            writes[worker] = source

        } else if let scripts = background?["scripts"] as? [String], !scripts.isEmpty {
            writes[seedName] = seedBytes
            var updated = background ?? [:]
            updated["scripts"] = [seedName] + scripts.filter { $0 != seedName }
            object["background"] = updated
            let json = try JSONSerialization.data(withJSONObject: object,
                                                  options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
            writes[manifestName] = [UInt8](json)

        } else if let page = background?["page"] as? String {
            let path = String(page.prefix { $0 != "?" && $0 != "#" })
            guard let bytes = readFile(path) else {
                throw ExtensionSettingsTransfer.TransferError.missingBackgroundFile(page)
            }
            writes[seedName] = seedBytes
            // Latin-1 maps every byte to a character and back, so a page that
            // isn't UTF-8 still comes out byte for byte as it went in.
            let data = Data(bytes)
            let encoding: String.Encoding = String(data: data, encoding: .utf8) != nil ? .utf8 : .isoLatin1
            guard let html = String(data: data, encoding: encoding),
                  let updated = insertingSeedTag(into: html).data(using: encoding)
            else { throw ExtensionSettingsTransfer.TransferError.missingBackgroundFile(page) }
            writes[path] = [UInt8](updated)

        } else {
            throw ExtensionSettingsTransfer.TransferError.noBackground
        }
        return writes
    }

    /// The converter's own test for a worker that has to load as a module:
    /// import/export statements or import.meta. Same patterns, so both sides
    /// agree on what the worker is.
    private static let moduleSyntax: [NSRegularExpression] = [
        #"\bimport\s*\.\s*meta\b"#,
        #"(^|[;}\n])\s*import\s*["'`{*]"#,
        #"(^|[;}\n])\s*import\s+[\w$]+\s*(?:,\s*[{*]|from\b)"#,
        #"(^|[;}\n])\s*export\s*(?:default\b|[{*]|(?:const|let|var|function|class|async)\b)"#,
    ].map { try! NSRegularExpression(pattern: $0) }

    private static func hasModuleSyntax(_ source: String) -> Bool {
        let range = NSRange(source.startIndex..., in: source)
        return moduleSyntax.contains { $0.firstMatch(in: source, range: range) != nil }
    }

    /// Byte offset just past a script's leading byte order mark and directive
    /// prologue ("use strict" and the like). Code placed in front of a directive
    /// turns it into a plain expression, which would quietly take a strict
    /// bundle out of strict mode.
    static func directivePrologueEnd(_ s: [UInt8]) -> Int {
        var end = s.starts(with: [0xEF, 0xBB, 0xBF]) ? 3 : 0
        while true {
            var i = skipSpaceAndComments(s, from: end, crossingLines: true)
            guard i < s.count, s[i] == UInt8(ascii: "\"") || s[i] == UInt8(ascii: "'") else { break }
            let quote = s[i]
            i += 1
            while i < s.count, s[i] != quote, s[i] != 0x0A, s[i] != 0x0D {
                i += s[i] == UInt8(ascii: "\\") ? 2 : 1
            }
            guard i < s.count, s[i] == quote else { break }
            i = skipSpaceAndComments(s, from: i + 1, crossingLines: false)
            if i < s.count, s[i] == UInt8(ascii: ";") {
                end = i + 1
            } else if i >= s.count || s[i] == 0x0A || s[i] == 0x0D {
                end = i
            } else {
                // `"use strict".length` and the like: an expression, not a directive.
                break
            }
        }
        return end
    }

    private static func skipSpaceAndComments(_ s: [UInt8], from start: Int, crossingLines: Bool) -> Int {
        var i = start
        while i < s.count {
            switch s[i] {
            case 0x20, 0x09:
                i += 1
            case 0x0A where crossingLines, 0x0D where crossingLines:
                i += 1
            case UInt8(ascii: "/") where i + 1 < s.count && s[i + 1] == UInt8(ascii: "/"):
                while i < s.count, s[i] != 0x0A, s[i] != 0x0D { i += 1 }
            case UInt8(ascii: "/") where i + 1 < s.count && s[i + 1] == UInt8(ascii: "*"):
                i += 2
                while i + 1 < s.count, !(s[i] == UInt8(ascii: "*") && s[i + 1] == UInt8(ascii: "/")) { i += 1 }
                i = min(i + 2, s.count)
            default:
                return i
            }
        }
        return i
    }

    /// Puts the seed's script tag in front of the page's first script, skipping
    /// any inside HTML comments. A page without scripts gets it after <head>, or
    /// after the doctype, or at the very top.
    static func insertingSeedTag(into html: String) -> String {
        let tag = "<script src=\"/\(SeedScriptBuilder.fileName)\"></script>"
        let text = html as NSString
        let whole = NSRange(location: 0, length: text.length)

        func insideComment(_ location: Int) -> Bool {
            let open = text.range(of: "<!--", options: .backwards, range: NSRange(location: 0, length: location))
            guard open.location != NSNotFound else { return false }
            let close = text.range(of: "-->", range: NSRange(location: open.location, length: location - open.location))
            return close.location == NSNotFound
        }

        let script = try! NSRegularExpression(pattern: #"<script(?=[\s/>])"#, options: .caseInsensitive)
        if let first = script.matches(in: html, range: whole).first(where: { !insideComment($0.range.location) }) {
            return text.replacingCharacters(in: NSRange(location: first.range.location, length: 0), with: tag + "\n")
        }
        for pattern in [#"<head(?=[\s/>])[^>]*>"#, #"<!doctype[^>]*>"#] {
            let regex = try! NSRegularExpression(pattern: pattern, options: .caseInsensitive)
            if let match = regex.matches(in: html, range: whole).first(where: { !insideComment($0.range.location) }) {
                let end = match.range.location + match.range.length
                return text.replacingCharacters(in: NSRange(location: end, length: 0), with: "\n" + tag)
            }
        }
        return tag + "\n" + html
    }

    /// Chrome accepts // and /* */ comments and trailing commas in manifest.json,
    /// JSONSerialization doesn't. Strips them (and a byte order mark) outside of
    /// string literals.
    static func stripJSONComments(_ s: [UInt8]) -> [UInt8] {
        var out: [UInt8] = []
        out.reserveCapacity(s.count)
        var i = s.starts(with: [0xEF, 0xBB, 0xBF]) ? 3 : 0
        var inString = false
        while i < s.count {
            let c = s[i]
            if inString {
                out.append(c)
                if c == UInt8(ascii: "\\"), i + 1 < s.count {
                    out.append(s[i + 1])
                    i += 2
                    continue
                }
                if c == UInt8(ascii: "\"") { inString = false }
                i += 1
                continue
            }
            if c == UInt8(ascii: "\"") {
                inString = true
                out.append(c)
                i += 1
            } else if c == UInt8(ascii: "/"), i + 1 < s.count, s[i + 1] == UInt8(ascii: "/") || s[i + 1] == UInt8(ascii: "*") {
                i = skipSpaceAndComments(s, from: i, crossingLines: false)
            } else if c == UInt8(ascii: ","),
                      case let next = skipSpaceAndComments(s, from: i + 1, crossingLines: true),
                      next < s.count, s[next] == UInt8(ascii: "}") || s[next] == UInt8(ascii: "]") {
                i += 1
            } else {
                out.append(c)
                i += 1
            }
        }
        return out
    }
}
