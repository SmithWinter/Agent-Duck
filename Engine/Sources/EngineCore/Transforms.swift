import EngineJSTokenizer
import EngineQuirks
import Foundation

/// The seven source rewrites that no runtime shim can perform.
///
/// Spec: `docs/specs/transform-contract.md` §5. Each is a pure function on one
/// file's bytes, declares all three post-conditions, and is traceable to a
/// record in `EngineQuirks`.
///
/// Everything else the engine fixes lives in the runtime shim, because a shim
/// patch is reversible and a source rewrite is not. These seven are here because
/// the surface they need is missing: a frozen slot, an immutable host object, a
/// string literal in the bundle's own data, or a declaration that fails before
/// any code runs.
public enum Transforms {
    public static let all: [any Transform] = [
        RuntimeIdOriginTransform(),
        ScriptingExecutionWorldTransform(),
        ChromeSchemeLiteralTransform(),
        NativeMessagingCallTransform(),
        AncestorOriginsTransform(),
        GeckoSettingsTransform(),
        ContentScriptLexicalTransform(),
    ]
}

private extension TokenStream {
    /// The text of the token at `index` only when it is an identifier. A keyword
    /// spelled the same never matches.
    func identifier(_ index: Int) -> String? {
        kind(at: index) == .identifier ? text(at: index) : nil
    }
}

// MARK: - §5.1 runtime.id used to build an origin or a URL matcher

/// `chrome.runtime.id` is the App-Extension bundle id on Safari, not the host of
/// the extension's pages, and it is a frozen slot the shim cannot rewrite. A
/// bundle that rebuilds its own origin from it compares two different strings
/// and concludes it is talking to a stranger.
struct RuntimeIdOriginTransform: Transform {
    let id = TransformID("quirk.runtime-id-origin")
    let quirk = QuirkID("RUNTIME_ID_ORIGIN")
    let languages: Set<ScriptLanguage> = [.javascript, .module]

    private static let globals: Set<String> = ["chrome", "browser", "self", "globalThis", "window"]

    func appliesWhen(_ input: TransformInput) -> Bool {
        guard mayApply(to: input.path, language: input.language, facts: input.facts) else {
            return false
        }
        return input.bytes.containsSequence(Array("runtime".utf8))
    }

    func apply(_ input: TransformInput) throws -> TransformOutput {
        let stream = TokenStream(bytes: input.bytes)
        var edits = EditList()

        // Form A — an origin-only template. Nothing may follow the
        // interpolation: a URL with a path is usually a token registered with a
        // server, above all an OAuth redirect_uri.
        for pair in stream.templatePairs() {
            guard stream.text(at: pair.head) == "`chrome-extension://${",
                  let tail = stream.text(at: pair.tail),
                  tail.hasPrefix("}"),
                  tail.hasSuffix("`"),
                  isRuntimeId(stream, from: pair.head + 1, to: pair.tail),
                  let headRange = stream.range(at: pair.head),
                  let tailRange = stream.range(at: pair.tail)
            else { continue }
            let remainder = String(tail.dropFirst().dropLast())
            guard remainder.isEmpty else { continue }
            edits.replace(
                headRange.lowerBound..<tailRange.upperBound,
                with: "new URL(chrome.runtime.getURL(\"/\")).origin"
            )
        }

        // Form B — `new RegExp(runtime.id + "/path")`. Dropping the prefix makes
        // the matcher host-agnostic while staying path-specific, so popup,
        // side panel and devtools matchers remain distinct.
        var index = 0
        while index < stream.count {
            guard stream.text(at: index) == "new",
                  stream.kind(at: index) == .keyword,
                  stream.identifier(index + 1) == "RegExp",
                  stream.isPunctuator(index + 2, "("),
                  let expressionEnd = runtimeIdEnd(stream, from: index + 3),
                  stream.isPunctuator(expressionEnd, "+"),
                  let path = stream.stringContents(at: expressionEnd + 1),
                  path.hasPrefix("/"),
                  stream.isPunctuator(expressionEnd + 2, ")"),
                  let start = stream.range(at: index + 3),
                  let literal = stream.range(at: expressionEnd + 1)
            else {
                index += 1
                continue
            }
            // Up to the literal, not up to the `+`: the whitespace between them
            // belongs to the expression being removed.
            edits.replace(start.lowerBound..<literal.lowerBound, with: "")
            index = expressionEnd + 3
        }

        return try edits.apply(to: input.bytes, file: input.path, transform: id, quirk: quirk)
    }

