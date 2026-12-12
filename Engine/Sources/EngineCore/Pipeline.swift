import EngineArchive
import EngineManifest
import EngineReport
import EngineQuirks
import Foundation

/// Runs the stages in order.
///
/// All eight are implemented: `ingest`, `parse`, `model`, `plan`, `transform`,
/// `emit` (both halves), `verify` and `report`. The pipeline emits a phase only
/// when it actually reaches that stage, so a run that fails in packaging never
/// claims to have installed anything.
public struct Pipeline {
    private let emitter: Emitter
    private let workspace: URL
    private let launcher: ToolLauncher
    private let packaging: PackagingOptions
    /// Where `CONVERSION_REPORT.{json,md}` go. Outside the workspace by default
    /// because the workspace is deleted when the run ends, and the report is the
    /// only thing the user keeps.
    private let reportDirectory: URL

    /// `launcher` is the seam ADR 0003 keeps: one production implementation
    /// (`Subprocess.system`) and a substitute in tests, so nothing here spawns a
    /// real `xcodebuild`.
    public init(
        emitter: Emitter,
        workspace: URL,
        launcher: @escaping ToolLauncher = Subprocess.system,
        packaging: PackagingOptions = .default,
        reportDirectory: URL? = nil
    ) {
        self.emitter = emitter
        self.workspace = workspace
        self.launcher = launcher
        self.packaging = packaging
        self.reportDirectory = reportDirectory ?? workspace
    }

    public func run(input: String) throws {
        let startedAt = Date()
        var ledger = Ledger()
        let extensionRoot = workspace.appendingPathComponent("extension", isDirectory: true)

        // Stage 1 — ingest.
        emitter.emit(.phase(.extracting, detail: (input as NSString).lastPathComponent))
        do {
            try Archive.extract(at: input, to: extensionRoot.path)
        } catch let error as ArchiveError {
            throw Pipeline.failure(for: error, input: input)
        }

        // Stage 2 — parse.
        emitter.emit(.phase(.reading))
        // A zip of a folder puts manifest.json one level down; Chrome's own
        // archives put it at the root. Resolve once, then everything downstream
        // uses the real root.
        let root = Manifest.resolveRoot(extensionRoot)
        let manifest: Manifest
        do {
            manifest = try Manifest.load(from: root)
        } catch let error as ManifestLoadError {
            throw Pipeline.failure(for: error, input: input)
        }

        // Stage 3 — model. No phase of its own: the app has no phase for "build
        // the model", and inventing one would change `ConvertPhase`.
        let model = ExtensionModel(root: root, manifest: manifest)
        ledger.readFile("manifest.json")

        // Stage 4 — plan.
        let registry: TransformRegistry
        do {
            registry = try TransformRegistry.standard()
        } catch {
            throw EngineError(
                code: .internalError,
                message: "the transform registry is invalid",
                detail: "\(error)",
                phase: .staging
            )
        }

        let facts = ManifestFacts(manifest: manifest)
        let plan = Planner.plan(model: model, registry: registry)
        // Every file the planner looked at was read, changed or not. The report
        // has to be able to say so, which is why they are recorded here rather
        // than only where they are written.
        for path in Planner.candidateFiles(root: root) { ledger.readFile(path) }
        emitter.emit(
            .phase(.staging, detail: "\(plan.transformCount) transforms, \(plan.fileCount) files")
        )
        if plan.isEmpty {
            let issue = Issue(
                severity: .info,
                category: "plan",
                message: "no transform applies to this extension"
            )
            emitter.emit(.issue(issue))
            ledger.record(issue)
        }

        // Stage 5 — transform. No phase of its own: the app's ring is already at
        // `staging`, and the per-file `transform` events are the progress.
        try runTransforms(
            plan: plan,
            registry: registry,
            root: root,
            facts: facts,
            ledger: &ledger
        )

        // Stage 6 — emit, staging half: the rewritten tree plus the manifest
        // Chrome needed turned into the one Safari reads.
        let staged = try Emit(
            emitter: emitter,
            root: root,
            staged: workspace.appendingPathComponent(Emit.stagedDirectoryName, isDirectory: true)
        ).run(manifest: manifest, ledger: &ledger)

        // Stage 6 — emit, packaging half: packager, project patch, build, sign.
        // It emits `.packaging` itself, which is where that phase belongs: the
        // staging half reads and writes files, and calling it packaging would put
        // the app's ring one step ahead of the work.
        let product = try PackagingStage(
            options: packaging,
            emitter: emitter,
            launcher: launcher
        ).run(root: staged, workspace: workspace, model: model, ledger: &ledger)

        // Stage 7 — verify. The bundles were built and signed by the stage above;
        // this is the second opinion the spec insists on (`pipeline.md` §Stage 7:
        // "không tin kết quả của stage 6"), read from the bundles on disk with the
        // system's own tools. When `--install` was given, `product.appPath` is the
        // installed copy, so this verifies what the user will actually open.
        let verification = try Verifier(launcher: launcher).verify(
            app: URL(fileURLWithPath: product.appPath),
            appex: URL(fileURLWithPath: product.appexPath),
            expectedBundleID: product.bundleID
        )

        // The packager's copy puts the bundle where Safari can see it; Launch
        // Services still has to be told, or the extension never appears.
        if packaging.install {
            _ = try Installer.register(
                app: URL(fileURLWithPath: product.appPath),
                launcher: launcher
            )
        }

        // Stage 8 — report. Written before the `result` event, because the event
        // carries the path and a path to a file that does not exist yet would be
        // a lie the app acts on.
        let written: ConversionReport.Written
        do {
            written = try ReportStage(
                ledger: ledger,
                input: input,
                manifest: manifest,
                staged: staged,
                product: product,
                verification: verification,
                startedAt: startedAt,
                directory: reportDirectory
            ).write()
        } catch {
            throw EngineError(
                code: .reportWriteFailed,
                message: "could not write the report",
                detail: "\(error)",
                phase: .finishing
            )
        }

        emitter.emit(.artifact(Artifact(kind: .report, path: written.json.path)))
        emitter.emit(
            .result(
                Result(
                    appPath: product.appPath,
                    bundleID: verification.bundleID,
                    durationMs: Int(Date().timeIntervalSince(startedAt) * 1000),
                    counts: ledger.counts,
                    reportPath: written.json.path
                )
            )
        )
    }

