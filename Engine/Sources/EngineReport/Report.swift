import EngineManifest
import Foundation

/// The conversion report — the primary product of a run, not a log.
///
/// Spec: `docs/specs/report-format.md`. This type is the document itself: every
/// field is a value the engine measured, and nothing here is derived from prose.
///
/// Two forms, one source (§2): `json()` is the machine-readable copy the app
/// reads, `markdown()` is rendered from the same value, and the writer puts both
/// on disk. When the two disagree the JSON is right and the Markdown is the bug,
/// which is why the Markdown takes the report as input instead of being built
/// beside it.
///
/// Report is written **even when the run fails** (§2): a failed conversion still
/// has to say where it failed, so `run.output` is the only optional top-level
/// part.
public struct ConversionReport: Sendable {
    public var v: Int
    public var engine: Engine
    public var run: Run
    public var verdict: Verdict
    /// Every file the engine read, `changed: false` included. An unchanged file
    /// is proof it was looked at, not noise (§3.1).
    public var files: [FileEntry]
    /// Every transform that ran, `skipped` ones included (§3.2).
    public var transforms: [Transform]
    public var issues: [Issue]
    public var permissions: Permissions
    /// Every degradation, with the four-state vocabulary of
    /// `compatibility-model.md` §2 (§3.4).
    public var degradations: [Degradation]
    public var postConditions: PostConditions
    public var unparsed: [Unparsed]
    /// What the run produced. Not in §4.1's tree, and required by C10: the engine
    /// has to name the files it created, not only the changes it made.
    public var artifacts: [Artifact]

    public init(
        engine: Engine,
        run: Run,
        verdict: Verdict,
        files: [FileEntry],
        transforms: [Transform],
        issues: [Issue],
        permissions: Permissions,
        degradations: [Degradation],
        postConditions: PostConditions,
        unparsed: [Unparsed],
        artifacts: [Artifact],
        v: Int = 1
    ) {
        self.v = v
        self.engine = engine
        self.run = run
        self.verdict = verdict
        self.files = files
        self.transforms = transforms
        self.issues = issues
        self.permissions = permissions
        self.degradations = degradations
        self.postConditions = postConditions
        self.unparsed = unparsed
        self.artifacts = artifacts
    }
}

// MARK: - Vocabularies

extension ConversionReport {
    /// §3.5: two values, never a third. `inferred` has to read as a guess in both
    /// forms, in words — not in a colour and not in an icon.
    public enum Confidence: String, Sendable, Equatable {
        case measured
        case inferred
    }

    /// The transform vocabulary from `engine-contract.md` §3.3.
    public enum TransformStatus: String, Sendable, Equatable {
        case applied, skipped, degraded, failed
    }

    /// The degradation vocabulary from `compatibility-model.md` §2. `supported`
    /// is not a degradation and cannot appear here.
    public enum DegradationState: String, Sendable, Equatable {
        case shimmed, degraded, blocked
    }

    /// One of the three post-conditions. `unavailable` is not `pass`
    /// (`transform-contract.md` §6): it obliges a degradation.
    public enum PostCondition: String, Sendable, Equatable {
        case pass, fail, unavailable
    }

    public enum Severity: String, Sendable, Equatable {
        case error, warning, info
    }

    public enum ArtifactKind: String, Sendable, Equatable {
        case app, appex, report, log
    }
}

// MARK: - Document parts

extension ConversionReport {
    public struct Engine: Sendable, Equatable {
        public var name: String
        public var version: String

        public init(name: String, version: String) {
            self.name = name
            self.version = version
        }
    }

    public struct Input: Sendable, Equatable {
        /// Absolute: it points at a file on the user's machine (§2).
        public var path: String
        public var kind: String
        public var chromeId: String?
        public var version: String?
        public var manifestVersion: Int

        public init(
            path: String,
            kind: String,
            chromeId: String? = nil,
            version: String? = nil,
            manifestVersion: Int
        ) {
            self.path = path
            self.kind = kind
            self.chromeId = chromeId
            self.version = version
            self.manifestVersion = manifestVersion
        }
    }