    /// True when the tokens strictly between `start` and `end` are exactly a
    /// `runtime.id` chain.
    private func isRuntimeId(_ stream: TokenStream, from start: Int, to end: Int) -> Bool {
        runtimeIdEnd(stream, from: start) == end
    }

    /// The index just past a `runtime.id` chain starting at `start`, or nil.
    private func runtimeIdEnd(_ stream: TokenStream, from start: Int) -> Int? {
        guard let first = stream.identifier(start), Self.globals.contains(first) else { return nil }
        var cursor = start + 1

        // `self.chrome.runtime.id` — the namespace may sit behind a global.
        if stream.isPunctuator(cursor, "."),
           let namespace = stream.identifier(cursor + 1),
           namespace == "chrome" || namespace == "browser" {
            cursor += 2
        }

        guard stream.isPunctuator(cursor, "."), stream.identifier(cursor + 1) == "runtime" else {
            return nil
        }
        cursor += 2
        guard stream.isPunctuator(cursor, "."), stream.identifier(cursor + 1) == "id" else {
            return nil
        }
        return cursor + 2
    }
}

// MARK: - §5.2 chrome.scripting.ExecutionWorld

/// `chrome.scripting` is an exotic, immutable host slot: `assign` and
/// `defineProperty` are silent no-ops and `delete` re-materialises the native
/// slot. The enum objects cannot be installed, so the reads are inlined.
struct ScriptingExecutionWorldTransform: Transform {
    let id = TransformID("quirk.scripting-execution-world")
    let quirk = QuirkID("SCRIPTING_EXECUTION_WORLD")
    let languages: Set<ScriptLanguage> = [.javascript, .module]

    private static let enums: Set<String> = ["ExecutionWorld", "RegistrationWorld"]
    /// Both enums have `value === member`, so the allowlist is the member names.
    /// A future enum with `value !== name` needs a name→value table instead.
    private static let members: Set<String> = ["ISOLATED", "MAIN"]
    private static let globals: Set<String> = ["self", "globalThis", "window"]

    func appliesWhen(_ input: TransformInput) -> Bool {
        guard mayApply(to: input.path, language: input.language, facts: input.facts) else {
            return false
        }
        return input.bytes.containsSequence(Array("ExecutionWorld".utf8))
            || input.bytes.containsSequence(Array("RegistrationWorld".utf8))
    }

    func apply(_ input: TransformInput) throws -> TransformOutput {
        let stream = TokenStream(bytes: input.bytes)
        var edits = EditList()

        var index = 0
        while index < stream.count {
            guard let match = match(stream, at: index),
                  let start = stream.range(at: match.start),
                  let end = stream.range(at: match.member),
                  let member = stream.identifier(match.member)
            else {
                index += 1
                continue
            }
            edits.replace(start.lowerBound..<end.upperBound, with: "\"\(member)\"")
            index = match.member + 1
        }

        return try edits.apply(to: input.bytes, file: input.path, transform: id, quirk: quirk)
    }

