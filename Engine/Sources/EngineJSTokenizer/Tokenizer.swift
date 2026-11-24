import Foundation

/// A JavaScript token, classified by what it is rather than by what it means.
///
/// The tokenizer exists for one reason: a transform must be able to tell a call
/// from a string literal that happens to contain the same text. It finds spans
/// and classifies them; it builds no tree and understands no scope.
///
/// Spec: `docs/specs/transform-contract.md` §4 — the tokenizer is the primary
/// defence against rewriting inside a string, and the parse check is only the
/// safety net for when the tokenizer is wrong.
public struct Token: Sendable, Equatable {
    public enum Kind: Sendable, Equatable {
        case whitespace
        case lineComment
        case blockComment
        case identifier
        case keyword
        case number
        case string
        /// `` `…${ `` — the chunk before a substitution.
        case templateHead
        /// `` }…${ `` — the chunk between two substitutions.
        case templateMiddle
        /// `` }…` `` — the chunk after the last substitution.
        case templateTail
        /// `` `…` `` — a template with no substitution at all.
        case templateNoSub
        case regex
        case punctuator
    }

    public let kind: Kind
    /// Byte offsets into the source, half-open.
    public let range: Range<Int>

    public init(kind: Kind, range: Range<Int>) {
        self.kind = kind
        self.range = range
    }

    /// True when the token is executable code rather than text that merely looks
    /// like it. A transform may only rewrite inside a code token.
    public var isCode: Bool {
        switch kind {
        case .identifier, .keyword, .number, .punctuator, .regex:
            return true
        case .whitespace, .lineComment, .blockComment, .string,
             .templateHead, .templateMiddle, .templateTail, .templateNoSub:
            return false
        }
    }

    /// True for the text between backticks. A `${…}` substitution is code and is
    /// tokenised as code, so a template chunk never contains executable code.
    public var isTemplateChunk: Bool {
        switch kind {
        case .templateHead, .templateMiddle, .templateTail, .templateNoSub:
            return true
        default:
            return false
        }
    }

    public var isTrivia: Bool {
        switch kind {
        case .whitespace, .lineComment, .blockComment:
            return true
        default:
            return false
        }
    }
}

public enum JSTokenizer {
    /// Tokenises `bytes` as JavaScript.
    ///
    /// Never throws. An unterminated string, template or comment runs to end of
    /// input; the parse-check post-condition is what rejects the result, not the
    /// tokenizer. A tokenizer that refused to produce tokens would leave a
    /// transform with nothing to match and no way to say why.
    public static func tokenize(_ bytes: [UInt8]) -> [Token] {
        var scanner = Scanner(bytes: bytes)
        return scanner.run()
    }

    /// The tokens a matcher walks: everything except whitespace and comments.
    ///
    /// Strings, templates and regexes stay in the stream on purpose. Dropping
    /// them would make `chrome."x".scripting` look like `chrome.scripting` to a
    /// pattern matcher, which is exactly the false match the tokenizer is here
    /// to prevent.
    public static func significant(_ tokens: [Token]) -> [Token] {
        tokens.filter { !$0.isTrivia }
    }
}

// MARK: - Scanner

private enum BraceKind {
    /// `if (x) {`, `function f() {`, `=> {` — a `/` after the closing brace
    /// starts a regex.
    case block
    /// `= {`, `({` — a `/` after the closing brace is division.
    case object
}

private struct Scanner {
    let bytes: [UInt8]
    var i = 0
    var tokens: [Token] = []

    /// The last non-trivia token, which is what decides whether `/` is a regex
    /// or a division.
    var lastKind: Token.Kind?
    var lastRange: Range<Int>?

    /// Open `{` that are not inside a template substitution.
    var braces: [BraceKind] = []
    /// One entry per open `${…}`: the brace depth inside that substitution.
    var templates: [Int] = []
    /// The kind of the most recently closed brace, for the `}` → regex decision.
    var lastClosedBrace: BraceKind?