    // MARK: - Transform stage

    /// Runs every planned transform over every planned file.
    ///
    /// A file is written only after `TransformRunner.run` returns, which is the
    /// structural half of "do not write what does not parse": the runner has no
    /// way to write. A rejected transform leaves the file's bytes untouched and
    /// is reported as `failed`; the run continues so the report lists every
    /// failure rather than only the first, and then fails.
    private func runTransforms(
        plan: Plan,
        registry: TransformRegistry,
        root: URL,
        facts: ManifestFacts,
        ledger: inout Ledger
    ) throws {
        let runner = TransformRunner()
        var firstFailure: EngineError?

        for entry in plan.entries where !entry.files.isEmpty {
            guard let transform = registry.transform(entry.transform) else { continue }
            let fraction = TransformRunner.declaredFraction(transform)
            var touchedAnything = false

            for path in entry.files {
                let url = root.appendingPathComponent(path)
                guard let data = try? Data(contentsOf: url) else { continue }
                let bytes = [UInt8](data)
                guard let language = ScriptLanguage.detect(path: path, bytes: bytes)
                else { continue }

                let input = TransformInput(
                    path: path,
                    bytes: bytes,
                    language: language,
                    facts: facts
                )
                let budget = TransformRunner.effectiveBudget(
                    fileSize: input.bytes.count,
                    fraction: fraction,
                    quirkBudget: entry.budgetBytes
                )

                do {
                    let output = try runner.run(
                        transform,
                        on: input,
                        quirkBudget: entry.budgetBytes
                    )
                    guard !output.changes.isEmpty else { continue }

                    try Data(output.bytes).write(to: url)

                    emitter.emit(
                        .transform(
                            TransformEvent(
                                id: entry.transform.rawValue,
                                file: path,
                                quirk: entry.quirk?.rawValue,
                                status: output.degradations.isEmpty ? .applied : .degraded,
                                reason: output.degradations.first?.reason,
                                before: output.changes.first.map { Pipeline.excerpt($0.before) },
                                after: output.changes.first.map { Pipeline.excerpt($0.after) },
                                diffBytes: output.changes.reduce(0) { $0 + $1.range.count },
                                budgetBytes: budget
                            )
                        )
                    )
                    touchedAnything = true
                    ledger.record(
                        id: entry.transform,
                        quirk: entry.quirk,
                        path: path,
                        fileSize: input.bytes.count,
                        budget: budget,
                        outcome: .changed(output)
                    )
                } catch let rejection as TransformRejection {
                    let error = Pipeline.failure(
                        for: rejection,
                        transform: entry.transform,
                        file: path
                    )
                    emitter.emit(
                        .transform(
                            TransformEvent(
                                id: entry.transform.rawValue,
                                file: path,
                                quirk: entry.quirk?.rawValue,
                                status: .failed,
                                reason: error.code.rawValue,
                                diffBytes: 0,
                                budgetBytes: budget
                            )
                        )
                    )
                    emitter.emit(.error(error))
                    if firstFailure == nil { firstFailure = error }
                    touchedAnything = true
                    ledger.record(
                        id: entry.transform,
                        quirk: entry.quirk,
                        path: path,
                        fileSize: input.bytes.count,
                        budget: budget,
                        outcome: .rejected(rejection)
                    )
                }
            }

            // A transform that decided the extension needs nothing from it is a
            // result, not an absence (§3.2). `skipped` is reported once for the
            // transform, not once per file it walked.
            if !touchedAnything {
                ledger.recordSkipped(
                    id: entry.transform,
                    quirk: entry.quirk,
                    files: entry.files
                )
            }
        }

        if let firstFailure { throw firstFailure }
    }

