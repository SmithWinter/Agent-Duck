import EngineManifest
import EngineReport
import EngineQuirks
import Foundation

/// Everything the run did, kept so the report can state it.
///
/// This exists because of C10: a change that is not recorded cannot be reported,
/// and a report built by re-reading the tree afterwards would miss exactly the
/// things worth knowing — which transform ran on which file, how many bytes it
/// moved, and whether the post-conditions actually ran. So the facts are captured
/// where they happen and the report is a view of them.
struct Ledger {
    private(set) var counts = Counts()
    private(set) var transforms: [ConversionReport.Transform] = []
    private(set) var issues: [ConversionReport.Issue] = []
    private(set) var degradations: [ConversionReport.Degradation] = []
    private(set) var unparsed: [ConversionReport.Unparsed] = []

    private var files: [String: (read: Bool, changed: Bool, diffBytes: Int)] = [:]
    private var checkedPaths: Set<String> = []
    private var unavailable: [ConversionReport.UnavailableParse] = []
    private var filesOverBudget: [String] = []
    private var secondRunChanges = 0
    private var parseCheckPassed = true
    private var idempotencyPassed = true
    private var diffBudgetPassed = true

    // MARK: - Files

    /// A file the pipeline looked at. `changed: false` is a fact worth keeping:
    /// it is the difference between "nothing needed doing" and "nobody looked".
    mutating func readFile(_ path: String) {
        var entry = files[path] ?? (read: false, changed: false, diffBytes: 0)
        entry.read = true
        files[path] = entry
    }

    private mutating func changedFile(_ path: String, diffBytes: Int) {
        var entry = files[path] ?? (read: false, changed: false, diffBytes: 0)
        entry.read = true
        entry.changed = true
        entry.diffBytes += diffBytes
        files[path] = entry
    }

    // MARK: - Issues

    mutating func record(_ issue: Issue) {
        let resolved = ConversionReport.Issue(
            severity: ConversionReport.Severity(rawValue: issue.severity.rawValue) ?? .info,
            category: issue.category,
            message: issue.message,
            file: issue.file,
            line: issue.line,
            autoFixed: issue.autoFixed,
            blocking: issue.blocking
        )
        issues.append(resolved)
        counts.issues += 1
        if resolved.blocking { counts.blockingIssues += 1 }
    }

    // MARK: - Transforms

    /// What the runner did to one file.
    enum Outcome {
        case changed(TransformOutput)
        case rejected(TransformRejection)
    }

    mutating func record(
        id: TransformID,
        quirk: QuirkID?,
        path: String,
        fileSize: Int,
        budget: Int,
        outcome: Outcome
    ) {
        switch outcome {
        case .changed(let output):
            counts.transforms += 1
            let diffBytes = output.changes.reduce(0) { $0 + $1.range.count }
            changedFile(path, diffBytes: diffBytes)
            checkedPaths.insert(path)

            for degradation in output.degradations {
                noteDegradation(
                    reason: degradation.reason,
                    detail: degradation.detail,
                    id: quirk?.rawValue ?? id.rawValue,
                    capability: id.rawValue,
                    path: path
                )
            }

            let status: ConversionReport.TransformStatus =
                output.degradations.isEmpty ? .applied : .degraded
            if status == .degraded { counts.degraded += 1 }

            transforms.append(
                entry(
                    id: id,
                    quirk: quirk,
                    status: status,
                    path: path,
                    fileSize: fileSize,
                    budget: budget,
                    diffBytes: diffBytes,
                    changes: output.changes,
                    postConditions: ConversionReport.TransformPostConditions(
                        parseCheck: output.degradations.contains {
                            $0.reason == Ledger.parseCheckUnavailable
                        } ? .unavailable : .pass,
                        idempotency: .pass,
                        diffBudget: .pass
                    )
                )
            )

        case .rejected(let rejection):
            counts.transforms += 1
            let postConditions: ConversionReport.TransformPostConditions
            switch rejection {
            case .doesNotParse:
                postConditions = .init(parseCheck: .fail, idempotency: .pass, diffBudget: .pass)
                parseCheckPassed = false
            case .notIdempotent(_, let changes):
                secondRunChanges = changes
                idempotencyPassed = false
                postConditions = .init(parseCheck: .pass, idempotency: .fail, diffBudget: .pass)
            case .diffBudgetExceeded:
                filesOverBudget.append(path)
                diffBudgetPassed = false
                postConditions = .init(parseCheck: .pass, idempotency: .pass, diffBudget: .fail)
            }

            transforms.append(
                entry(
                    id: id,
                    quirk: quirk,
                    status: .failed,
                    path: path,
                    fileSize: fileSize,
                    budget: budget,
                    diffBytes: 0,
                    changes: [],
                    postConditions: postConditions
                )
            )
        }
    }

