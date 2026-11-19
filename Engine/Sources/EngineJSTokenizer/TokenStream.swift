import Foundation

/// The token stream a transform matches against.
///
/// Significant tokens only — whitespace and comments are gone, so a pattern does
/// not have to care how the source was formatted. Strings, templates and regexes
/// stay in, so a pattern cannot match across one: `chrome."x".scripting` is three
/// tokens, not two.
///
/// Spec: `docs/specs/transform-contract.md` §4.
public struct TokenStream: Sendable {
    public let bytes: [UInt8]
    public let tokens: [Token]

    public init(bytes: [UInt8]) {
        self.bytes = bytes
        self.tokens = JSTokenizer.significant(JSTokenizer.tokenize(bytes))
    }

    public var count: Int { tokens.count }

    public func kind(at index: Int) -> Token.Kind? {
        tokens.indices.contains(index) ? tokens[index].kind : nil
    }

    public func range(at index: Int) -> Range<Int>? {
        tokens.indices.contains(index) ? tokens[index].range : nil
    }

    public func text(at index: Int) -> String? {
        guard tokens.indices.contains(index) else { return nil }
        return String(decoding: bytes[tokens[index].range], as: UTF8.self)
    }

    /// True when the token at `index` is an identifier spelled exactly `name`.
    /// Keywords are not identifiers: `new` never matches `identifier("new")`.
    public func isIdentifier(_ index: Int, _ name: String) -> Bool {
        guard kind(at: index) == .identifier else { return false }
        return text(at: index) == name
    }

    /// True when the token at `index` is the punctuator `symbol`.
    public func isPunctuator(_ index: Int, _ symbol: String) -> Bool {
        guard kind(at: index) == .punctuator else { return false }
        return text(at: index) == symbol
    }

    /// True when the token at `index` is a string literal whose contents — the
    /// bytes between the quotes — are exactly `contents`.
    public func isString(_ index: Int, contents: String) -> Bool {
        guard kind(at: index) == .string, let range = range(at: index) else { return false }
        let inner = range.lowerBound + 1..<max(range.lowerBound + 1, range.upperBound - 1)
        return String(decoding: bytes[inner], as: UTF8.self) == contents
    }

    /// The bytes between the quotes of the string token at `index`.
    public func stringContents(at index: Int) -> String? {
        guard kind(at: index) == .string, let range = range(at: index) else { return nil }
        let inner = range.lowerBound + 1..<max(range.lowerBound + 1, range.upperBound - 1)
        return String(decoding: bytes[inner], as: UTF8.self)
    }

    /// Matches `identifier` `.` `identifier` … — a dotted member chain starting
    /// at `index`. Returns the index just past the chain, or nil.
    public func matchChain(_ index: Int, _ names: [String]) -> Int? {
        var cursor = index
        for (position, name) in names.enumerated() {
            if position > 0 {
                guard isPunctuator(cursor, ".") else { return nil }
                cursor += 1
            }
            guard isIdentifier(cursor, name) else { return nil }
            cursor += 1
        }
        return cursor
    }

    /// Pairs every `templateHead` with its matching `templateTail`, honouring
    /// nesting. The tokens between a pair are the substitution's code.
    public func templatePairs() -> [(head: Int, tail: Int)] {
        var stack: [Int] = []
        var pairs: [(head: Int, tail: Int)] = []
        for index in 0..<count {
            switch kind(at: index) {
            case .templateHead:
                stack.append(index)
            case .templateTail:
                if let head = stack.popLast() {
                    pairs.append((head: head, tail: index))
                }
            default:
                break
            }
        }
        return pairs.sorted { $0.head < $1.head }
    }
}