    init(bytes: [UInt8]) {
        self.bytes = bytes
    }

    mutating func run() -> [Token] {
        // `#!` is a comment to the engine and a shebang to the shell.
        if bytes.count >= 2, bytes[0] == 0x23, bytes[1] == 0x21 {
            let start = i
            while i < bytes.count, bytes[i] != 0x0A { i += 1 }
            push(.lineComment, start, i)
        }

        while i < bytes.count {
            let c = bytes[i]
            switch c {
            case 0x20, 0x09, 0x0B, 0x0C, 0x0D, 0x0A:
                scanWhitespace()
            case 0x2F: // '/'
                if peek(1) == 0x2F {
                    scanLineComment()
                } else if peek(1) == 0x2A {
                    scanBlockComment()
                } else if regexAllowed {
                    scanRegex()
                } else {
                    scanPunctuator()
                }
            case 0x27, 0x22: // ' "
                scanString(c)
            case 0x60: // '`'
                scanTemplateStart()
            case 0x7B: // '{'
                if templates.isEmpty {
                    braces.append(braceKindForOpenBrace())
                } else {
                    templates[templates.count - 1] += 1
                }
                scanPunctuator()
            case 0x7D: // '}'
                if let depth = templates.last {
                    if depth == 0 {
                        scanTemplateContinuation()
                        continue
                    }
                    templates[templates.count - 1] = depth - 1
                } else {
                    lastClosedBrace = braces.popLast()
                }
                scanPunctuator()
            case 0x30...0x39:
                scanNumber()
            default:
                if Scanner.isIdentifierStart(c) {
                    scanIdentifier()
                } else {
                    scanPunctuator()
                }
            }
        }
        return tokens
    }

    // MARK: Emission

    mutating func push(_ kind: Token.Kind, _ start: Int, _ end: Int) {
        let token = Token(kind: kind, range: start..<end)
        tokens.append(token)
        if !token.isTrivia {
            lastKind = kind
            lastRange = token.range
        }
    }

    func peek(_ offset: Int) -> UInt8? {
        let index = i + offset
        return index < bytes.count ? bytes[index] : nil
    }

    func text(_ range: Range<Int>) -> String {
        String(decoding: bytes[range], as: UTF8.self)
    }

    // MARK: Trivia

    mutating func scanWhitespace() {
        let start = i
        while i < bytes.count, Scanner.isWhitespace(bytes[i]) { i += 1 }
        push(.whitespace, start, i)
    }

    mutating func scanLineComment() {
        let start = i
        i += 2
        while i < bytes.count, bytes[i] != 0x0A { i += 1 }
        push(.lineComment, start, i)
    }

    mutating func scanBlockComment() {
        let start = i
        i += 2
        while i < bytes.count {
            if bytes[i] == 0x2A, peek(1) == 0x2F {
                i += 2
                push(.blockComment, start, i)
                return
            }
            i += 1
        }
        push(.blockComment, start, i)
    }

    // MARK: Literals

    mutating func scanString(_ quote: UInt8) {
        let start = i
        i += 1
        while i < bytes.count {
            let c = bytes[i]
            if c == 0x5C { // backslash: the next byte is data, whatever it is
                i = min(i + 2, bytes.count)
                continue
            }
            if c == quote {
                i += 1
                push(.string, start, i)
                return
            }
            // An unescaped newline ends a string in JS; the parse check reports
            // it. Stopping here keeps the rest of the file tokenisable.
            if c == 0x0A {
                push(.string, start, i)
                return
            }
            i += 1
        }
        push(.string, start, i)
    }

    mutating func scanTemplateStart() {
        let start = i
        i += 1
        while i < bytes.count {
            let c = bytes[i]
            if c == 0x5C {
                i = min(i + 2, bytes.count)
                continue
            }
            if c == 0x60 {
                i += 1
                push(.templateNoSub, start, i)
                return
            }
            if c == 0x24, peek(1) == 0x7B { // ${
                i += 2
                templates.append(0)
                push(.templateHead, start, i)
                return
            }
            i += 1
        }
        push(.templateNoSub, start, i)
    }