    public struct Output: Sendable, Equatable {
        /// Absolute, because the app opens it (§2).
        public var appPath: String
        public var bundleId: String?
        /// `team`, `adhoc` or `none`.
        public var signed: String

        public init(appPath: String, bundleId: String?, signed: String) {
            self.appPath = appPath
            self.bundleId = bundleId
            self.signed = signed
        }
    }

    public struct Run: Sendable, Equatable {
        public var id: String
        public var startedAt: String
        public var durationMs: Int
        public var input: Input
        public var output: Output?

        public init(id: String, startedAt: String, durationMs: Int, input: Input, output: Output?) {
            self.id = id
            self.startedAt = startedAt
            self.durationMs = durationMs
            self.input = input
            self.output = output
        }
    }

    public struct Reason: Sendable, Equatable {
        public var code: String
        public var confidence: Confidence
        public var text: String

        public init(code: String, confidence: Confidence, text: String) {
            self.code = code
            self.confidence = confidence
            self.text = text
        }
    }

    public struct Verdict: Sendable, Equatable {
        public var convertible: Bool
        /// Must equal `degradations.count`; a mismatch makes the report invalid
        /// (§4.3), so the builder never sets it by hand.
        public var caveatCount: Int
        public var reasons: [Reason]

        public init(convertible: Bool, caveatCount: Int, reasons: [Reason]) {
            self.convertible = convertible
            self.caveatCount = caveatCount
            self.reasons = reasons
        }
    }

    public struct FileEntry: Sendable, Equatable {
        /// Relative to the extension, so the report can leave the machine (§2).
        public var path: String
        public var read: Bool
        public var changed: Bool
        public var diffBytes: Int

        public init(path: String, read: Bool, changed: Bool, diffBytes: Int) {
            self.path = path
            self.read = read
            self.changed = changed
            self.diffBytes = diffBytes
        }
    }

    /// A `Change` from `transform-contract.md` §2. The span is the transform's,
    /// never re-derived here.
    public struct Span: Sendable, Equatable {
        public var file: String
        public var range: Range<Int>
        public var before: String
        public var after: String

        public init(file: String, range: Range<Int>, before: String, after: String) {
            self.file = file
            self.range = range
            self.before = before
            self.after = after
        }
    }

    public struct TransformPostConditions: Sendable, Equatable {
        public var parseCheck: PostCondition
        public var idempotency: PostCondition
        public var diffBudget: PostCondition

        public init(
            parseCheck: PostCondition,
            idempotency: PostCondition,
            diffBudget: PostCondition
        ) {
            self.parseCheck = parseCheck
            self.idempotency = idempotency
            self.diffBudget = diffBudget
        }

        public var allPassed: Bool {
            parseCheck == .pass && idempotency == .pass && diffBudget == .pass
        }
    }

    public struct Transform: Sendable, Equatable {
        public var id: String
        public var quirk: String?
        public var status: TransformStatus
        public var confidence: Confidence
        public var files: [String]
        public var changes: [Span]
        public var diffFraction: Double
        public var budgetFraction: Double
        public var diffBytes: Int
        public var postConditions: TransformPostConditions

        public init(
            id: String,
            quirk: String? = nil,
            status: TransformStatus,
            confidence: Confidence = .measured,
            files: [String],
            changes: [Span],
            diffFraction: Double,
            budgetFraction: Double,
            diffBytes: Int,
            postConditions: TransformPostConditions
        ) {
            self.id = id
            self.quirk = quirk
            self.status = status
            self.confidence = confidence
            self.files = files
            self.changes = changes
            self.diffFraction = diffFraction
            self.budgetFraction = budgetFraction
            self.diffBytes = diffBytes
            self.postConditions = postConditions
        }
    }

    public struct Issue: Sendable, Equatable {
        public var severity: Severity
        public var category: String
        public var message: String
        public var file: String?
        public var line: Int?
        public var autoFixed: Bool
        public var blocking: Bool

