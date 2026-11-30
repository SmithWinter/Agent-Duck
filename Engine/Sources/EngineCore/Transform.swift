import EngineJSTokenizer
import EngineManifest
import EngineQuirks
import Foundation

/// A stable name for a transform. Dotted, like `quirk.gecko-settings`, so the
/// report reads as a path rather than as a sentence.
public struct TransformID: RawRepresentable, Hashable, Sendable, CustomStringConvertible {
    public let rawValue: String

    public init(rawValue: String) { self.rawValue = rawValue }
    public init(_ rawValue: String) { self.rawValue = rawValue }

    public var description: String { rawValue }
}

/// What a file is, for the purpose of deciding how to check it after a rewrite.
public enum ScriptLanguage: String, Sendable, Equatable, CaseIterable {
    case javascript
    case module
    case css
    case html
    case json

    /// `nil` for a file no transform touches. `.mjs` is a module: `import` and
    /// `export` are only legal there, and the parse check has to know.
    public static func detect(path: String) -> ScriptLanguage? {
        switch (path as NSString).pathExtension.lowercased() {
        case "js", "cjs": return .javascript
        case "mjs": return .module
        case "css": return .css
        case "html", "htm": return .html
        case "json": return .json
        default: return nil
        }
    }

    /// The language of a file, refined by its contents.
    ///
    /// A `.js` file with a top-level `import` or `export` is a module whatever
    /// its extension says. Treating it as a script makes `JSCheckScriptSyntax`
    /// reject every legitimate rewrite on it — a false failure that would block
    /// conversion of any modern extension.
    public static func detect(path: String, bytes: [UInt8]) -> ScriptLanguage? {
        guard let byExtension = detect(path: path) else { return nil }
        guard byExtension == .javascript else { return byExtension }
        return looksLikeModule(bytes) ? .module : .javascript
    }

    static func looksLikeModule(_ bytes: [UInt8]) -> Bool {
        // Cheap pre-filter: a file with neither word cannot be a module.
        guard bytes.containsSequence(Array("import".utf8))
            || bytes.containsSequence(Array("export".utf8))
        else { return false }

        let stream = TokenStream(bytes: bytes)
        var depth = 0
        for index in 0..<stream.count {
            if stream.isPunctuator(index, "{") { depth += 1; continue }
            if stream.isPunctuator(index, "}") { depth = max(0, depth - 1); continue }
            guard depth == 0, stream.kind(at: index) == .keyword else { continue }
            // `obj.import` is a property, not a declaration.
            if index > 0, stream.isPunctuator(index - 1, ".") { continue }

            switch stream.text(at: index) {
            case "export":
                return true
            case "import":
                // `import("x")` is dynamic import and legal in a script.
                if stream.isPunctuator(index + 1, "(") { continue }
                return true
            default:
                continue
            }
        }
        return false
    }
}

// MARK: - Facts

/// The part of the manifest a transform may read.
///
/// Not the whole manifest: a transform that can see every field will eventually
/// depend on one, and then a manifest change breaks a rewrite silently. These
/// are the four facts `transform-contract.md` §2 allows.
public struct ManifestFacts: Sendable, Equatable {
    public struct ContentScriptEntry: Sendable, Equatable {
        public let path: String
        public let world: String
        public let matches: [String]
    }

    public let manifestVersion: Int
    public let defaultLocale: String?
    public let contentScripts: [ContentScriptEntry]
    public let backgroundPaths: [String]
    public let backgroundType: String?

    public init(
        manifestVersion: Int = 3,
        defaultLocale: String? = nil,
        contentScripts: [ContentScriptEntry] = [],
        backgroundPaths: [String] = [],
        backgroundType: String? = nil
    ) {
        self.manifestVersion = manifestVersion
        self.defaultLocale = defaultLocale
        self.contentScripts = contentScripts
        self.backgroundPaths = backgroundPaths
        self.backgroundType = backgroundType
    }

    public init(manifest: Manifest) {
        self.manifestVersion = manifest.version.rawValue
        self.defaultLocale = manifest.defaultLocale
        self.contentScripts = manifest.contentScripts.flatMap { entry in
            entry.js.map {
                ContentScriptEntry(
                    path: ManifestFacts.normalise($0),
                    world: entry.isIsolatedWorld ? "ISOLATED" : "MAIN",
                    matches: entry.matches
                )
            }
        }
        var background: [String] = []
        if let worker = manifest.background?.serviceWorker {
            background.append(ManifestFacts.normalise(worker))
        }
        background += (manifest.background?.scripts ?? []).map(ManifestFacts.normalise)
        self.backgroundPaths = background
        self.backgroundType = manifest.background.map { entry in
            if entry.serviceWorker != nil { return "service_worker" }
            if entry.page != nil { return "page" }
            return "scripts"
        }
    }

