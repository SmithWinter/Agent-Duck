import EngineManifest
import Foundation

/// Stage 6 of `docs/architecture/pipeline.md`, first half: the tree the transform
/// stage left behind, plus the manifest Chrome needed rewritten into the one
/// Safari reads, written into `workspace/staged`.
///
/// The second half of the stage — `.appex`, `.app`,
/// `safari-web-extension-packager`, signing — is not built yet. This type stops
/// where staging stops and says nothing about a bundle, because a run that
/// claimed to have built one would be the exact failure the contract's
/// `CONVERSION_INCOMPLETE` exists to prevent.
struct Emit {
    static let stagedDirectoryName = "staged"

    private let emitter: Emitter
    private let root: URL
    private let staged: URL

    init(emitter: Emitter, root: URL, staged: URL) {
        self.emitter = emitter
        self.root = root
        self.staged = staged
    }

    /// Writes the staged tree and returns its root, so the caller hands the same
    /// path to the verify stage instead of rebuilding it.
    @discardableResult
    func run(manifest: Manifest, ledger: inout Ledger) throws -> URL {
        let rewrite = ManifestTransform.apply(manifest)
        // Same budget rule as a file transform, measured on the manifest itself:
        // one number for "how much of this file may be rewritten" across the
        // whole pipeline.
        let budget = TransformRunner.effectiveBudget(
            fileSize: manifestBytes().count,
            fraction: TransformRunner.maximumBudgetFraction,
            quirkBudget: nil
        )

        try prepareDirectory()
        let skipped = try copyTree()
        try writeManifest(rewrite.document)

        for change in rewrite.changes {
            emitter.emit(.transform(TransformEvent(
                id: change.id.rawValue,
                file: Manifest.fileName,
                status: .applied,
                before: change.before.map { Pipeline.excerpt($0) },
                after: change.after.map { Pipeline.excerpt($0) },
                diffBytes: change.diffBytes,
                budgetBytes: budget
            )))
            // The wire event and the report row are the same fact (§10.8:
            // `result.counts` must equal the events emitted, and the report
            // must list every transform that ran), so both are recorded here.
            ledger.recordManifestChange(change, fileSize: manifestBytes().count, budget: budget)
        }
        for issue in rewrite.issues {
            emitter.emit(.issue(issue))
            ledger.record(issue)
        }
        if !skipped.isEmpty {
            let issue = Issue(
                severity: .info,
                category: "emit",
                message: "left \(skipped.count) development "
                    + (skipped.count == 1 ? "path" : "paths")
                    + " out of the staged extension",
                file: skipped.prefix(4).joined(separator: ", ")
            )
            emitter.emit(.issue(issue))
            ledger.record(issue)
        }

        // Last, because a broken tree must still produce the events above: the
        // report says what was rewritten even when the run then fails.
        try checkReferencedPaths(in: try loadStagedManifest(), ledger: &ledger)
        return staged
    }

    // MARK: - Writing

    private func manifestBytes() -> [UInt8] {
        guard let data = try? Data(contentsOf: root.appendingPathComponent(Manifest.fileName))
        else { return [] }
        return [UInt8](data)
    }

    /// The staged tree is rebuilt from scratch, so a second run over the same
    /// workspace cannot keep a file the first run left behind.
    private func prepareDirectory() throws {
        try? FileManager.default.removeItem(at: staged)
        try createDirectory(staged)
    }

