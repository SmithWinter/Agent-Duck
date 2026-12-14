import EngineJSTokenizer
import Foundation
import JavaScriptCore

/// The parse-check post-condition: does this byte string still parse?
///
/// Spec: `docs/specs/transform-contract.md` §3.1.
///
/// `JSCheckScriptSyntax` parses without running, so the extension's own code is
/// never executed inside the engine process. That is the whole reason
/// JavaScriptCore is linked at all — constraint C4 allows it here and nowhere
/// else, and the app never links this module.
public enum ParseCheck {
    public enum Outcome: Sendable, Equatable {
        case ok
        case failed(offset: Int, message: String)
        /// The check could not be performed. This is **not** a pass: the caller
        /// records `PARSE_CHECK_UNAVAILABLE` as a degradation, because a
        /// transform whose output was never checked must not be reported as
        /// verified.
        case unavailable(reason: String)
    }

    public static func check(_ bytes: [UInt8], language: ScriptLanguage) -> Outcome {
        switch language {
        case .javascript:
            guard let source = String(bytes: bytes, encoding: .utf8) else {
                return .failed(offset: 0, message: "source is not valid UTF-8")
            }
            return checkScript(source)

        case .module:
            return checkModule(bytes)

        case .json:
            do {
                _ = try JSONSerialization.jsonObject(with: Data(bytes))
                return .ok
            } catch {
                return .failed(offset: 0, message: "\(error)")
            }

        case .css:
            return checkCSS(bytes)

        case .html:
            // No HTML parser here, and a tag-balance scan is not one: it would
            // pass a document whose structure is wrong and fail one whose
            // structure is fine. Reporting `unavailable` is the honest answer.
            return .unavailable(reason: "the engine has no HTML parser")
        }
    }

    // MARK: - JavaScript

    private static func checkScript(_ source: String) -> Outcome {
        // The source goes to JavaScriptCore as a C string, which ends at the first
        // NUL, so a file carrying one would be parsed only up to that byte and a
        // syntax error after it would come back as a pass. Fail closed instead, and
        // name the byte that stopped the check.
        if let nul = source.utf8.firstIndex(of: 0) {
            let offset = source.utf8.distance(from: source.utf8.startIndex, to: nul)
            return .failed(offset: offset, message: "source contains a NUL byte")
        }

        guard let context = JSGlobalContextCreate(nil) else {
            return .unavailable(reason: "could not create a JavaScriptCore context")
        }
        defer { JSGlobalContextRelease(context) }

        var exception: JSValueRef?
        let parsed = source.withCString { cString -> Bool in
            guard let script = JSStringCreateWithUTF8CString(cString) else { return false }
            defer { JSStringRelease(script) }
            return JSCheckScriptSyntax(context, script, nil, 0, &exception)
        }
        if parsed { return .ok }

        let message = exception.flatMap { string(from: $0, in: context) } ?? "syntax error"
        return .failed(offset: lineOffset(in: source, message: message), message: message)
    }

    // MARK: - ES modules

    /// A module cannot be handed to `JSCheckScriptSyntax`: it rejects `import`
    /// and `export` outright, and JavaScriptCore exposes no public API that
    /// parses module syntax without evaluating it.
    ///
    /// But no transform in this engine touches a module declaration — they
    /// rewrite `chrome.*` idioms inside expressions. So the declarations are
    /// blanked out and the rest is parsed as a script. That checks exactly the
    /// region a rewrite can damage.
    ///
    /// Blanking replaces each declaration with spaces of the same length, so
    /// every byte offset in the result is the offset in the original and a
    /// reported error points at the right byte.
    ///
    /// The one form this cannot handle is an anonymous `export default function`
    /// or `class`, whose payload is only legal as a declaration. Those report
    /// `unavailable` rather than a false failure.
    static func checkModule(_ bytes: [UInt8]) -> Outcome {
        guard let neutralised = neutraliseModuleSyntax(bytes) else {
            return .unavailable(
                reason: "anonymous default export cannot be parsed as a script"
            )
        }
        return checkScript(neutralised)
    }