    /// The `before`/`after` a report carries. Wider than the event excerpt: the
    /// report is what a person reads to understand a change, so it keeps more of
    /// the span while still refusing to paste a minified bundle into a document.
    static func reportExcerpt(_ text: String, limit: Int = 400) -> String {
        text.count <= limit ? text : String(text.prefix(limit)) + "…"
    }

    /// `before` and `after` on the wire are excerpts, not whole spans: a change
    /// inside a minified bundle can be kilobytes, and the report is read by a
    /// person.
    static func excerpt(_ text: String, limit: Int = 120) -> String {
        text.count <= limit ? text : String(text.prefix(limit)) + "…"
    }

    // MARK: - Failure mapping

    static func failure(
        for rejection: TransformRejection,
        transform: TransformID,
        file: String
    ) -> EngineError {
        switch rejection {
        case .doesNotParse(let path, let offset):
            return EngineError(
                code: .parseCheckFailed,
                message: "transform broke \(path)",
                detail: "\(transform) at byte \(offset) in \(file)",
                phase: .staging
            )
        case .notIdempotent(let path, let secondPassChanges):
            return EngineError(
                code: .idempotencyFailed,
                message: "transform is not idempotent: \(transform)",
                detail: "\(path): second pass made \(secondPassChanges) change(s)",
                phase: .staging
            )
        case .diffBudgetExceeded(let path, let fraction, let changed, let budget):
            return EngineError(
                code: .transformBudgetExceeded,
                message: "transform changed \(changed) bytes, budget \(budget)",
                detail: "\(path): \(String(format: "%.1f", fraction * 100))% of the file",
                phase: .staging
            )
        }
    }

