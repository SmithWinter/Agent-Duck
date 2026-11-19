import EngineJSTokenizer
import XCTest

/// The tokenizer is the primary defence against rewriting inside a string
/// (`docs/specs/transform-contract.md` §4). These tests are the evidence that it
/// classifies the shapes real bundles use, and the negative fixtures for every
/// transform lean on them.
final class TokenizerTests: XCTestCase {
    private struct Lexeme: Equatable, CustomStringConvertible {
        let kind: Token.Kind
        let text: String

        init(_ kind: Token.Kind, _ text: String) {
            self.kind = kind
            self.text = text
        }

        var description: String { "\(kind) \(text.debugDescription)" }
    }

    private func kinds(_ source: String) -> [Lexeme] {
        let bytes = Array(source.utf8)
        return JSTokenizer.significant(JSTokenizer.tokenize(bytes)).map {
            Lexeme($0.kind, String(decoding: bytes[$0.range], as: UTF8.self))
        }
    }

    private func code(_ source: String) -> [String] {
        let bytes = Array(source.utf8)
        return JSTokenizer.tokenize(bytes)
            .filter(\.isCode)
            .map { String(decoding: bytes[$0.range], as: UTF8.self) }
    }

    // MARK: Member chains

    func testMemberChainIsIdentifiersAndDots() {
        XCTAssertEqual(
            kinds("chrome.scripting.ExecutionWorld.ISOLATED"),
            [
                Lexeme(.identifier, "chrome"),
                Lexeme(.punctuator, "."),
                Lexeme(.identifier, "scripting"),
                Lexeme(.punctuator, "."),
                Lexeme(.identifier, "ExecutionWorld"),
                Lexeme(.punctuator, "."),
                Lexeme(.identifier, "ISOLATED"),
            ]
        )
    }

    func testWhitespaceAndCommentsAreDroppedFromTheSignificantStream() {
        XCTAssertEqual(
            kinds("a /* x */ . // y\n b"),
            [Lexeme(.identifier, "a"), Lexeme(.punctuator, "."), Lexeme(.identifier, "b")]
        )
    }

    // MARK: Strings