    /// The module's bytes with every top-level `import`/`export` declaration
    /// replaced by spaces — and every `import.meta` expression by a stand-in of
    /// the same length — or `nil` when a declaration cannot be delimited safely.
    ///
    /// `nil` is the safe answer: it becomes `unavailable`, which is honest,
    /// whereas a wrong delimiter would blank real code and report a false
    /// failure on a file that is fine.
    static func neutraliseModuleSyntax(_ bytes: [UInt8]) -> String? {
        let stream = TokenStream(bytes: bytes)
        var blanked = bytes
        var depth = 0
        var index = 0

        // `import.meta` is module-only *expression* syntax, not a declaration, so
        // blanking declarations leaves it behind and the script parse then
        // rejects the whole file — a false failure on a module whose rewrite is
        // fine. It can sit at any depth, so it is swapped for a script-legal
        // stand-in of the same length before anything else reads the bytes.
        for token in 0..<stream.count where isImportMeta(stream, at: token) {
            guard let start = stream.range(at: token)?.lowerBound,
                  let end = stream.range(at: token + 2)?.upperBound,
                  end - start == Self.importMetaStandIn.count
            else { return nil }
            blanked.replaceSubrange(start..<end, with: Self.importMetaStandIn)
        }

        while index < stream.count {
            if stream.isPunctuator(index, "{") { depth += 1; index += 1; continue }
            if stream.isPunctuator(index, "}") { depth = max(0, depth - 1); index += 1; continue }
            guard depth == 0,
                  stream.kind(at: index) == .keyword,
                  index == 0 || !stream.isPunctuator(index - 1, "."),
                  let keywordRange = stream.range(at: index)
            else { index += 1; continue }

            switch stream.text(at: index) {
            case "import":
                // `import("x")` is dynamic import and legal in a script, and
                // `import.meta` is an expression that was swapped above; neither
                // is a declaration to blank.
                if stream.isPunctuator(index + 1, "(") || stream.isPunctuator(index + 1, ".") {
                    index += 1
                    continue
                }
                guard let end = statementEnd(stream, from: index) else { return nil }
                blank(&blanked, keywordRange.lowerBound..<end.byte)
                index = end.token

            case "export":
                // `export { … }` and `export * from …` carry no code of their
                // own, so the whole statement goes.
                if stream.isPunctuator(index + 1, "{") || stream.isPunctuator(index + 1, "*") {
                    guard let end = statementEnd(stream, from: index) else { return nil }
                    blank(&blanked, keywordRange.lowerBound..<end.byte)
                    index = end.token
                    continue
                }

                if stream.text(at: index + 1) == "default" {
                    let payload = index + 2
                    guard let payloadRange = stream.range(at: payload) else { return nil }
                    if isAnonymousDefaultExport(stream, at: payload) { return nil }
                    // Blank `export default ` and keep the payload: it is real
                    // code, and it is the part a rewrite could damage.
                    blank(&blanked, keywordRange.lowerBound..<payloadRange.lowerBound)
                    index = payload
                    continue
                }

                // `export function …`, `export const …`: only the keyword goes.
                blank(&blanked, keywordRange)
                index += 1

            default:
                index += 1
            }
        }

        return String(decoding: blanked, as: UTF8.self)
    }

    /// `import.meta`, the one piece of module syntax a module body can carry
    /// that is not a declaration and that a script parse refuses.
    ///
    /// The three tokens are contiguous in the language: `import . meta` with
    /// whitespace between them is not `import.meta`.
    private static func isImportMeta(_ stream: TokenStream, at index: Int) -> Bool {
        guard stream.kind(at: index) == .keyword,
              stream.text(at: index) == "import",
              !(index > 0 && stream.isPunctuator(index - 1, ".")),
              stream.isPunctuator(index + 1, "."),
              stream.text(at: index + 2) == "meta"
        else { return false }
        return true
    }

    /// The stand-in for `import.meta`, and exactly as long as it: a member
    /// access still parses after it (`globalThis .resolve`), so the bytes around
    /// the swap are checked normally and every offset still points at the same
    /// byte.
    private static let importMetaStandIn = Array("globalThis ".utf8)

    /// `export default function () {}` and `export default class {}` are legal
    /// only as declarations, so blanking `export default` would leave a
    /// nameless declaration and report a false failure.
    private static func isAnonymousDefaultExport(_ stream: TokenStream, at index: Int) -> Bool {
        switch stream.text(at: index) {
        case "function", "class":
            return stream.isPunctuator(index + 1, "(") || stream.isPunctuator(index + 1, "{")
        case "async":
            // `async function () {}` is a declaration; `async () => {}` is an
            // expression and survives blanking.
            return stream.text(at: index + 1) == "function"
                && stream.isPunctuator(index + 2, "(")
        default:
            return false
        }
    }

    /// Where a statement ends, in both coordinate systems the caller needs: the
    /// token index to resume scanning from, and the byte offset to blank up to.
    struct StatementEnd {
        let token: Int
        let byte: Int
    }

