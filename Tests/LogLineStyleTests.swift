import XCTest
import SwiftUI
import AppKit
@testable import Vibeduck

/// One log line is painted the same in the terminal panel and the failure card's
/// excerpt, by what the line opens with.
final class LogLineStyleTests: XCTestCase {
    func testEachLineGroupIsClassifiedByHowItOpens() {
        let cases: [(String, LogLineStyle.Kind)] = [
            ("$ vibeduck-engine --install", .command),
            ("✗ Exit 65.", .failure),
            ("✗ Build failed", .failure),
            ("[stderr] error: No signing certificate", .failure),
            ("error: no such module 'WebKit'", .failure),
            ("FATAL: the workspace vanished", .failure),
            ("⚠︎ Cancelled.", .warning),
            ("Warning: deprecated manifest key", .warning),
            ("warning [web_accessible]: bg.js is web accessible", .warning),
            ("Installed → /Applications/Foo.app", .plain),
            ("", .plain),
        ]
        for (line, expected) in cases {
            XCTAssertEqual(LogLineStyle.kind(for: line), expected, line)
        }
    }

    /// Leading indentation from a compiler's own output must not hide the group.
    func testIndentedErrorLinesAreStillFailures() {
        XCTAssertEqual(LogLineStyle.kind(for: "    error: use of unresolved identifier"), .failure)
        XCTAssertEqual(LogLineStyle.kind(for: "  warning: unused variable"), .warning)
    }

    /// The colour is the token of the group, so the palette rules hold: a command
    /// is `primaryText`, never `primary`; warnings use the text variant.
    func testColourFollowsTheGroupToken() {
        let cases: [(String, Color)] = [
            ("$ vibeduck-engine", Theme.Colors.primaryText),
            ("✗ Exit 1.", Theme.Colors.accentRedText),
            ("[stderr] error: bad", Theme.Colors.accentRedText),
            ("error: bad", Theme.Colors.accentRedText),
            ("Fatal: gone", Theme.Colors.accentRedText),
            ("⚠︎ Slow.", Theme.Colors.accentYellowText),
            ("warning: slow", Theme.Colors.accentYellowText),
            ("Building (Foo)", Theme.Colors.body),
        ]
        for (line, token) in cases {
            let actual = components(LogLineStyle.color(for: line))
            let expected = components(token)
            XCTAssertEqual(actual.count, expected.count, line)
            for (a, e) in zip(actual, expected) {
                XCTAssertEqual(a, e, accuracy: 0.001, line)
            }
        }
    }

    /// Both colours are adaptive, so they are compared as the same appearance
    /// resolves them: converting each through sRGB keeps the pair honest whatever
    /// the test machine's mode is.
    private func components(_ color: Color) -> [CGFloat] {
        guard let rgb = NSColor(color).usingColorSpace(.sRGB) else { return [] }
        return [rgb.redComponent, rgb.greenComponent, rgb.blueComponent, rgb.alphaComponent]
    }
}