        public init(
            severity: Severity,
            category: String,
            message: String,
            file: String? = nil,
            line: Int? = nil,
            autoFixed: Bool,
            blocking: Bool
        ) {
            self.severity = severity
            self.category = category
            self.message = message
            self.file = file
            self.line = line
            self.autoFixed = autoFixed
            self.blocking = blocking
        }
    }

    public struct Widened: Sendable, Equatable {
        public var name: String
        public var from: [String]
        public var to: [String]
        public var confidence: Confidence
        public var reason: String

        public init(name: String, from: [String], to: [String], confidence: Confidence, reason: String) {
            self.name = name
            self.from = from
            self.to = to
            self.confidence = confidence
            self.reason = reason
        }
    }

    public struct Dropped: Sendable, Equatable {
        public var name: String
        public var confidence: Confidence
        public var reason: String

        public init(name: String, confidence: Confidence, reason: String) {
            self.name = name
            self.confidence = confidence
            self.reason = reason
        }
    }

    public struct Permissions: Sendable, Equatable {
        public var widened: [Widened]
        public var dropped: [Dropped]

        public init(widened: [Widened] = [], dropped: [Dropped] = []) {
            self.widened = widened
            self.dropped = dropped
        }
    }

    public struct Degradation: Sendable, Equatable {
        public var id: String
        public var state: DegradationState
        public var confidence: Confidence
        public var capability: String
        public var symptom: String
        public var files: [String]
        public var detail: String
        public var userImpact: String
        public var mitigation: String?

        public init(
            id: String,
            state: DegradationState,
            confidence: Confidence,
            capability: String,
            symptom: String,
            files: [String],
            detail: String,
            userImpact: String,
            mitigation: String? = nil
        ) {
            self.id = id
            self.state = state
            self.confidence = confidence
            self.capability = capability
            self.symptom = symptom
            self.files = files
            self.detail = detail
            self.userImpact = userImpact
            self.mitigation = mitigation
        }
    }

    public struct UnavailableParse: Sendable, Equatable {
        public var path: String
        public var reason: String

        public init(path: String, reason: String) {
            self.path = path
            self.reason = reason
        }
    }

    public struct ParseCheckSummary: Sendable, Equatable {
        public var passed: Bool
        public var engine: String
        /// Files the check actually ran on. Not the files that were read: a file
        /// no transform changed has nothing to re-check, and counting it here
        /// would claim a verification that did not happen.
        public var checked: Int
        public var unavailable: [UnavailableParse]

        public init(passed: Bool, engine: String = "JavaScriptCore", checked: Int, unavailable: [UnavailableParse]) {
            self.passed = passed
            self.engine = engine
            self.checked = checked
            self.unavailable = unavailable
        }
    }

    public struct IdempotencySummary: Sendable, Equatable {
        public var passed: Bool
        public var secondRunChanges: Int

        public init(passed: Bool, secondRunChanges: Int) {
            self.passed = passed
            self.secondRunChanges = secondRunChanges
        }
    }

    public struct DiffBudgetSummary: Sendable, Equatable {
        public var passed: Bool
        public var filesOverBudget: [String]

        public init(passed: Bool, filesOverBudget: [String]) {
            self.passed = passed
            self.filesOverBudget = filesOverBudget
        }
    }

    public struct PostConditions: Sendable, Equatable {
        public var parseCheck: ParseCheckSummary
        public var idempotency: IdempotencySummary
        public var diffBudget: DiffBudgetSummary

        public init(
            parseCheck: ParseCheckSummary,
            idempotency: IdempotencySummary,
            diffBudget: DiffBudgetSummary
        ) {
            self.parseCheck = parseCheck
            self.idempotency = idempotency
            self.diffBudget = diffBudget
        }
    }

    public struct Unparsed: Sendable, Equatable {
        public var path: String
        public var reason: String
        public var action: String

        public init(path: String, reason: String, action: String) {
            self.path = path
            self.reason = reason
            self.action = action
        }
    }