    /// Manifest paths are written `js/a.js`, `./js/a.js` and `/js/a.js` in the
    /// wild. One spelling, so a lookup cannot miss.
    public static func normalise(_ path: String) -> String {
        var value = path
        while value.hasPrefix("./") { value.removeFirst(2) }
        while value.hasPrefix("/") { value.removeFirst() }
        return value
    }

    /// True when `path` is a content script that runs in the isolated world.
    ///
    /// The lexical-declaration quirk is isolated-world only: a MAIN-world script
    /// shares the page's global, where a duplicate `const` is the page's problem
    /// and demoting it would change what the page sees.
    public func isIsolatedContentScript(_ path: String) -> Bool {
        let target = ManifestFacts.normalise(path)
        return contentScripts.contains { $0.path == target && $0.world == "ISOLATED" }
    }

    public func isBackgroundScript(_ path: String) -> Bool {
        let target = ManifestFacts.normalise(path)
        return backgroundPaths.contains(target)
    }
}

// MARK: - Input and output

public struct TransformInput: Sendable {
    /// Relative to the staged root; also the key in the report.
    public let path: String
    public let bytes: [UInt8]
    public let language: ScriptLanguage
    public let facts: ManifestFacts

    public init(path: String, bytes: [UInt8], language: ScriptLanguage, facts: ManifestFacts) {
        self.path = path
        self.bytes = bytes
        self.language = language
        self.facts = facts
    }

    /// The same input with different bytes, for the idempotency pass.
    public func replacing(bytes: [UInt8]) -> TransformInput {
        TransformInput(path: path, bytes: bytes, language: language, facts: facts)
    }
}

/// One span a transform changed, with the reason.
public struct Change: Sendable, Equatable {
    public let file: String
    /// Byte offsets into the **input**.
    public let range: Range<Int>
    public let before: String
    public let after: String
    public let transform: TransformID
    /// The registry record that justified this rewrite. `nil` only for a
    /// transform that is not quirk-driven.
    public let quirk: QuirkID?

    public init(
        file: String,
        range: Range<Int>,
        before: String,
        after: String,
        transform: TransformID,
        quirk: QuirkID?
    ) {
        self.file = file
        self.range = range
        self.before = before
        self.after = after
        self.transform = transform
        self.quirk = quirk
    }
}

/// Something the transform could not fix. Reported as `status: degraded`, never
/// as a silent success — a lost feature with no event violates
/// `engine-contract.md` §1.4.
public struct Degradation: Sendable, Equatable {
    /// A reason code, not a sentence.
    public let reason: String
    public let detail: String?

    public init(reason: String, detail: String? = nil) {
        self.reason = reason
        self.detail = detail
    }
}

public struct TransformOutput: Sendable, Equatable {
    public let bytes: [UInt8]
    public let changes: [Change]
    public let degradations: [Degradation]

    public init(bytes: [UInt8], changes: [Change], degradations: [Degradation] = []) {
        self.bytes = bytes
        self.changes = changes
        self.degradations = degradations
    }

    public static func unchanged(_ input: TransformInput) -> TransformOutput {
        TransformOutput(bytes: input.bytes, changes: [])
    }
}

// MARK: - Post-conditions

/// The three checks every transform must declare, plus the budget it claims is
/// enough. `transform-contract.md` §3.
public enum PostCondition: Sendable, Equatable {
    case parses(ScriptLanguage)
    case idempotent
    case diffBudget(fraction: Double)
}

public enum TransformRejection: Error, Equatable {
    case doesNotParse(path: String, offset: Int)
    case notIdempotent(path: String, secondPassChanges: Int)
    /// `changed` and `budget` are carried so the `TRANSFORM_BUDGET_EXCEEDED`
    /// message template — `transform changed <n> bytes, budget <m>` — can be
    /// filled without recomputing anything.
    case diffBudgetExceeded(path: String, fraction: Double, changed: Int, budget: Int)
}