    /// Matches `[self|globalThis|window.] (chrome|browser) (.scripting|["scripting"])
    /// .(ExecutionWorld|RegistrationWorld) .MEMBER`.
    private func match(_ stream: TokenStream, at index: Int) -> (start: Int, member: Int)? {
        guard let namespace = stream.identifier(index),
              namespace == "chrome" || namespace == "browser"
        else { return nil }

        var start = index
        if index > 0, stream.isPunctuator(index - 1, ".") {
            // `self.chrome` is the global with a prefix; `foo.chrome` is not the
            // global at all and must not be rewritten.
            guard index >= 2, let prefix = stream.identifier(index - 2),
                  Self.globals.contains(prefix)
            else { return nil }
            start = index - 2
        }

        var cursor = index + 1
        if stream.isPunctuator(cursor, ".") {
            guard stream.identifier(cursor + 1) == "scripting" else { return nil }
            cursor += 2
        } else if stream.isPunctuator(cursor, "[") {
            guard stream.isString(cursor + 1, contents: "scripting"),
                  stream.isPunctuator(cursor + 2, "]")
            else { return nil }
            cursor += 3
        } else {
            return nil
        }

        guard stream.isPunctuator(cursor, "."),
              let enumName = stream.identifier(cursor + 1),
              Self.enums.contains(enumName)
        else { return nil }
        cursor += 2

        guard stream.isPunctuator(cursor, "."),
              let member = stream.identifier(cursor + 1),
              Self.members.contains(member)
        else { return nil }
        return (start, cursor + 1)
    }
}

// MARK: - §5.3 literal chrome-extension: in a string or in CSS

/// Chrome bundles bake the scheme of their own pages into data tables and prefix
/// checks. On Safari every extension page is `safari-web-extension://`, so each
/// of those checks is false — silently, and structurally: a dispatcher that
/// gates privileged RPC on "is the sender one of my own pages?" refuses every
/// popup call and the page renders blank.
struct ChromeSchemeLiteralTransform: Transform {
    let id = TransformID("quirk.chrome-scheme-literal")
    let quirk = QuirkID("CHROME_SCHEME_LITERAL")
    let languages: Set<ScriptLanguage> = [.javascript, .module, .css, .html]

    private static let scheme = Array("chrome-extension:".utf8)
    private static let safariScheme = "safari-web-extension:"
    private static let placeholder = Array("//__MSG_@@extension_id__".utf8)

    func appliesWhen(_ input: TransformInput) -> Bool {
        guard mayApply(to: input.path, language: input.language, facts: input.facts) else {
            return false
        }
        return input.bytes.containsSequence(Self.scheme)
    }

    func apply(_ input: TransformInput) throws -> TransformOutput {
        var edits = EditList()

        switch input.language {
        case .css, .html:
            // Markup and stylesheets get the placeholder form only. A
            // concrete-host URL in markup is a link, and rewriting one breaks it.
            schemeEdits(in: input.bytes, range: 0..<input.bytes.count, placeholderOnly: true, into: &edits)

        case .javascript, .module:
            let stream = TokenStream(bytes: input.bytes)

            // A template whose whole value is `chrome-extension://${runtime.id}/path`
            // is a self-page navigation. The host must be provably the
            // extension's own id: an interpolated host from anywhere else is a
            // server-bound token, above all an OAuth redirect_uri.
            for pair in stream.templatePairs() {
                guard stream.text(at: pair.head) == "`chrome-extension://${",
                      let tail = stream.text(at: pair.tail),
                      tail.hasPrefix("}"),
                      tail.hasSuffix("`"),
                      runtimeIdEnd(stream, from: pair.head + 1) == pair.tail,
                      let headRange = stream.range(at: pair.head),
                      let tailRange = stream.range(at: pair.tail)
                else { continue }
                let path = String(tail.dropFirst().dropLast())
                guard path.hasPrefix("/"), !path.contains("$") else { continue }
                edits.replace(
                    headRange.lowerBound..<tailRange.upperBound,
                    with: "chrome.runtime.getURL(\"\(path)\")"
                )
            }

            // String literals and template text. Comments are left alone: a
            // comment cannot make a check fail.
            for index in 0..<stream.count {
                guard let range = stream.range(at: index) else { continue }
                switch stream.kind(at: index) {
                case .string, .templateHead, .templateMiddle, .templateTail, .templateNoSub:
                    schemeEdits(in: input.bytes, range: range, placeholderOnly: false, into: &edits)
                default:
                    break
                }
            }

        case .json:
            break
        }

        return try edits.apply(to: input.bytes, file: input.path, transform: id, quirk: quirk)
    }