    public struct Artifact: Sendable, Equatable {
        public var kind: ArtifactKind
        public var path: String
        public var bundleID: String?
        public var signed: Bool?
        public var adhoc: Bool?

        public init(
            kind: ArtifactKind,
            path: String,
            bundleID: String? = nil,
            signed: Bool? = nil,
            adhoc: Bool? = nil
        ) {
            self.kind = kind
            self.path = path
            self.bundleID = bundleID
            self.signed = signed
            self.adhoc = adhoc
        }
    }
}

// MARK: - Building from the ledger

extension ConversionReport {
    /// Assembles a report from facts the pipeline recorded while it ran.
    ///
    /// `caveatCount` and `convertible` are computed here rather than passed in:
    /// both are invariants of the document (§4.3), and a caller that could set
    /// them independently is a caller that can produce a report the app rejects.
    public init(
        engine: Engine,
        run: Run,
        files: [FileEntry],
        transforms: [Transform],
        issues: [Issue],
        permissions: Permissions,
        degradations: [Degradation],
        postConditions: PostConditions,
        unparsed: [Unparsed],
        artifacts: [Artifact],
        v: Int = 1
    ) {
        let failed = transforms.filter { $0.status == .failed }
        let blocking = issues.filter(\.blocking)

        var reasons: [Reason] = degradations.map { degradation in
            Reason(
                code: "degraded.\(degradation.id)",
                confidence: degradation.confidence,
                text: degradation.symptom
            )
        }
        for transform in failed {
            reasons.append(
                Reason(
                    code: "failed.\(transform.id)",
                    confidence: transform.confidence,
                    text: "Transform \(transform.id) bị huỷ: \(transform.files.joined(separator: ", "))."
                )
            )
        }
        for issue in blocking {
            reasons.append(
                Reason(
                    code: "blocking.\(issue.category)",
                    confidence: .measured,
                    text: issue.message
                )
            )
        }

        let verdict = Verdict(
            convertible: failed.isEmpty && blocking.isEmpty,
            caveatCount: degradations.count,
            reasons: reasons
        )

        self.init(
            engine: engine,
            run: run,
            verdict: verdict,
            files: files,
            transforms: transforms,
            issues: issues,
            permissions: permissions,
            degradations: degradations,
            postConditions: postConditions,
            unparsed: unparsed,
            artifacts: artifacts,
            v: v
        )
    }
}

// MARK: - Machine-readable form

/// A JSON object under construction.
///
/// `JSONObject` lives in `EngineCore`, which depends on this module — the report
/// cannot import it back. So the document is written through this, four
/// overloads and the same rule: `nil` appends nothing, because a field that is
/// absent and a field that is `null` mean different things to the app.
private struct Fields: Sendable {
    private var pairs: [(String, JSONValue)] = []

    init() {}

    @discardableResult
    mutating func field(_ name: String, _ value: String?) -> Self {
        if let value { pairs.append((name, .string(value))) }
        return self
    }

    @discardableResult
    mutating func field(_ name: String, _ value: Int?) -> Self {
        if let value { pairs.append((name, .int(value))) }
        return self
    }

    @discardableResult
    mutating func field(_ name: String, _ value: Bool?) -> Self {
        if let value { pairs.append((name, .bool(value))) }
        return self
    }

    @discardableResult
    mutating func field(_ name: String, _ value: JSONValue?) -> Self {
        if let value { pairs.append((name, value)) }
        return self
    }

    var value: JSONValue { .object(pairs) }
}

extension ConversionReport {
    public func json() -> JSONValue {
        var root = Fields()
        root.field("v", v)

        var engineObject = Fields()
        engineObject.field("name", engine.name)
        engineObject.field("version", engine.version)
        root.field("engine", engineObject.value)

        root.field("run", run.json())
        root.field("verdict", verdict.json())
        root.field("files", .array(files.map { $0.json() }))
        root.field("transforms", .array(transforms.map { $0.json() }))
        root.field("issues", .array(issues.map { $0.json() }))
        root.field("permissions", permissions.json())
        root.field("degradations", .array(degradations.map { $0.json() }))
        root.field("postConditions", postConditions.json())
        root.field("unparsed", .array(unparsed.map { $0.json() }))
        root.field("artifacts", .array(artifacts.map { $0.json() }))
        return root.value
    }
}