    /// A manifest rewrite from the emit stage: the same change is a `transform`
    /// event on the wire and a row in the report, and both count toward
    /// `result.counts` (§10.8 of `docs/specs/engine-contract.md`).
    mutating func recordManifestChange(_ change: ManifestChange, fileSize: Int, budget: Int) {
        counts.transforms += 1
        let path = Manifest.fileName
        changedFile(path, diffBytes: change.diffBytes)
        let size = max(fileSize, 1)
        transforms.append(
            ConversionReport.Transform(
                id: change.id.rawValue,
                quirk: nil,
                status: .applied,
                files: [path],
                changes: [
                    ConversionReport.Span(
                        file: path,
                        range: 0..<change.diffBytes,
                        before: change.before.map { Pipeline.excerpt($0) } ?? "",
                        after: change.after.map { Pipeline.excerpt($0) } ?? ""
                    )
                ],
                diffFraction: Double(change.diffBytes) / Double(size),
                budgetFraction: Double(budget) / Double(size),
                diffBytes: change.diffBytes,
                postConditions: .init(parseCheck: .pass, idempotency: .pass, diffBudget: .pass)
            )
        )
    }

    /// A transform that ran and found nothing to do.
    ///
    /// §3.2 of the report spec requires it: a transform that decides the
    /// extension does not need it is a result, not an absence. One row per
    /// transform rather than per file, because the files it walked are the same
    /// fact repeated.
    mutating func recordSkipped(id: TransformID, quirk: QuirkID?, files paths: [String]) {
        guard !paths.isEmpty else { return }
        for path in paths { readFile(path) }
        transforms.append(
            ConversionReport.Transform(
                id: id.rawValue,
                quirk: quirk?.rawValue,
                status: .skipped,
                files: paths.sorted(),
                changes: [],
                diffFraction: 0,
                budgetFraction: 0,
                diffBytes: 0,
                postConditions: .init(parseCheck: .pass, idempotency: .pass, diffBudget: .pass)
            )
        )
    }

    private func entry(
        id: TransformID,
        quirk: QuirkID?,
        status: ConversionReport.TransformStatus,
        path: String,
        fileSize: Int,
        budget: Int,
        diffBytes: Int,
        changes: [Change],
        postConditions: ConversionReport.TransformPostConditions
    ) -> ConversionReport.Transform {
        let size = max(fileSize, 1)
        return ConversionReport.Transform(
            id: id.rawValue,
            quirk: quirk?.rawValue,
            status: status,
            files: [path],
            changes: changes.map { change in
                ConversionReport.Span(
                    file: change.file,
                    range: change.range,
                    before: Pipeline.excerpt(change.before),
                    after: Pipeline.excerpt(change.after)
                )
            },
            diffFraction: Double(diffBytes) / Double(size),
            budgetFraction: Double(budget) / Double(size),
            diffBytes: diffBytes,
            postConditions: postConditions
        )
    }

    // MARK: - Degradations

    static let parseCheckUnavailable = "PARSE_CHECK_UNAVAILABLE"

    private mutating func noteDegradation(
        reason: String,
        detail: String?,
        id: String,
        capability: String,
        path: String
    ) {
        if reason == Ledger.parseCheckUnavailable {
            let why = detail ?? "the file could not be parsed by JavaScriptCore"
            unavailable.append(.init(path: path, reason: why))
            unparsed.append(
                .init(path: path, reason: why, action: "left untouched")
            )
        }

        degradations.append(
            ConversionReport.Degradation(
                id: id,
                state: .degraded,
                confidence: .measured,
                capability: capability,
                symptom: detail ?? reason,
                files: [path],
                detail: "\(reason): \(detail ?? "no further detail")",
                userImpact: Ledger.userImpact(forReason: reason)
            )
        )
    }

    /// What the user will notice. Written out rather than derived: a degradation
    /// whose consequence nobody can state is a degradation nobody understood, and
    /// saying so is better than inventing one.
    static func userImpact(forReason reason: String) -> String {
        switch reason {
        case parseCheckUnavailable:
            return "Không quan sát được trực tiếp. File không bị sửa, nhưng cũng "
                + "không được xác nhận là còn hợp lệ."
        case "NATIVE_MESSAGING_CALL_UNSUPPORTED":
            return "Tính năng native messaging không hoạt động trong Safari; các lời "
                + "gọi tới native host bên thứ ba bị bỏ qua (no-op)."
        case "NATIVE_MESSAGING_CALL_NOT_REWRITABLE":
            return "Một số lời gọi native messaging không được chuyển đổi an toàn, "
                + "nên vẫn đi vào slot native của Chrome và có thể không hoạt động đúng trong Safari."
        default:
            return "Chưa xác định."
        }
    }

    // MARK: - Views

    var fileEntries: [ConversionReport.FileEntry] {
        files.keys.sorted().map { path in
            let entry = files[path] ?? (read: false, changed: false, diffBytes: 0)
            return ConversionReport.FileEntry(
                path: path,
                read: entry.read,
                changed: entry.changed,
                diffBytes: entry.diffBytes
            )
        }
    }