/// A transform that broke its own contract rather than failing a post-condition.
/// Separate from `TransformRejection` because the fix is different: a rejection
/// means "this rewrite is unsafe, skip it", a violation means "this transform is
/// broken, fix the code".
public enum TransformContractViolation: Error, Equatable {
    case unreportedChange(path: String)
    case missingPostConditions(id: TransformID, missing: [String])
    case budgetTooLarge(id: TransformID, fraction: Double)
    case duplicateID(TransformID)
    case noQuirkRecord(id: TransformID)
    /// Two edits claimed the same byte. Dropping one would ship an extension
    /// with a rewrite missing and report success, so this is a bug in the
    /// transform, not a property of the extension.
    case overlappingEdits(path: String, range: Range<Int>)
}

// MARK: - The protocol

/// A pure function on one file's bytes.
///
/// No I/O, no state, no dependence on call order. `apply` is called twice by the
/// runner — once for real, once to prove idempotency — so a transform that
/// remembers anything between calls fails its own post-condition.
public protocol Transform: Sendable {
    var id: TransformID { get }
    /// The languages this transform can rewrite. The planner uses it to build the
    /// plan without reading a byte of any file; `appliesWhen` narrows further.
    var languages: Set<ScriptLanguage> { get }
    /// Facts-only applicability: can this transform ever touch `path` in this
    /// extension? Content-free, so `plan` can answer it before staging.
    func mayApply(to path: String, language: ScriptLanguage, facts: ManifestFacts) -> Bool
    /// False means the runner does not call `apply` and the report says
    /// "not applicable". Cheaper than applying and finding no changes.
    func appliesWhen(_ input: TransformInput) -> Bool
    func apply(_ input: TransformInput) throws -> TransformOutput
    /// Must contain all three. The registry refuses a transform that does not.
    var postConditions: [PostCondition] { get }
}

extension Transform {
    /// The three mandatory post-conditions at the default 5% budget. A transform
    /// that needs a tighter budget overrides this; none may loosen it.
    ///
    /// The language in `.parses` is the transform's primary language. The runner
    /// checks against the actual file's language, because that is the only value
    /// that can be right for a transform that handles several.
    public var postConditions: [PostCondition] {
        [.parses(.javascript), .idempotent, .diffBudget(fraction: 0.05)]
    }

    public func mayApply(to path: String, language: ScriptLanguage, facts: ManifestFacts) -> Bool {
        languages.contains(language)
    }
}

// MARK: - Edits

/// Collects non-overlapping edits and applies them in one pass.
///
/// Every transform builds its output through this, so `bytes` and `changes`
/// cannot disagree: the change list is derived from the edits, not written
/// alongside them.
public struct EditList: Sendable {
    public struct Edit: Sendable {
        public let range: Range<Int>
        public let replacement: String

        public init(range: Range<Int>, replacement: String) {
            self.range = range
            self.replacement = replacement
        }
    }

    private var edits: [Edit] = []

    public init() {}

    public var isEmpty: Bool { edits.isEmpty }
    public var count: Int { edits.count }

    public mutating func replace(_ range: Range<Int>, with replacement: String) {
        edits.append(Edit(range: range, replacement: replacement))
    }

    /// Applies the edits left to right.
    ///
    /// An edit that starts before the previous one ended is a **contract
    /// violation**, not a warning: dropping it would ship an extension with a
    /// rewrite missing while the run reports success, which is the exact failure
    /// this engine exists to prevent. Two transforms overlapping is a plan bug;
    /// one transform overlapping itself is a bug in that transform. Either way
    /// the answer is to stop, not to guess.
    public func apply(
        to bytes: [UInt8],
        file: String,
        transform: TransformID,
        quirk: QuirkID?,
        degradations: [Degradation] = []
    ) throws -> TransformOutput {
        guard !edits.isEmpty else {
            return TransformOutput(bytes: bytes, changes: [], degradations: degradations)
        }

        // Tie-break on upperBound so an insertion (empty range) at an offset
        // sorts before a rewrite starting at the same offset, deterministically.
        let ordered = edits.sorted {
            ($0.range.lowerBound, $0.range.upperBound) < ($1.range.lowerBound, $1.range.upperBound)
        }
        var out: [UInt8] = []
        out.reserveCapacity(bytes.count)
        var changes: [Change] = []
        var cursor = 0

        for edit in ordered {
            guard edit.range.lowerBound >= cursor, edit.range.upperBound <= bytes.count else {
                throw TransformContractViolation.overlappingEdits(path: file, range: edit.range)
            }
            out += bytes[cursor..<edit.range.lowerBound]
            out += Array(edit.replacement.utf8)
            changes.append(
                Change(
                    file: file,
                    range: edit.range,
                    before: String(decoding: bytes[edit.range], as: UTF8.self),
                    after: edit.replacement,
                    transform: transform,
                    quirk: quirk
                )
            )
            cursor = edit.range.upperBound
        }
        out += bytes[cursor...]
        return TransformOutput(bytes: out, changes: changes, degradations: degradations)
    }
}