    private func schemeEdits(
        in bytes: [UInt8],
        range: Range<Int>,
        placeholderOnly: Bool,
        into edits: inout EditList
    ) {
        let scheme = Self.scheme
        var cursor = range.lowerBound
        while cursor + scheme.count <= range.upperBound {
            guard bytes[cursor] == scheme[0],
                  Array(bytes[cursor..<(cursor + scheme.count)]) == scheme,
                  isSchemeBoundary(bytes, before: cursor)
            else {
                cursor += 1
                continue
            }
            let after = cursor + scheme.count
            let isPlaceholder = isPlaceholderHost(bytes, after: after)
            if isPlaceholder || (!placeholderOnly && !isConcreteHost(bytes, after: after)) {
                edits.replace(cursor..<after, with: Self.safariScheme)
            }
            cursor = after
        }
    }

    /// `(?<![-\w])` — the scheme token must not be the tail of a longer word.
    private func isSchemeBoundary(_ bytes: [UInt8], before index: Int) -> Bool {
        guard index > 0 else { return true }
        let previous = bytes[index - 1]
        return !(previous.isWordByte || previous == 0x2D)
    }

    /// `(?!\/\/[\w$])` — a concrete host follows, so the URL is a token bound to
    /// a server rather than a local check the swap could fix.
    private func isConcreteHost(_ bytes: [UInt8], after index: Int) -> Bool {
        guard index + 2 < bytes.count, bytes[index] == 0x2F, bytes[index + 1] == 0x2F else {
            return false
        }
        let host = bytes[index + 2]
        return host.isWordByte || host == 0x24
    }

    /// `chrome-extension://__MSG_@@extension_id__` — a placeholder host can never
    /// be a provider's token, because nothing outside the browser resolves it.
    private func isPlaceholderHost(_ bytes: [UInt8], after index: Int) -> Bool {
        guard index + Self.placeholder.count <= bytes.count else { return false }
        return Array(bytes[index..<(index + Self.placeholder.count)]) == Self.placeholder
    }

    /// The index just past a `runtime.id` chain, for the self-page template form.
    private func runtimeIdEnd(_ stream: TokenStream, from start: Int) -> Int? {
        var cursor = start
        if let prefix = stream.identifier(cursor),
           ["self", "globalThis", "window"].contains(prefix),
           stream.isPunctuator(cursor + 1, ".") {
            cursor += 2
        }
        guard let namespace = stream.identifier(cursor),
              namespace == "chrome" || namespace == "browser"
        else { return nil }
        cursor += 1
        guard stream.isPunctuator(cursor, "."), stream.identifier(cursor + 1) == "runtime" else {
            return nil
        }
        cursor += 2
        guard stream.isPunctuator(cursor, "."), stream.identifier(cursor + 1) == "id" else {
            return nil
        }
        return cursor + 2
    }
}

// MARK: - §5.4 connectNative / sendNativeMessage call sites

/// Both are custom-value slots: assignment, `defineProperty` and `delete` all
/// report success and the native side reads back the old value. The one binding
/// that is reassignable — the global `chrome` — must stay native, or WebKit skips
/// the frame at message dispatch. So the call sites are pointed at two private
/// members instead. A stub shim is prepended per-file to define those members
/// as no-ops (ADR-0006 direction A), preventing `TypeError` on Safari (R-11).
struct NativeMessagingCallTransform: Transform {
    let id = TransformID("quirk.native-messaging-call")
    let quirk = QuirkID("NATIVE_MESSAGING_CALL")
    let languages: Set<ScriptLanguage> = [.javascript, .module]