    /// Called with `i` on the `}` that closes a `${…}` substitution.
    mutating func scanTemplateContinuation() {
        let start = i
        i += 1
        while i < bytes.count {
            let c = bytes[i]
            if c == 0x5C {
                i = min(i + 2, bytes.count)
                continue
            }
            if c == 0x60 {
                i += 1
                _ = templates.popLast()
                push(.templateTail, start, i)
                return
            }
            if c == 0x24, peek(1) == 0x7B {
                i += 2
                templates[templates.count - 1] = 0
                push(.templateMiddle, start, i)
                return
            }
            i += 1
        }
        _ = templates.popLast()
        push(.templateTail, start, i)
    }

    mutating func scanRegex() {
        let start = i
        var j = i + 1
        var inClass = false
        while j < bytes.count {
            let c = bytes[j]
            if c == 0x5C {
                j += 2
                continue
            }
            if c == 0x0A {
                // Not a regex after all — a division whose left operand ended a
                // statement. Emit the `/` and let the next pass see the rest.
                i += 1
                push(.punctuator, start, i)
                return
            }
            if c == 0x5B {
                inClass = true
            } else if c == 0x5D {
                inClass = false
            } else if c == 0x2F, !inClass {
                j += 1
                while j < bytes.count, Scanner.isIdentifierPart(bytes[j]) { j += 1 }
                i = j
                push(.regex, start, i)
                return
            }
            j += 1
        }
        i += 1
        push(.punctuator, start, i)
    }

    mutating func scanNumber() {
        let start = i
        if bytes[i] == 0x30, let next = peek(1) {
            let lower = next | 0x20 // ASCII lowercase
            if lower == 0x78 { // 0x
                i += 2
                while i < bytes.count, Scanner.isHexDigit(bytes[i]) || bytes[i] == 0x5F { i += 1 }
                push(.number, start, i)
                return
            }
            if lower == 0x62 || lower == 0x6F { // 0b, 0o
                i += 2
                while i < bytes.count, Scanner.isIdentifierPart(bytes[i]) { i += 1 }
                push(.number, start, i)
                return
            }
        }
        while i < bytes.count, Scanner.isDigit(bytes[i]) || bytes[i] == 0x5F { i += 1 }
        // `1..toString()` is `1.` then `.toString`, so a `.` followed by another
        // `.` is not part of the number.
        if i < bytes.count, bytes[i] == 0x2E, peek(1) != 0x2E {
            i += 1
            while i < bytes.count, Scanner.isDigit(bytes[i]) || bytes[i] == 0x5F { i += 1 }
        }
        if i < bytes.count, bytes[i] | 0x20 == 0x65 { // e / E
            var j = i + 1
            if j < bytes.count, bytes[j] == 0x2B || bytes[j] == 0x2D { j += 1 }
            if j < bytes.count, Scanner.isDigit(bytes[j]) {
                i = j
                while i < bytes.count, Scanner.isDigit(bytes[i]) { i += 1 }
            }
        }
        if i < bytes.count, bytes[i] | 0x20 == 0x6E { i += 1 } // BigInt `n`
        push(.number, start, i)
    }

    mutating func scanIdentifier() {
        let start = i
        while i < bytes.count, Scanner.isIdentifierPart(bytes[i]) { i += 1 }
        let word = text(start..<i)
        push(Scanner.keywords.contains(word) ? .keyword : .identifier, start, i)
    }