    /// The end of the statement starting at `index`.
    ///
    /// A depth-0 newline ends the statement unless the next token continues it —
    /// `from`, `,`, `{`, `*` or `as` — which is what a multi-line `import` looks
    /// like. Reaching EOF means the statement really does run to the end of the
    /// file, so blanking to EOF is correct there.
    private static func statementEnd(_ stream: TokenStream, from index: Int) -> StatementEnd? {
        var depth = 0
        var cursor = index

        while cursor < stream.count {
            guard let range = stream.range(at: cursor) else { return nil }

            if depth == 0, cursor > index,
               let previous = stream.range(at: cursor - 1),
               stream.bytes[previous.upperBound..<range.lowerBound].contains(0x0A),
               !continuesOnNextLine(stream, at: cursor)
            {
                return StatementEnd(token: cursor, byte: range.lowerBound)
            }

            if stream.isPunctuator(cursor, "{")
                || stream.isPunctuator(cursor, "(")
                || stream.isPunctuator(cursor, "[")
            {
                depth += 1
            } else if stream.isPunctuator(cursor, "}")
                || stream.isPunctuator(cursor, ")")
                || stream.isPunctuator(cursor, "]")
            {
                depth = max(0, depth - 1)
            } else if depth == 0, stream.isPunctuator(cursor, ";") {
                return StatementEnd(token: cursor + 1, byte: range.upperBound)
            }
            cursor += 1
        }
        return StatementEnd(token: stream.count, byte: stream.bytes.count)
    }

    private static func continuesOnNextLine(_ stream: TokenStream, at index: Int) -> Bool {
        guard let text = stream.text(at: index) else { return false }
        return ["from", ",", "{", "*", "as"].contains(text)
    }

    private static func blank(_ bytes: inout [UInt8], _ range: Range<Int>) {
        for index in range { bytes[index] = 0x20 }
    }

    // MARK: - CSS

    /// CSS has no parser here, but a rewrite can still break its structure: an
    /// unbalanced `{`, `(`, `[`, quote or comment makes the browser drop the
    /// rest of the stylesheet, silently. That is cheap to check and it is the
    /// failure a rewrite can actually cause.
    static func checkCSS(_ bytes: [UInt8]) -> Outcome {
        var stack: [UInt8] = []
        var index = 0
        var quote: UInt8?

        while index < bytes.count {
            let byte = bytes[index]

            if let open = quote {
                if byte == 0x5C { index += 2; continue }   // backslash escape
                if byte == open { quote = nil }
                index += 1
                continue
            }

            switch byte {
            case 0x22, 0x27:                               // " '
                quote = byte
            case 0x2F where index + 1 < bytes.count && bytes[index + 1] == 0x2A:  // /*
                guard let end = indexOf([0x2A, 0x2F], in: bytes, from: index + 2) else {
                    return .failed(offset: index, message: "unterminated comment")
                }
                index = end + 2
                continue
            case 0x7B, 0x28, 0x5B:                         // { ( [
                stack.append(byte)
            case 0x7D, 0x29, 0x5D:                         // } ) ]
                guard let open = stack.popLast(), Self.closing[open] == byte else {
                    return .failed(offset: index, message: "unbalanced `\(character(byte))`")
                }
            default:
                break
            }
            index += 1
        }

        if let open = quote {
            return .failed(offset: bytes.count, message: "unterminated `\(character(open))`")
        }
        if let open = stack.last {
            return .failed(offset: bytes.count, message: "unclosed `\(character(open))`")
        }
        return .ok
    }

    private static let closing: [UInt8: UInt8] = [0x7B: 0x7D, 0x28: 0x29, 0x5B: 0x5D]

    private static func character(_ byte: UInt8) -> Character {
        Character(UnicodeScalar(byte))
    }

    private static func indexOf(_ needle: [UInt8], in bytes: [UInt8], from start: Int) -> Int? {
        guard !needle.isEmpty, start <= bytes.count - needle.count else { return nil }
        for index in start...(bytes.count - needle.count) {
            if Array(bytes[index..<(index + needle.count)]) == needle { return index }
        }
        return nil
    }

    // MARK: - JavaScriptCore plumbing

    private static func string(from value: JSValueRef, in context: JSGlobalContextRef) -> String? {
        guard let jsString = JSValueToStringCopy(context, value, nil) else { return nil }
        defer { JSStringRelease(jsString) }

        let capacity = JSStringGetMaximumUTF8CStringSize(jsString)
        guard capacity > 0 else { return nil }
        var buffer = [CChar](repeating: 0, count: capacity)
        let written = JSStringGetUTF8CString(jsString, &buffer, capacity)
        guard written > 0 else { return nil }
        // `written` counts the terminating NUL.
        return String(decoding: buffer.prefix(written - 1).map { UInt8(bitPattern: $0) }, as: UTF8.self)
    }

    /// JavaScriptCore reports `SyntaxError: … (line 12)` but no byte offset, so
    /// the offset is recovered by counting newlines. A wrong offset is a worse
    /// message, not a wrong decision — the rejection itself is already decided.
    private static func lineOffset(in source: String, message: String) -> Int {
        guard let match = message.range(of: #"line (\d+)"#, options: .regularExpression),
              let line = Int(message[match].dropFirst(5)),
              line > 1
        else { return 0 }

        var offset = 0
        var current = 1
        for byte in source.utf8 {
            if current >= line { break }
            if byte == 0x0A { current += 1 }
            offset += 1
        }
        return offset
    }
}