    private static let methods: [String: String] = [
        "connectNative": "__vibeduckConnectNative",
        "sendNativeMessage": "__vibeduckSendNativeMessage",
    ]

    func appliesWhen(_ input: TransformInput) -> Bool {
        guard mayApply(to: input.path, language: input.language, facts: input.facts) else {
            return false
        }
        return input.bytes.containsSequence(Array("connectNative".utf8))
            || input.bytes.containsSequence(Array("sendNativeMessage".utf8))
    }

    func apply(_ input: TransformInput) throws -> TransformOutput {
        let stream = TokenStream(bytes: input.bytes)
        var edits = EditList()
        var seen = 0
        var rewritten = 0

        for index in 0..<stream.count {
            guard let name = stream.identifier(index),
                  let replacement = Self.methods[name]
            else { continue }
            seen += 1

            // Only the `.method(` form. A destructured or bracket-accessed call
            // reaches Safari's native slot, and that is a degradation to report,
            // not something to guess at.
            let isMemberCall = index > 0
                && (stream.isPunctuator(index - 1, ".") || stream.isPunctuator(index - 1, "?."))
                && stream.isPunctuator(index + 1, "(")
            guard isMemberCall, let range = stream.range(at: index) else { continue }

            edits.replace(range, with: replacement)
            rewritten += 1
        }

        // Per-file shim injection (ADR-0006 A): if we rewrote at least one call
        // site and the file does not already contain the shim marker, prepend the
        // shim at the directive prologue end. An insertion edit has range.count
        // == 0 so it consumes no diff budget.
        if rewritten > 0 && !input.bytes.containsSequence(Array(NativeMessagingShim.marker.utf8)) {
            let prologueEnd = directivePrologueEnd(input.bytes)
            // When the prologue ends at a directive with no semicolon, the
            // insertion point sits at the line terminator right after the
            // closing quote. Inserting there would join `'use strict'` with the
            // shim's leading `(` across the newline — ASI does not fire before
            // `(`, so the string literal is called and the file dies with a
            // TypeError on its first statement. Terminate the directive first.
            // The byte before the insertion point is a quote exactly when the
            // last prologue member was an unterminated directive; anything else
            // (`;`, a line terminator, the tail of a BOM/hashbang-only file)
            // needs no separator.
            let prev = prologueEnd > 0 ? input.bytes[prologueEnd - 1] : 0
            let needsSemicolon = prev == UInt8(ascii: "\"") || prev == UInt8(ascii: "'")
            let separator = needsSemicolon ? ";\n" : ""
            edits.replace(prologueEnd..<prologueEnd, with: separator + NativeMessagingShim.source + "\n")
        }

        // One degradation entry per file: ReportStage increments counts.degraded
        // once per transform, and the report spec ties that count to the number of
        // degradation entries — two entries from one transform would break it.
        var degradations: [Degradation] = []
        if rewritten > 0 || seen > rewritten {
            var detail = ""
            if rewritten > 0 {
                detail += "\(rewritten) native-messaging call site(s) redirected to stubs — Safari Web Extensions cannot reach third-party native hosts; the calls are no-ops"
            }
            if seen > rewritten {
                if !detail.isEmpty { detail += "; " }
                detail += "\(seen - rewritten) call site(s) are destructured or bracket-accessed"
            }
            degradations.append(
                Degradation(
                    reason: rewritten > 0 ? "NATIVE_MESSAGING_CALL_UNSUPPORTED" : "NATIVE_MESSAGING_CALL_NOT_REWRITABLE",
                    detail: detail
                )
            )
        }

        return try edits.apply(
            to: input.bytes,
            file: input.path,
            transform: id,
            quirk: quirk,
            degradations: degradations
        )
    }
}

// MARK: - §5.5 location.ancestorOrigins[0]