// MARK: - Directive prologue scanner

/// Returns the byte offset just past the directive prologue of a JavaScript file.
///
/// The directive prologue is the sequence of string-literal directives (like
/// "use strict") at the very beginning of a script, optionally preceded by a BOM
/// and/or a hashbang line. Code placed in front of a directive turns it into a
/// plain expression, which would quietly take a strict bundle out of strict mode;
/// a hashbang, conversely, must stay the first byte of the file, so it is scanned
/// past (not included in the prologue) and insertion happens after it.
///
/// This is the engine-local version adapted from
/// `Sources/Features/KeepSettings/BackgroundHookPatcher.swift`.
///
/// - Parameter bytes: The file bytes to scan.
/// - Returns: The offset where non-prologue code begins (after BOM, hashbang and
///   directives).
func directivePrologueEnd(_ bytes: [UInt8]) -> Int {
    let bomLength = bytes.starts(with: [0xEF, 0xBB, 0xBF]) ? 3 : 0
    var end = bomLength
    // A hashbang is only valid as the file's first bytes; consume the whole line
    // so inserted code lands after it, keeping `#!` at byte 0.
    if end + 1 < bytes.count, bytes[end] == UInt8(ascii: "#"), bytes[end + 1] == UInt8(ascii: "!") {
        var i = end + 2
        while i < bytes.count, bytes[i] != 0x0A, bytes[i] != 0x0D { i += 1 }
        // Consume the line terminator too, so inserted code starts on its own
        // line instead of extending the hashbang line (the kernel would read
        // the insertion as part of the interpreter path).
        if i < bytes.count {
            if bytes[i] == 0x0D, i + 1 < bytes.count, bytes[i + 1] == 0x0A { i += 2 } else { i += 1 }
        }
        end = i
    }
    while true {
        var i = skipSpaceAndComments(bytes, from: end, crossingLines: true)
        guard i < bytes.count, bytes[i] == UInt8(ascii: "\"") || bytes[i] == UInt8(ascii: "'") else { break }
        let quote = bytes[i]
        i += 1
        while i < bytes.count, bytes[i] != quote, bytes[i] != 0x0A, bytes[i] != 0x0D {
            i += bytes[i] == UInt8(ascii: "\\") ? 2 : 1
        }
        guard i < bytes.count, bytes[i] == quote else { break }
        i = skipSpaceAndComments(bytes, from: i + 1, crossingLines: false)
        if i < bytes.count, bytes[i] == UInt8(ascii: ";") {
            end = i + 1
        } else if i >= bytes.count || bytes[i] == 0x0A || bytes[i] == 0x0D {
            end = i
        } else {
            break
        }
    }
    return end
}

/// Skips whitespace, line terminators (when `crossingLines`), and comments.
///
/// - Parameters:
///   - bytes: The bytes to scan.
///   - start: Starting offset.
///   - crossingLines: Whether to cross line boundaries.
/// - Returns: The first offset at which a non-skipped byte is found.
func skipSpaceAndComments(_ bytes: [UInt8], from start: Int, crossingLines: Bool) -> Int {
    var i = start
    while i < bytes.count {
        switch bytes[i] {
        case 0x20, 0x09:
            i += 1
        case 0x0A where crossingLines, 0x0D where crossingLines:
            i += 1
        case UInt8(ascii: "/") where i + 1 < bytes.count && bytes[i + 1] == UInt8(ascii: "/"):
            while i < bytes.count, bytes[i] != 0x0A, bytes[i] != 0x0D { i += 1 }
        case UInt8(ascii: "/") where i + 1 < bytes.count && bytes[i + 1] == UInt8(ascii: "*"):
            i += 2
            while i + 1 < bytes.count, !(bytes[i] == UInt8(ascii: "*") && bytes[i + 1] == UInt8(ascii: "/")) {
                i += 1
            }
            i = min(i + 2, bytes.count)
        default:
            return i
        }
    }
    return i
}