    /// Copies the extracted tree, and returns the paths it left out.
    ///
    /// Everything is copied, named by the manifest or not: a bundle can load a
    /// file the manifest never mentions, and a file that goes missing here fails
    /// inside Safari with no error anywhere. The exceptions are the three
    /// directories that are never part of a shipped extension — `node_modules` is
    /// development cruft, `__MACOSX` is what Finder adds to a zip, `.git` is a
    /// repository — plus Finder's `.DS_Store`.
    private func copyTree() throws -> [String] {
        let manager = FileManager.default
        guard let walker = manager.enumerator(
            at: root,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: []
        ) else {
            throw EngineError(
                code: .internalError,
                message: "cannot read the extracted extension",
                detail: root.path,
                phase: .packaging
            )
        }

        let rootPath = root.standardizedFileURL.path
        var skipped: [String] = []

        for case let url as URL in walker {
            let full = url.standardizedFileURL.path
            guard full.hasPrefix(rootPath + "/") else { continue }
            let relative = String(full.dropFirst(rootPath.count + 1))
            let name = url.lastPathComponent
            let isDirectory = (try? url.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory ?? false

            if isDirectory {
                if Planner.skippedDirectories.contains(name) {
                    skipped.append(relative + "/")
                    walker.skipDescendants()
                    continue
                }
                try createDirectory(staged.appendingPathComponent(relative))
                continue
            }

            if name == ".DS_Store" {
                skipped.append(relative)
                continue
            }

            let destination = staged.appendingPathComponent(relative)
            try createDirectory(destination.deletingLastPathComponent())
            do {
                try manager.copyItem(at: url, to: destination)
            } catch {
                throw EngineError(
                    code: .internalError,
                    message: "cannot stage \(relative)",
                    detail: "\(error)",
                    phase: .packaging
                )
            }
        }

        return skipped
    }

    /// One line plus a newline: the manifest has to survive a diff and a `cat` as
    /// well as a parse, and `JSONValue` writes one stable key order.
    private func writeManifest(_ document: JSONValue) throws {
        let url = staged.appendingPathComponent(Manifest.fileName)
        do {
            try Data((document.serialized() + "\n").utf8).write(to: url)
        } catch {
            throw EngineError(
                code: .internalError,
                message: "cannot write the staged manifest.json",
                detail: "\(url.path): \(error)",
                phase: .packaging
            )
        }
    }

    private func createDirectory(_ url: URL) throws {
        do {
            try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        } catch {
            throw EngineError(
                code: .internalError,
                message: "cannot create \(url.lastPathComponent) in the staging directory",
                detail: "\(url.path): \(error)",
                phase: .packaging
            )
        }
    }

    // MARK: - Invariant

    /// Reads the manifest back **from the staged directory**. A write that lost
    /// bytes and a rewrite that produced an unloadable document are two different
    /// mistakes, and reading the file catches both.
    private func loadStagedManifest() throws -> Manifest {
        do {
            return try Manifest.load(from: staged)
        } catch let error as ManifestLoadError {
            throw EngineError(
                code: .internalError,
                message: "the staged manifest.json does not load",
                detail: "\(error)",
                phase: .packaging
            )
        }
    }

    /// `docs/architecture/pipeline.md` §4: every required path the staged manifest
    /// declares exists in the staged tree. A bundle that installs and then 404s is
    /// the worst failure in the pipeline, and this is the cheap check that catches
    /// the transform stage's mistakes before an `xcodebuild` pays for them.
    /// Exception: paths that come ONLY from `web_accessible_resources` are
    /// warn-only — Chrome itself ships manifests naming files the package does
    /// not contain (the request just 404s), so blocking on them rejects real
    /// store extensions. A path that is both required (service worker, content
    /// script, icon, …) and web-accessible still blocks when missing.
    private func checkReferencedPaths(in manifest: Manifest, ledger: inout Ledger) throws {
        let exists = { (path: String) in
            FileManager.default.fileExists(atPath: staged.appendingPathComponent(path).path)
        }

        // Warn-only side: WAR entries that are not also required paths. Sorted so
        // the report is deterministic, capped so a manifest listing thousands of
        // unresolvable entries cannot flood the log ring and the report.
        let required = Set(ReferencedPaths.collectRequired(from: manifest))
        let warnOnly = ReferencedPaths.collectWebAccessible(from: manifest)
            .filter { !required.contains($0) }
            .filter { !exists($0) }
        let warnCap = 20
        for path in warnOnly.prefix(warnCap) {
            let issue = Issue(
                severity: .warning,
                category: "emit",
                message: "web_accessible_resources names \(path), which is not in the "
                    + "extension; the entry is left as-is and will 404 if requested",
                file: Manifest.fileName
            )
            emitter.emit(.issue(issue))
            ledger.record(issue)
        }
        if warnOnly.count > warnCap {
            let issue = Issue(
                severity: .warning,
                category: "emit",
                message: "web_accessible_resources names \(warnOnly.count - warnCap) more "
                    + "files that are not in the extension; they will 404 if requested",
                file: Manifest.fileName
            )
            emitter.emit(.issue(issue))
            ledger.record(issue)
        }

        // Blocking side: every required path must be on disk.
        let missing = ReferencedPaths.collectRequired(from: manifest).filter { !exists($0) }
        guard missing.isEmpty else {
            let listed = missing.prefix(6).joined(separator: ", ")
            throw EngineError(
                code: .conversionIncomplete,
                message: "manifest.json names files that are not in the extension",
                detail: missing.count > 6
                    ? "\(listed), … (\(missing.count) paths)"
                    : listed,
                phase: .packaging
            )
        }
    }
}