extension ConversionReport.Run {
    func json() -> JSONValue {
        var object = Fields()
        object.field("id", id)
        object.field("startedAt", startedAt)
        object.field("durationMs", durationMs)

        var inputObject = Fields()
        inputObject.field("path", input.path)
        inputObject.field("kind", input.kind)
        inputObject.field("chromeId", input.chromeId)
        inputObject.field("version", input.version)
        inputObject.field("manifestVersion", input.manifestVersion)
        object.field("input", inputObject.value)

        if let output {
            var outputObject = Fields()
            outputObject.field("appPath", output.appPath)
            outputObject.field("bundleId", output.bundleId)
            outputObject.field("signed", output.signed)
            object.field("output", outputObject.value)
        }
        return object.value
    }
}

extension ConversionReport.Verdict {
    func json() -> JSONValue {
        var object = Fields()
        object.field("convertible", convertible)
        object.field("caveatCount", caveatCount)
        object.field(
            "reasons",
            .array(
                reasons.map { reason in
                    var item = Fields()
                    item.field("code", reason.code)
                    item.field("confidence", reason.confidence.rawValue)
                    item.field("text", reason.text)
                    return item.value
                }
            )
        )
        return object.value
    }
}

extension ConversionReport.FileEntry {
    func json() -> JSONValue {
        var object = Fields()
        object.field("path", path)
        object.field("read", read)
        object.field("changed", changed)
        object.field("diffBytes", diffBytes)
        return object.value
    }
}

extension ConversionReport.Span {
    func json() -> JSONValue {
        var object = Fields()
        object.field("file", file)
        object.field("range", .array([.int(range.lowerBound), .int(range.upperBound)]))
        object.field("before", before)
        object.field("after", after)
        return object.value
    }
}

extension ConversionReport.TransformPostConditions {
    func json() -> JSONValue {
        var object = Fields()
        object.field("parseCheck", parseCheck.rawValue)
        object.field("idempotency", idempotency.rawValue)
        object.field("diffBudget", diffBudget.rawValue)
        return object.value
    }
}

extension ConversionReport.Transform {
    func json() -> JSONValue {
        var object = Fields()
        object.field("id", id)
        object.field("quirk", quirk)
        object.field("status", status.rawValue)
        object.field("confidence", confidence.rawValue)
        object.field("files", .array(files.map { .string($0) }))
        object.field("changes", .array(changes.map { $0.json() }))
        object.field("diffFraction", .double(diffFraction))
        object.field("budgetFraction", .double(budgetFraction))
        object.field("diffBytes", diffBytes)
        object.field("postConditions", postConditions.json())
        return object.value
    }
}

extension ConversionReport.Issue {
    func json() -> JSONValue {
        var object = Fields()
        object.field("severity", severity.rawValue)
        object.field("category", category)
        object.field("message", message)
        object.field("file", file)
        object.field("line", line)
        object.field("autoFixed", autoFixed)
        object.field("blocking", blocking)
        return object.value
    }
}

extension ConversionReport.Permissions {
    func json() -> JSONValue {
        var object = Fields()
        object.field(
            "widened",
            .array(
                widened.map { item in
                    var entry = Fields()
                    entry.field("name", item.name)
                    entry.field("from", .array(item.from.map { .string($0) }))
                    entry.field("to", .array(item.to.map { .string($0) }))
                    entry.field("confidence", item.confidence.rawValue)
                    entry.field("reason", item.reason)
                    return entry.value
                }
            )
        )
        object.field(
            "dropped",
            .array(
                dropped.map { item in
                    var entry = Fields()
                    entry.field("name", item.name)
                    entry.field("confidence", item.confidence.rawValue)
                    entry.field("reason", item.reason)
                    return entry.value
                }
            )
        )
        return object.value
    }
}