    /// Maps an archive failure onto the contract's error table.
    ///
    /// A missing file and an unreadable one are different problems for the user:
    /// one is "pick another file", the other is "this file is broken". The limits
    /// share `INPUT_UNREADABLE` because the contract has no code for "refused for
    /// size", and the numbers go in `detail` so the report still says why.
    static func failure(for error: ArchiveError, input: String) -> EngineError {
        switch error {
        case .notAnArchive, .truncated, .corrupt, .checksumMismatch,
             .unsupportedCompression, .unsupportedZip64, .unsupportedCrxVersion:
            return EngineError(
                code: .inputUnreadable,
                message: "cannot read the archive",
                detail: "\(input): \(error)",
                phase: .extracting
            )
        case .tooManyEntries(let limit, let found):
            return EngineError(
                code: .inputUnreadable,
                message: "cannot read the archive",
                detail: "\(input): \(found) entries, limit \(limit)",
                phase: .extracting
            )
        case .tooLarge(let limit, let found):
            return EngineError(
                code: .inputUnreadable,
                message: "cannot read the archive",
                detail: "\(input): \(found) bytes uncompressed, limit \(limit)",
                phase: .extracting
            )
        case .unsafePath(let path):
            return EngineError(
                code: .inputUnreadable,
                message: "cannot read the archive",
                detail: "\(input): unsafe path in archive: \(path)",
                phase: .extracting
            )
        case .symlink(let path):
            return EngineError(
                code: .inputUnreadable,
                message: "cannot read the archive",
                detail: "\(input): archive contains a symlink: \(path)",
                phase: .extracting
            )
        }
    }

    /// Maps a manifest failure onto the contract's error table.
    ///
    /// "No manifest" and "broken manifest" are `INPUT_UNSUPPORTED` and
    /// `MANIFEST_INVALID` respectively, because the app shows "choose another
    /// file" for one and "retry or report" for the other.
    static func failure(for error: ManifestLoadError, input: String) -> EngineError {
        switch error {
        case .missing(let root, let entries):
            let listing = entries.isEmpty
                ? "it is empty"
                : "it contains: " + entries.prefix(12).joined(separator: ", ")
                    + (entries.count > 12 ? ", … (\(entries.count) entries)" : "")
            return EngineError(
                code: .inputUnsupported,
                message: "not a browser extension",
                detail: "\(input): no manifest.json in \(root); \(listing)",
                phase: .reading
            )
        case .unreadable(let path):
            return EngineError(
                code: .inputUnreadable,
                message: "cannot read the archive",
                detail: "\(input): cannot read \(path)",
                phase: .reading
            )
        case .invalidJSON(let reason):
            return EngineError(
                code: .manifestInvalid,
                message: "manifest.json is not valid JSON",
                detail: "\(input): \(reason)",
                phase: .reading
            )
        case .invalid(.unsupportedVersion(let version)):
            return EngineError(
                code: .inputUnsupported,
                message: "not a browser extension",
                detail: "\(input): manifest_version is \(version.map(String.init) ?? "missing"), "
                    + "only 2 and 3 are supported",
                phase: .reading
            )
        case .invalid(let reason):
            return EngineError(
                code: .manifestInvalid,
                message: Self.sentence(for: reason),
                detail: "\(input): \(reason)",
                phase: .reading
            )
        }
    }

    /// What is wrong with a manifest that parsed but is not usable.
    ///
    /// Every one of these used to answer "manifest.json is not valid JSON",
    /// which is false the moment the file parses: an extension whose manifest
    /// carries no `version` sent its user hunting for a syntax error that is
    /// not there. The detail keeps the case name, as `ArchiveError` does, so a
    /// log still names the exact rejection.
    static func sentence(for reason: ManifestError) -> String {
        switch reason {
        case .notAnObject:
            return "manifest.json is not a JSON object"
        case .unsupportedVersion(let version):
            return "manifest_version is \(version.map(String.init) ?? "missing"), "
                + "only 2 and 3 are supported"
        case .missingField(let field):
            return "manifest.json has no \(field)"
        case .wrongType(let field, let expected):
            return "manifest.json's \(field) is not \(expected)"
        }
    }
}