    func testStringContainingACallIsOneToken() {
        let source = #"const s = "chrome.scripting.ExecutionWorld.ISOLATED";"#
        XCTAssertEqual(
            kinds(source),
            [
                Lexeme(.keyword, "const"),
                Lexeme(.identifier, "s"),
                Lexeme(.punctuator, "="),
                Lexeme(.string, #""chrome.scripting.ExecutionWorld.ISOLATED""#),
                Lexeme(.punctuator, ";"),
            ]
        )
    }

    func testEscapedQuoteDoesNotEndTheString() {
        XCTAssertEqual(kinds(#""a\"b""#), [Lexeme(.string, #""a\"b""#)])
    }

    func testUnterminatedStringRunsToEndOfInput() {
        XCTAssertEqual(kinds(#""abc"#), [Lexeme(.string, #""abc"#)])
    }

    // MARK: Templates

    func testTemplateWithSubstitutionSplitsIntoHeadCodeTail() {
        XCTAssertEqual(
            kinds("`chrome-extension://${chrome.runtime.id}`"),
            [
                Lexeme(.templateHead, "`chrome-extension://${"),
                Lexeme(.identifier, "chrome"),
                Lexeme(.punctuator, "."),
                Lexeme(.identifier, "runtime"),
                Lexeme(.punctuator, "."),
                Lexeme(.identifier, "id"),
                Lexeme(.templateTail, "}`"),
            ]
        )
    }

    func testTemplateWithoutSubstitutionIsOneToken() {
        XCTAssertEqual(kinds("`plain`"), [Lexeme(.templateNoSub, "`plain`")])
    }

    func testNestedTemplateInsideSubstitution() {
        XCTAssertEqual(
            kinds("`a${`b${c}d`}e`"),
            [
                Lexeme(.templateHead, "`a${"),
                Lexeme(.templateHead, "`b${"),
                Lexeme(.identifier, "c"),
                Lexeme(.templateTail, "}d`"),
                Lexeme(.templateTail, "}e`"),
            ]
        )
    }

    func testObjectLiteralInsideSubstitutionDoesNotCloseIt() {
        XCTAssertEqual(
            kinds("`${ {a: 1} }`"),
            [
                Lexeme(.templateHead, "`${"),
                Lexeme(.punctuator, "{"),
                Lexeme(.identifier, "a"),
                Lexeme(.punctuator, ":"),
                Lexeme(.number, "1"),
                Lexeme(.punctuator, "}"),
                Lexeme(.templateTail, "}`"),
            ]
        )
    }

    func testTemplateTextIsNotCode() {
        XCTAssertEqual(code("`chrome.scripting.ExecutionWorld.ISOLATED`"), [])
    }

    // MARK: Regex vs division

    func testSlashAfterIdentifierIsDivision() {
        XCTAssertEqual(
            kinds("a / b"),
            [Lexeme(.identifier, "a"), Lexeme(.punctuator, "/"), Lexeme(.identifier, "b")]
        )
    }

    func testSlashAfterReturnIsRegex() {
        XCTAssertEqual(
            kinds("return /ab+/g"),
            [Lexeme(.keyword, "return"), Lexeme(.regex, "/ab+/g")]
        )
    }

    func testSlashAfterClosingParenIsDivision() {
        XCTAssertEqual(
            kinds("f() / 2"),
            [
                Lexeme(.identifier, "f"),
                Lexeme(.punctuator, "("),
                Lexeme(.punctuator, ")"),
                Lexeme(.punctuator, "/"),
                Lexeme(.number, "2"),
            ]
        )
    }

    func testSlashAfterBlockBraceIsRegex() {
        XCTAssertEqual(
            kinds("if (x) {} /re/"),
            [
                Lexeme(.keyword, "if"),
                Lexeme(.punctuator, "("),
                Lexeme(.identifier, "x"),
                Lexeme(.punctuator, ")"),
                Lexeme(.punctuator, "{"),
                Lexeme(.punctuator, "}"),
                Lexeme(.regex, "/re/"),
            ]
        )
    }

    func testSlashAfterObjectBraceIsDivision() {
        XCTAssertEqual(
            kinds("x = {} / 2"),
            [
                Lexeme(.identifier, "x"),
                Lexeme(.punctuator, "="),
                Lexeme(.punctuator, "{"),
                Lexeme(.punctuator, "}"),
                Lexeme(.punctuator, "/"),
                Lexeme(.number, "2"),
            ]
        )
    }

    func testRegexCharacterClassMayContainSlash() {
        XCTAssertEqual(kinds("return /[/]/"), [Lexeme(.keyword, "return"), Lexeme(.regex, "/[/]/")])
    }

    // MARK: Numbers and identifiers

    func testNumberFollowedByMemberAccess() {
        // `1..toString()` lexes as `1` `.` `.` `toString` here rather than
        // `1.` `.` `toString`. Both are valid; what matters is that no byte is
        // swallowed and no code hides inside a number.
        XCTAssertEqual(
            kinds("1..toString()"),
            [
                Lexeme(.number, "1"),
                Lexeme(.punctuator, "."),
                Lexeme(.punctuator, "."),
                Lexeme(.identifier, "toString"),
                Lexeme(.punctuator, "("),
                Lexeme(.punctuator, ")"),
            ]
        )
    }

    func testHexAndBigInt() {
        XCTAssertEqual(kinds("0xFF 10n"), [Lexeme(.number, "0xFF"), Lexeme(.number, "10n")])
    }

    func testDollarAndUnderscoreAreIdentifierBytes() {
        XCTAssertEqual(kinds("$a _b"), [Lexeme(.identifier, "$a"), Lexeme(.identifier, "_b")])
    }

    func testKeywordsAreNotIdentifiers() {
        XCTAssertEqual(kinds("new"), [Lexeme(.keyword, "new")])
    }

    // MARK: Punctuators

    func testLongestPunctuatorWins() {
        XCTAssertEqual(
            kinds("a >>>= b"),
            [
                Lexeme(.identifier, "a"),
                Lexeme(.punctuator, ">>>="),
                Lexeme(.identifier, "b"),
            ]
        )
    }

    func testOptionalChainIsOnePunctuator() {
        XCTAssertEqual(
            kinds("a?.b"),
            [Lexeme(.identifier, "a"), Lexeme(.punctuator, "?."), Lexeme(.identifier, "b")]
        )
    }

    func testOptionalChainBeforeDigitIsTernary() {
        XCTAssertEqual(
            kinds("a ? .5 : 1"),
            [
                Lexeme(.identifier, "a"),
                Lexeme(.punctuator, "?"),
                Lexeme(.punctuator, "."),
                Lexeme(.number, "5"),
                Lexeme(.punctuator, ":"),
                Lexeme(.number, "1"),
            ]
        )
    }

    // MARK: Coverage

    func testEveryByteIsAccountedForExactlyOnce() {
        let source = """
        #!/usr/bin/env node
        const re = /a\\/b/g; // trailing
        /* block */
        let t = `x${ {a: "}"} }y`;
        if (a) { b = 1 / 2 } else { c = 0x1F }
        """
        let bytes = Array(source.utf8)
        let tokens = JSTokenizer.tokenize(bytes)
        var cursor = 0
        for token in tokens {
            XCTAssertEqual(token.range.lowerBound, cursor, "gap or overlap at \(token)")
            cursor = token.range.upperBound
        }
        XCTAssertEqual(cursor, bytes.count)
    }
}