extension ConversionReport.Degradation {
    func json() -> JSONValue {
        var object = Fields()
        object.field("id", id)
        object.field("state", state.rawValue)
        object.field("confidence", confidence.rawValue)
        object.field("capability", capability)
        object.field("symptom", symptom)
        object.field("files", .array(files.map { .string($0) }))
        object.field("detail", detail)
        object.field("userImpact", userImpact)
        object.field("mitigation", mitigation)
        return object.value
    }
}

extension ConversionReport.PostConditions {
    func json() -> JSONValue {
        var object = Fields()

        var parse = Fields()
        parse.field("passed", parseCheck.passed)
        parse.field("engine", parseCheck.engine)
        parse.field("checked", parseCheck.checked)
        parse.field(
            "unavailable",
            .array(
                parseCheck.unavailable.map { item in
                    var entry = Fields()
                    entry.field("path", item.path)
                    entry.field("reason", item.reason)
                    return entry.value
                }
            )
        )
        object.field("parseCheck", parse.value)

        var idempotency = Fields()
        idempotency.field("passed", self.idempotency.passed)
        idempotency.field("secondRunChanges", self.idempotency.secondRunChanges)
        object.field("idempotency", idempotency.value)

        var budget = Fields()
        budget.field("passed", diffBudget.passed)
        budget.field(
            "filesOverBudget",
            .array(diffBudget.filesOverBudget.map { .string($0) })
        )
        object.field("diffBudget", budget.value)

        return object.value
    }
}

extension ConversionReport.Unparsed {
    func json() -> JSONValue {
        var object = Fields()
        object.field("path", path)
        object.field("reason", reason)
        object.field("action", action)
        return object.value
    }
}

extension ConversionReport.Artifact {
    func json() -> JSONValue {
        var object = Fields()
        object.field("kind", kind.rawValue)
        object.field("path", path)
        object.field("bundleID", bundleID)
        object.field("signed", signed)
        object.field("adhoc", adhoc)
        return object.value
    }
}

// MARK: - Human-readable form

extension ConversionReport {
    /// §5's template, rendered from the same value `json()` walks.
    ///
    /// Three rules it must not break: the conclusion is the first line, never the
    /// last; `inferred` always carries the word **phỏng đoán** in bold; and every
    /// degradation has a "Bạn sẽ thấy" line — the observable consequence, not the
    /// term. Nothing is truncated: length is handled with headings, not by
    /// dropping sections.
    public func markdown() -> String {
        var lines: [String] = []

        lines.append("# \(title) → Safari")
        lines.append("")
        lines.append(verdictLine)
        lines.append("")
        lines.append(contentsOf: summaryBullets)
        lines.append("")
        lines.append(contentsOf: transformSection)
        lines.append("")
        lines.append(contentsOf: permissionSection)
        lines.append("")
        lines.append(contentsOf: degradationSection)
        lines.append("")
        lines.append(contentsOf: artifactSection)
        lines.append("")
        lines.append(contentsOf: selfCheckSection)
        lines.append("")
        return lines.joined(separator: "\n")
    }

    /// "Foo 2.4.1" — what the extension calls itself, so the report is
    /// identifiable without the input path.
    var title: String {
        let path = (run.input.path as NSString).lastPathComponent
        let stem = (path as NSString).deletingPathExtension
        return run.input.version.map { "\(stem) \($0)" } ?? stem
    }

    var verdictLine: String {
        if verdict.convertible {
            return "**Convert được, kèm \(verdict.caveatCount) caveat.**"
        }
        return "**Không convert được.**"
    }