    mutating func scanPunctuator() {
        let start = i
        for candidate in Scanner.punctuators {
            let length = candidate.count
            guard i + length <= bytes.count else { continue }
            var matched = true
            for offset in 0..<length where bytes[i + offset] != candidate[offset] {
                matched = false
                break
            }
            if !matched { continue }
            // `?.` is only optional chaining when a digit does not follow;
            // `a ? .5 : 1` is a ternary over a number.
            if candidate == Scanner.optionalChain,
               let next = peek(length), Scanner.isDigit(next) {
                continue
            }
            i += length
            push(.punctuator, start, i)
            return
        }
        i += 1
        push(.punctuator, start, i)
    }

    // MARK: Regex vs division

    var regexAllowed: Bool {
        guard let kind = lastKind, let range = lastRange else { return true }
        switch kind {
        case .identifier, .number, .string, .regex, .templateTail, .templateNoSub:
            return false
        case .keyword:
            return Scanner.keywordsEndingExpression.contains(text(range)) == false
        case .punctuator:
            switch text(range) {
            case ")", "]":
                return false
            case "}":
                return lastClosedBrace == .block
            case "++", "--":
                return false
            default:
                return true
            }
        default:
            return true
        }
    }

    func braceKindForOpenBrace() -> BraceKind {
        guard let kind = lastKind, let range = lastRange else { return .block }
        switch kind {
        case .punctuator:
            switch text(range) {
            case ")", "=>", ";", "{", "}":
                return .block
            default:
                return .object
            }
        case .keyword:
            switch text(range) {
            case "else", "do", "try", "finally":
                return .block
            default:
                return .object
            }
        default:
            return .object
        }
    }

    // MARK: Character classes

    static func isWhitespace(_ c: UInt8) -> Bool {
        c == 0x20 || c == 0x09 || c == 0x0B || c == 0x0C || c == 0x0D || c == 0x0A
    }

    static func isDigit(_ c: UInt8) -> Bool { c >= 0x30 && c <= 0x39 }

    static func isHexDigit(_ c: UInt8) -> Bool {
        isDigit(c) || (c | 0x20 >= 0x61 && c | 0x20 <= 0x66)
    }

    /// Any byte at or above 0x80 is treated as an identifier byte. That keeps a
    /// multi-byte UTF-8 sequence inside one token instead of splitting it, which
    /// is the only property the transforms need.
    static func isIdentifierStart(_ c: UInt8) -> Bool {
        c == 0x5F || c == 0x24 || (c >= 0x41 && c <= 0x5A) || (c >= 0x61 && c <= 0x7A) || c >= 0x80
    }

    static func isIdentifierPart(_ c: UInt8) -> Bool {
        isIdentifierStart(c) || isDigit(c)
    }

    // MARK: Tables

    static let optionalChain: [UInt8] = Array("?.".utf8)

    /// Longest first, so `>>>=` wins over `>>>` and `>>`.
    static let punctuators: [[UInt8]] = [
        ">>>=", "...", "===", "!==", "**=", "<<=", ">>=", ">>>", "&&=", "||=", "??=",
        "=>", "==", "!=", "<=", ">=", "&&", "||", "??", "?.", "++", "--", "+=", "-=",
        "*=", "/=", "%=", "&=", "|=", "^=", "**", "<<", ">>",
        "{", "}", "(", ")", "[", "]", ";", ",", "<", ">", "+", "-", "*", "/", "%",
        "&", "|", "^", "!", "~", "?", ":", "=", ".", "@", "#",
    ].map { Array($0.utf8) }

    static let keywords: Set<String> = [
        "await", "break", "case", "catch", "class", "const", "continue", "debugger",
        "default", "delete", "do", "else", "enum", "export", "extends", "false",
        "finally", "for", "function", "if", "import", "in", "instanceof", "let",
        "new", "null", "of", "return", "static", "super", "switch", "this", "throw",
        "true", "try", "typeof", "var", "void", "while", "with", "yield",
    ]

    /// Keywords after which a `/` is division, because they are values.
    static let keywordsEndingExpression: Set<String> = [
        "this", "super", "true", "false", "null",
    ]
}