/// On Chrome an extension page sits in a nested browsing context, so bundles read
/// `ancestorOrigins[0]` to learn who framed them. On Safari the popup is
/// top-level, so the list is empty: present, but `[0]` is `undefined`, and the
/// `.includes(…)` after it throws at module top level — before anything renders.
struct AncestorOriginsTransform: Transform {
    let id = TransformID("quirk.ancestor-origins")
    let quirk = QuirkID("ANCESTOR_ORIGINS")
    let languages: Set<ScriptLanguage> = [.javascript, .module]

    func appliesWhen(_ input: TransformInput) -> Bool {
        guard mayApply(to: input.path, language: input.language, facts: input.facts) else {
            return false
        }
        return input.bytes.containsSequence(Array("ancestorOrigins".utf8))
    }

    func apply(_ input: TransformInput) throws -> TransformOutput {
        let stream = TokenStream(bytes: input.bytes)
        var edits = EditList()

        var index = 0
        while index < stream.count {
            guard stream.identifier(index) == "ancestorOrigins",
                  index > 0,
                  stream.isPunctuator(index - 1, ".") || stream.isPunctuator(index - 1, "?."),
                  let chainStart = receiverChainStart(stream, before: index - 1),
                  let accessEnd = indexAccessEnd(stream, from: index + 1),
                  // Only the shape that can throw: an index read followed by a
                  // method call. A bare `ancestorOrigins[0]` assigned to a
                  // variable already tolerates `undefined`.
                  stream.isPunctuator(accessEnd + 1, "."),
                  let start = stream.range(at: chainStart),
                  let end = stream.range(at: accessEnd)
            else {
                index += 1
                continue
            }

            let range = start.lowerBound..<end.upperBound
            let original = String(decoding: input.bytes[range], as: UTF8.self)
            edits.replace(range, with: "(\(original) || \"\")")
            index = accessEnd + 1
        }

        return try edits.apply(to: input.bytes, file: input.path, transform: id, quirk: quirk)
    }

    /// The first token of the dotted identifier chain that ends just before
    /// `dot`. Walking back from the access, never forward from a pattern: a
    /// forward pattern over a multi-megabyte run of identifier bytes backtracks
    /// quadratically, which is how the old engine spent half an hour on one file.
    private func receiverChainStart(_ stream: TokenStream, before dot: Int) -> Int? {
        var cursor = dot - 1
        guard cursor >= 0, stream.kind(at: cursor) == .identifier else { return nil }
        while cursor >= 2 {
            let separator = cursor - 1
            guard stream.isPunctuator(separator, ".") || stream.isPunctuator(separator, "?."),
                  stream.kind(at: cursor - 2) == .identifier
            else { break }
            cursor -= 2
        }
        return cursor
    }

    /// Matches `[0]` or `?.[0]`; returns the index of the closing bracket.
    private func indexAccessEnd(_ stream: TokenStream, from index: Int) -> Int? {
        var cursor = index
        if stream.isPunctuator(cursor, "?.") { cursor += 1 }
        guard stream.isPunctuator(cursor, "["),
              stream.kind(at: cursor + 1) == .number,
              stream.text(at: cursor + 1) == "0",
              stream.isPunctuator(cursor + 2, "]")
        else { return nil }
        return cursor + 2
    }
}

// MARK: - §5.6 browser_specific_settings.gecko

/// A cross-browser bundle guards the container but not the block:
/// `manifest.browser_specific_settings && manifest.browser_specific_settings.gecko.update_url`.
/// On Chrome the `&&` short-circuits. The converter **adds**
/// `browser_specific_settings.safari` — the only place `strict_min_version` can
/// live — so after conversion the container exists with no `gecko` in it and the
/// read throws. At the top level of a background script that kills every
/// statement after it.
struct GeckoSettingsTransform: Transform {
    let id = TransformID("quirk.gecko-settings")
    let quirk = QuirkID("GECKO_SETTINGS")
    let languages: Set<ScriptLanguage> = [.javascript, .module]

    func appliesWhen(_ input: TransformInput) -> Bool {
        guard mayApply(to: input.path, language: input.language, facts: input.facts) else {
            return false
        }
        return input.bytes.containsSequence(Array("browser_specific_settings".utf8))
    }