    var summaryBullets: [String] {
        var bullets: [String] = []

        let applied = transforms.filter { $0.status == .applied }
        let skipped = transforms.filter { $0.status == .skipped }
        bullets.append("- \(applied.count) transform đã chạy (\(skipped.count) không đổi gì)")

        bullets.append(
            "- \(permissions.widened.count) permission bị nới, \(permissions.dropped.count) bị bỏ"
        )

        let byState = Dictionary(grouping: degradations, by: \.state)
        let detail = [
            ConversionReport.DegradationState.degraded,
            .blocked,
            .shimmed,
        ]
        .map { "\(byState[$0]?.count ?? 0) \($0.rawValue)" }
        .joined(separator: ", ")
        bullets.append("- \(degradations.count) degradation: \(detail)")

        let inferred = degradations.filter { $0.confidence == .inferred }.count
        if inferred > 0 {
            bullets.append("- \(inferred) trong \(degradations.count) degradation là **phỏng đoán**, chưa đo")
        }

        return bullets
    }

    var transformSection: [String] {
        var lines = ["## Thay đổi đã thực hiện", ""]
        guard !transforms.isEmpty else {
            return lines + ["Không transform nào áp dụng cho extension này."]
        }

        lines.append("| Transform | File | Byte | Trạng thái | Độ tin cậy |")
        lines.append("|---|---|---|---|---|")

        for transform in transforms {
            let files = transform.files.isEmpty ? "—" : transform.files.joined(separator: ", ")
            let span = transform.changes.first.map { "\($0.range.lowerBound)–\($0.range.upperBound)" }
                ?? "—"
            lines.append(
                "| \(transform.id) | \(files) | \(span) | \(transform.status.rawValue) | \(transform.confidence.label) |"
            )
        }

        let changes = transforms.flatMap(\.changes)
        if !changes.isEmpty {
            lines.append("")
            lines.append("### Chi tiết thay đổi")
            for change in changes {
                lines.append("")
                lines.append("`\(change.file)` byte \(change.range.lowerBound)–\(change.range.upperBound)")
                lines.append("")
                lines.append("- trước: `\(change.before)`")
                lines.append("- sau: `\(change.after)`")
            }
        }
        return lines
    }

    var permissionSection: [String] {
        var lines = ["## Permission", ""]
        if permissions.widened.isEmpty && permissions.dropped.isEmpty {
            return lines + ["Không permission nào bị nới hoặc bị bỏ."]
        }

        for item in permissions.widened {
            lines.append(
                "**Bị nới:** `\(item.name)` từ `\(item.from.joined(separator: ", "))` "
                    + "thành `\(item.to.joined(separator: ", "))` — \(item.reason)"
            )
            lines.append("")
        }
        for item in permissions.dropped {
            lines.append("**Bị bỏ:** `\(item.name)` — \(item.reason)")
            lines.append("")
        }
        if lines.last == "" { lines.removeLast() }
        return lines
    }

    var degradationSection: [String] {
        var lines = ["## Degradation", ""]
        guard !degradations.isEmpty else {
            return lines + ["Không tính năng nào bị giảm chức năng."]
        }

        for degradation in degradations {
            let guess = degradation.confidence == .inferred ? " (**phỏng đoán**)" : ""
            lines.append("### \(degradation.state.rawValue) — \(degradation.capability)\(guess)")
            lines.append(degradation.symptom)
            lines.append(degradation.detail)
            if !degradation.files.isEmpty {
                lines.append("File: \(degradation.files.map { "`\($0)`" }.joined(separator: ", "))")
            }
            lines.append("*Bạn sẽ thấy:* \(degradation.userImpact)")
            if let mitigation = degradation.mitigation {
                lines.append("*Đã làm được:* \(mitigation)")
            }
            lines.append("")
        }
        if lines.last == "" { lines.removeLast() }
        return lines
    }

    var artifactSection: [String] {
        var lines = ["## Sản phẩm", ""]
        guard !artifacts.isEmpty else {
            return lines + ["Run này không tạo ra sản phẩm nào."]
        }
        for artifact in artifacts {
            var line = "- `\(artifact.kind.rawValue)` — `\(artifact.path)`"
            if let bundleID = artifact.bundleID {
                line += ", bundle id `\(bundleID)`"
            }
            if artifact.signed == true {
                line += artifact.adhoc == true ? ", ký ad-hoc" : ", ký bằng team"
            }
            lines.append(line)
        }
        return lines
    }