    var postConditions: ConversionReport.PostConditions {
        ConversionReport.PostConditions(
            parseCheck: .init(
                passed: parseCheckPassed,
                checked: checkedPaths.count,
                unavailable: unavailable
            ),
            idempotency: .init(passed: idempotencyPassed, secondRunChanges: secondRunChanges),
            diffBudget: .init(passed: diffBudgetPassed, filesOverBudget: filesOverBudget)
        )
    }
}

// MARK: - The stage

/// Stage 8: write the report, name it on the wire, and end the run.
///
/// Spec: `docs/architecture/pipeline.md` §Stage 8 and
/// `docs/specs/report-format.md`. Runs after verify, so the report can state what
/// was actually built and signed rather than what was intended.
struct ReportStage {
    let ledger: Ledger
    let input: String
    let manifest: Manifest
    let staged: URL
    let product: PackagedApp
    let verification: Verifier.Verification
    let startedAt: Date
    let directory: URL

    func write() throws -> ConversionReport.Written {
        try report().write(to: directory)
    }

    func report() -> ConversionReport {
        let finishedAt = Date()
        return ConversionReport(
            engine: .init(name: "vibeduck-engine", version: String(Contract.version)),
            run: .init(
                id: ReportStage.runID(startedAt),
                startedAt: ReportStage.timestamp(startedAt),
                durationMs: Int(finishedAt.timeIntervalSince(startedAt) * 1000),
                input: .init(
                    path: input,
                    kind: ReportStage.kind(of: input),
                    version: manifest.versionString,
                    manifestVersion: manifest.version.rawValue
                ),
                output: .init(
                    appPath: product.appPath,
                    bundleId: verification.bundleID,
                    signed: product.adhoc ? "adhoc" : "team"
                )
            ),
            files: ledger.fileEntries,
            transforms: ledger.transforms,
            issues: ledger.issues,
            permissions: permissions(),
            degradations: ledger.degradations,
            postConditions: ledger.postConditions,
            unparsed: ledger.unparsed,
            artifacts: artifacts()
        )
    }

    /// What the run produced, as the report lists it. The app and appex paths are
    /// absolute because they point at files the user owns (§2).
    private func artifacts() -> [ConversionReport.Artifact] {
        [
            .init(
                kind: .app,
                path: product.appPath,
                bundleID: verification.bundleID,
                signed: product.signed,
                adhoc: product.adhoc
            ),
            .init(
                kind: .appex,
                path: product.appexPath,
                bundleID: verification.appexBundleID,
                signed: product.signed,
                adhoc: product.adhoc
            ),
        ]
    }

    // MARK: - Permissions

    /// Compares the permissions that shipped with what the staged manifest asks
    /// for.
    ///
    /// Item sets, not field names: moving `https://example.com/*` from
    /// `permissions` to `host_permissions` grants nothing new and must not be
    /// reported as if it did. Gaining an item is widening; losing one is a
    /// dropped capability, and both are stated.
    private func permissions() -> ConversionReport.Permissions {
        guard let shipped = try? Manifest.load(from: staged) else {
            return ConversionReport.Permissions()
        }

        let before = ReportStage.permissionItems(of: manifest)
        let after = ReportStage.permissionItems(of: shipped)

        let widened = after.subtracting(before).sorted().map { item in
            ConversionReport.Widened(
                name: item,
                from: [],
                to: [item],
                confidence: .measured,
                reason: "manifest chuyển sang Safari khai báo quyền này."
            )
        }
        let dropped = before.subtracting(after).sorted().map { item in
            ConversionReport.Dropped(
                name: item,
                confidence: .measured,
                reason: "Safari không cung cấp quyền này."
            )
        }
        return ConversionReport.Permissions(widened: widened, dropped: dropped)
    }

    static func permissionItems(of manifest: Manifest) -> Set<String> {
        var items: Set<String> = []
        for list in [
            manifest.permissions,
            manifest.optionalPermissions,
            manifest.hostPermissions,
            manifest.optionalHostPermissions,
        ] {
            items.formUnion(list)
        }
        return items
    }

    // MARK: - Identity of the run

    static func kind(of input: String) -> String {
        var isDirectory: ObjCBool = false
        if FileManager.default.fileExists(atPath: input, isDirectory: &isDirectory),
           isDirectory.boolValue {
            return "directory"
        }
        let ext = (input as NSString).pathExtension.lowercased()
        return ext.isEmpty ? "file" : ext
    }

    /// Stable per run, derived from the start time: two conversions of the same
    /// extension in the same second would collide, and that is not worth a UUID
    /// in a document a person reads.
    static func runID(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.dateFormat = "yyyyMMdd'T'HHmmss"
        return formatter.string(from: date)
    }

    static func timestamp(_ date: Date) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.timeZone = TimeZone(identifier: "UTC")
        return formatter.string(from: date)
    }
}