    func apply(_ input: TransformInput) throws -> TransformOutput {
        let stream = TokenStream(bytes: input.bytes)
        var edits = EditList()

        var index = 0
        while index < stream.count {
            guard stream.identifier(index) == "browser_specific_settings" else {
                index += 1
                continue
            }

            var cursor = index + 1
            guard stream.isPunctuator(cursor, ".") || stream.isPunctuator(cursor, "?.") else {
                index += 1
                continue
            }
            cursor += 1
            guard stream.identifier(cursor) == "gecko" else {
                index += 1
                continue
            }
            cursor += 1

            // `(?!\?)` — already optional-chained, so a second pass is a no-op.
            guard stream.isPunctuator(cursor, "."), let range = stream.range(at: cursor) else {
                index = cursor
                continue
            }
            edits.replace(range, with: "?.")
            index = cursor + 1
        }

        return try edits.apply(to: input.bytes, file: input.path, transform: id, quirk: quirk)
    }
}

// MARK: - §5.7 top-level const/let in an isolated-world content script

/// Safari re-evaluates a `document_end`/`document_idle` content-script group a
/// second time into the same isolated world. The second evaluation dies at
/// declaration instantiation — "Can't create duplicate variable" — before any
/// line of the file runs, so no shim can stand in front of it. `var` redeclares
/// silently and keeps the binding global, which is what a group sharing one
/// world needs.
struct ContentScriptLexicalTransform: Transform {
    let id = TransformID("quirk.content-script-lexical")
    let quirk = QuirkID("CONTENT_SCRIPT_LEXICAL")
    let languages: Set<ScriptLanguage> = [.javascript]

    func appliesWhen(_ input: TransformInput) -> Bool {
        guard mayApply(to: input.path, language: input.language, facts: input.facts) else {
            return false
        }
        return input.bytes.containsSequence(Array("const".utf8))
            || input.bytes.containsSequence(Array("let".utf8))
    }

    /// Isolated-world content scripts only. A MAIN-world script shares the page's
    /// global, where a duplicate `const` is the page's problem and demoting it
    /// would change what the page sees.
    func mayApply(to path: String, language: ScriptLanguage, facts: ManifestFacts) -> Bool {
        languages.contains(language) && facts.isIsolatedContentScript(path)
    }

    func apply(_ input: TransformInput) throws -> TransformOutput {
        let stream = TokenStream(bytes: input.bytes)
        var edits = EditList()

        var braces = 0
        var parens = 0
        var brackets = 0

        for index in 0..<stream.count {
            if stream.isPunctuator(index, "{") { braces += 1; continue }
            if stream.isPunctuator(index, "}") { braces = max(0, braces - 1); continue }
            if stream.isPunctuator(index, "(") { parens += 1; continue }
            if stream.isPunctuator(index, ")") { parens = max(0, parens - 1); continue }
            if stream.isPunctuator(index, "[") { brackets += 1; continue }
            if stream.isPunctuator(index, "]") { brackets = max(0, brackets - 1); continue }

            // Top level only. A `const` inside a function or a block is already
            // scoped to that block and cannot collide across evaluations; a
            // `const` inside `for (…)` is a loop binding, not a declaration.
            guard braces == 0, parens == 0, brackets == 0 else { continue }
            guard stream.kind(at: index) == .keyword,
                  let keyword = stream.text(at: index),
                  keyword == "const" || keyword == "let"
            else { continue }

            // Must actually be a declaration: `const x`, `const {a}`, `const [a]`.
            let next = stream.kind(at: index + 1)
            guard next == .identifier
                || stream.isPunctuator(index + 1, "{")
                || stream.isPunctuator(index + 1, "[")
            else { continue }

            guard let range = stream.range(at: index) else { continue }
            edits.replace(range, with: "var")
        }

        return try edits.apply(to: input.bytes, file: input.path, transform: id, quirk: quirk)
    }
}