    var selfCheckSection: [String] {
        var lines = ["## Tự kiểm", ""]

        let parse = postConditions.parseCheck
        var parseLine = "- Parse check: \(parse.passed ? "đạt" : "hỏng"), \(parse.checked) file"
        if !parse.unavailable.isEmpty {
            parseLine += " (\(parse.unavailable.count) file không kiểm được)"
        }
        lines.append(parseLine)

        let idempotency = postConditions.idempotency
        lines.append(
            "- Idempotency: \(idempotency.passed ? "đạt" : "hỏng"), "
                + "chạy lần hai đổi \(idempotency.secondRunChanges) chỗ"
        )

        let budget = postConditions.diffBudget
        let highest = transforms.filter { $0.status == .applied }.map(\.diffFraction).max() ?? 0
        let ceiling = transforms.filter { $0.status == .applied }.map(\.budgetFraction).max() ?? 0
        var budgetLine = "- Diff budget: \(budget.passed ? "đạt" : "hỏng"), cao nhất "
            + "\(ConversionReport.percent(highest)) trên trần \(ConversionReport.percent(ceiling))"
        if !budget.filesOverBudget.isEmpty {
            budgetLine += " — vượt ở \(budget.filesOverBudget.joined(separator: ", "))"
        }
        lines.append(budgetLine)

        if !unparsed.isEmpty {
            lines.append("")
            lines.append("Không phân tích được:")
            for item in unparsed {
                lines.append("- `\(item.path)`: \(item.reason) — \(item.action)")
            }
        }

        return lines
    }

    static func percent(_ fraction: Double) -> String {
        String(format: "%.1f%%", fraction * 100)
    }
}

extension ConversionReport.Confidence {
    /// The words §5 fixes: `measured` prints as "đã đo", `inferred` as
    /// "**phỏng đoán**". No colour, no icon.
    var label: String {
        switch self {
        case .measured: return "đã đo"
        case .inferred: return "**phỏng đoán**"
        }
    }
}

// MARK: - Writing

public enum ReportWriteError: Error, CustomStringConvertible {
    case couldNotWrite(path: String, reason: String)

    public var description: String {
        switch self {
        case .couldNotWrite(let path, let reason): return "\(path): \(reason)"
        }
    }
}

extension ConversionReport {
    /// Both forms, side by side, same stem (§2).
    public struct Written: Sendable, Equatable {
        public let json: URL
        public let markdown: URL

        public init(json: URL, markdown: URL) {
            self.json = json
            self.markdown = markdown
        }
    }

    /// The file name, without extension. The app reads `reportPath` from the
    /// `result` event, so the name is the engine's choice; a constant one makes
    /// two runs easy to diff.
    public static let baseName = "CONVERSION_REPORT"

    /// Writes `<directory>/CONVERSION_REPORT.json` and `.md`.
    ///
    /// Writes are atomic: a half-written report is worse than none, because the
    /// app would read a truncated document and call it a successful conversion.
    public func write(
        to directory: URL,
        fileManager: FileManager = .default,
        baseName: String = ConversionReport.baseName
    ) throws -> Written {
        let jsonURL = directory.appendingPathComponent("\(baseName).json")
        let markdownURL = directory.appendingPathComponent("\(baseName).md")

        do {
            try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        } catch {
            throw ReportWriteError.couldNotWrite(path: directory.path, reason: "\(error)")
        }

        try writeAtomically(json().serialized() + "\n", to: jsonURL)
        try writeAtomically(markdown(), to: markdownURL)
        return Written(json: jsonURL, markdown: markdownURL)
    }

    private func writeAtomically(_ text: String, to url: URL) throws {
        guard let data = text.data(using: .utf8) else {
            throw ReportWriteError.couldNotWrite(path: url.path, reason: "not UTF-8 encodable")
        }
        do {
            try data.write(to: url, options: .atomic)
        } catch {
            throw ReportWriteError.couldNotWrite(path: url.path, reason: "\(error)")
        }
    }
}
