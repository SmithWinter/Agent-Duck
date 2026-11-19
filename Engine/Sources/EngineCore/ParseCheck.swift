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
        /// records `parseCheckUnavailable` as a degradation, because a transform
        /// whose output was never checked must not be reported as verified.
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
            // JavaScriptCore exposes no public API that parses module syntax
            // without evaluating it. `JSCheckScriptSyntax` rejects `import` and
            // `export` outright, so using it here would report every module as
            // broken. Honest answer: not checked.
            return .unavailable(reason: "no public API parses ES module syntax without evaluating it")

        case .json:
            do {
                _ = try JSONSerialization.jsonObject(with: Data(bytes))
                return .ok
            } catch {
                return .failed(offset: 0, message: "\(error)")
            }

        case .css, .html:
            return .unavailable(reason: "the engine has no \(language.rawValue) parser")
        }
    }

    // MARK: - JavaScript

    private static func checkScript(_ source: String) -> Outcome {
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
