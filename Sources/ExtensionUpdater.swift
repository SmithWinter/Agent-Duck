import Foundation
@preconcurrency import UserNotifications

/// Downloading .crx packages from the Chrome Web Store — shared by the
/// store-page install flow and auto-update.
enum ChromeStore {
    struct DownloadError: LocalizedError {
        let status: Int
        var errorDescription: String? {
            String(localized: "Couldn't download that extension from the Chrome Web Store (status \(status)). It may be delisted, region-blocked, or restricted to managed installs.")
        }
    }

    /// The endpoint gates on prodversion: an extension whose minimum_chrome_version
    /// is newer than the version we claim comes back 204 with an empty body rather
    /// than an error (this is what broke Enhancer for YouTube on the old hardcoded
    /// 120.0.0.0). Chrome majors move every few weeks, so ask as current-ish stable
    /// first, then as a version nothing can gate past.
    private static let prodVersions = ["138.0", "9999.0"]

    /// The session store packages are fetched on: the same two bounds a link
    /// download runs with. `URLSession.shared` would let a server that goes quiet
    /// hold the request open for its resource timeout — a week — and the update's
    /// `isRunning` with it.
    static let session = URLSession(configuration: ExtensionDownload.configuration())

    /// Fetch the .crx for a store extension id into Caches. Verifies the "Cr24"
    /// magic bytes: a failed lookup follows the redirect to a 404 HTML page, so
    /// status alone isn't enough.
    static func downloadCRX(id rawId: String) async throws -> URL {
        try await downloadCRX(id: rawId, session: session)
    }

    /// The same fetch on a session the caller supplies, so a test can answer it —
    /// or hang it — without a network. Cancellation ends the request and the wait
    /// with it, which is what lets a quit stop a download that is stuck.
    static func downloadCRX(id rawId: String, session: URLSession) async throws -> URL {
        // The id goes into the query string and the cache file name, so only a
        // well-formed store id may reach either.
        guard let chromeId = ChromeExtensionID(rawId) else { throw URLError(.badURL) }
        let id = chromeId.rawValue
        let fm = FileManager.default
        var lastStatus = 0
        for prodVersion in prodVersions {
            try Task.checkCancellation()
            let urlStr = "https://clients2.google.com/service/update2/crx?response=redirect&prodversion=\(prodVersion)&acceptformat=crx2,crx3&x=id%3D\(id)%26installsource%3Dondemand%26uc"
            guard let url = URL(string: urlStr) else { throw URLError(.badURL) }
            let (tempURL, response) = try await session.download(from: url)
            // A cancel that landed while the bytes were on the wire ends the fetch
            // here rather than being read as an answer.
            if Task.isCancelled {
                try? fm.removeItem(at: tempURL)
                throw CancellationError()
            }
            let status = (response as? HTTPURLResponse)?.statusCode ?? 200
            let isCRX = (try? FileHandle(forReadingFrom: tempURL))
                .map { fh in defer { try? fh.close() }; return fh.readData(ofLength: 4) == Data("Cr24".utf8) } ?? false
            guard status == 200, isCRX else {
                lastStatus = status
                try? fm.removeItem(at: tempURL)
                continue
            }
            try fm.createDirectory(at: AppPaths.cachesRoot, withIntermediateDirectories: true)
            let dest = AppPaths.cachesRoot.appendingPathComponent("\(id).crx")
            if fm.fileExists(atPath: dest.path) { try fm.removeItem(at: dest) }
            try fm.moveItem(at: tempURL, to: dest)
            return dest
        }
        throw DownloadError(status: lastStatus)
    }
}

/// Keeps Chrome Web Store installs current: polls the store weekly and, when an
/// extension ships a new version, rebuilds it from the fresh package through
/// the same CLI path a conversion uses.
@MainActor
final class ExtensionUpdater: ObservableObject {
    /// Every updater alive, so quit can stop whichever one is rebuilding an app.
    private static let live = NSHashTable<ExtensionUpdater>.weakObjects()

    private let history: ConversionHistory
    private let runner: ConversionEngine
    private let lease: CLILease
    private let probe: ToolchainProbe
    private let notifyFailure: @MainActor (ConversionRecord) -> Void
    /// How long a rebuild may run before its engine is stopped. A rebuild is a full
    /// convert and install, so it is a real xcodebuild and takes minutes on a slow
    /// Mac; the bound sits far above that, and exists only so a hung engine cannot
    /// hold the engine slot for the life of the app.
    let rebuildTimeout: TimeInterval
    /// Whether a poll pass or a manual rebuild is running. Published so the UI
    /// reads the live value, and read by the quit guard and Sparkle's busy hook.
    @Published private(set) var isRunning = false
    /// The rolling log of the check/rebuild in flight: engine lines stream into it
    /// plus "$ …" markers for each phase. Rendered as a terminal by the update-log
    /// sheet in Settings.
    private let log = ConversionLog()
    /// The published view of `log`, refreshed whenever the log debounces a publish.
    @Published private(set) var logLines: [String] = []
    /// How many flows currently hold `isRunning`. A manual "Check for updates"
    /// rebuild and a sweep pass can overlap, and each clearing the flag would
    /// leave the other invisible to quit.
    private var inFlight = 0
    /// True while a re-sign writes installed bundles. Installed by `BulkActions`.
    /// A rebuild installs over the installed app, so it must not start in the
    /// window where a re-sign is about to swap that same bundle.
    var resignInFlight: () -> Bool = { false }
    /// Set by `cancelRunningUpdate`. Quitting is final, so once set this updater starts
    /// no further rebuild and the poll loop stops, until `resumeAllUpdates` clears it.
    private var stopping = false
    /// The engine-slot token of the rebuild in flight, so a cancel can reach its run.
    private var rebuildToken: CLILease.Token?
    /// The store download in flight, so a cancel reaches it before the engine slot
    /// exists — the download can be the whole of a check that never finishes.
    private var downloadTask: Task<URL, Error>?
    /// Fetches a store package. A parameter so a test can serve one, fail one, or
    /// hang one without a network.
    private let download: @Sendable (String) async throws -> URL

    init(history: ConversionHistory,
         engine: ConversionEngine = NativeEngine(),
         lease: CLILease = .shared,
         probe: ToolchainProbe = .shared,
         rebuildTimeout: TimeInterval = 20 * 60,
         download: @escaping @Sendable (String) async throws -> URL = ChromeStore.downloadCRX,
         notifyFailure: @escaping @MainActor (ConversionRecord) -> Void = ExtensionUpdater.postFailureNotice) {
        self.history = history
        self.runner = engine
        self.lease = lease
        self.probe = probe
        self.rebuildTimeout = rebuildTimeout
        self.download = download
        self.notifyFailure = notifyFailure
        log.onPublish = { [weak self] in
            guard let self else { return }
            logLines = log.attemptLines
        }
        Self.live.add(self)
    }

    /// The updater that already serves `history`, or a new one. Settings opens a
    /// window per visit and each window needs the store check, but a second updater
    /// for the same history would archive and stamp the same records from two
    /// places, so the window shares the one the view model already runs.
    static func forHistory(_ history: ConversionHistory) -> ExtensionUpdater {
        if let existing = live.allObjects.first(where: { $0.history === history }) {
            return existing
        }
        return ExtensionUpdater(history: history)
    }

    /// Replaces the archive folder. Set only by tests, which point it at a
    /// temporary directory so they never touch the real archive.
    static var root: URL?

    /// Durable copy of converted sources, so a move to another Mac (and a
    /// rebuild) survives the user moving the original file or macOS purging
    /// the Caches-dir store download. Each record owns one folder in it,
    /// `sources/<record-uuid>/`, so the archive never depends on app names.
    static var archiveDir: URL {
        if let root { return root }
        return HistoryStore.applicationRoot.appendingPathComponent("sources", isDirectory: true)
    }

    /// Copy `path` into the slot of the record `recordID`, as
    /// `sources/<record-uuid>/<SafeName>.<ext>`. Returns the archived path, or nil
    /// on failure (the caller then keeps the original path).
    ///
    /// A source already inside this record's own slot comes back unchanged. Any other
    /// source, including one in another record's slot, is copied, so two records never
    /// share a folder. The copy is made in a staging folder first and swapped in only
    /// once it is complete, so a failed copy leaves the previous slot in place.
    static func archiveSource(_ path: String, recordID: UUID, appName: String) -> String? {
        let fm = FileManager.default
        let source = URL(fileURLWithPath: path).resolvingSymlinksInPath().standardizedFileURL
        guard fm.fileExists(atPath: source.path), !appName.isEmpty else { return nil }
        let archive = archiveDir
        let resolvedArchive = archive.resolvingSymlinksInPath().standardizedFileURL
        let ownSlot = resolvedArchive.appendingPathComponent(recordID.uuidString, isDirectory: true)
        if source.path.hasPrefix(ownSlot.path + "/") { return path }

        let rawExt = URL(fileURLWithPath: path).pathExtension
        let fileName = SafeName.fileName(appName) + "." + (rawExt.isEmpty ? "src" : rawExt)
        let slot = archive.appendingPathComponent(recordID.uuidString, isDirectory: true)
        let staging = archive.appendingPathComponent(".incoming-\(UUID().uuidString)", isDirectory: true)
        defer { try? fm.removeItem(at: staging) }
        do {
            try fm.createDirectory(at: staging, withIntermediateDirectories: true)
            try fm.copyItem(at: source, to: staging.appendingPathComponent(fileName))
            if fm.fileExists(atPath: slot.path) {
                _ = try fm.replaceItemAt(slot, withItemAt: staging)
            } else {
                try fm.moveItem(at: staging, to: slot)
            }
            return slot.appendingPathComponent(fileName).path
        } catch {
            logStorageError("couldn't archive \(appName): \(error.localizedDescription)")
            return nil
        }
    }

    /// The part of the archive that belongs to the record holding `path`, and so the
    /// only thing that may be removed for it. That is the record's folder
    /// (`sources/<record-uuid>/`), a flat file from before slots were folders, or, for a
    /// 1.x app name containing "/", the nested item itself. A parent folder that other
    /// records may share is never returned. Nil when `path` lies outside the archive,
    /// which is where records point when archiving failed and the file belongs to the
    /// user. Symlinks and `..` are resolved first, so a link inside the archive that
    /// points elsewhere counts as outside.
    static func archivedSlot(containing path: String) -> URL? {
        let archive = archiveDir.resolvingSymlinksInPath().standardizedFileURL
        let archivePrefix = archive.path + "/"
        let target = URL(fileURLWithPath: path).resolvingSymlinksInPath().standardizedFileURL
        guard target.path.hasPrefix(archivePrefix) else { return nil }
        let parts = target.path.dropFirst(archivePrefix.count).split(separator: "/")
        guard let top = parts.first else { return nil }
        if parts.count == 1 || UUID(uuidString: String(top)) != nil {
            return archive.appendingPathComponent(String(top))
        }
        return target
    }

    /// Moves an archived source's slot to the Trash, but only when it lies inside
    /// the archive (see `archivedSlot`). Returns where the item went, or nil when
    /// nothing was moved.
    @discardableResult
    static func discardArchivedSource(_ path: String) -> URL? {
        guard let slot = archivedSlot(containing: path),
              FileManager.default.fileExists(atPath: slot.path) else { return nil }
        do {
            return try trash(slot)
        } catch {
            logStorageError("couldn't move an archived source to the Trash: \(error.localizedDescription)")
            return nil
        }
    }

    /// Moves an item to the system Trash and returns where it went. `trash` is what
    /// archive removals call. Tests replace it, so no test writes to the user's Trash.
    static var trash: (URL) throws -> URL? = ExtensionUpdater.moveToTrash

    /// The system Trash, through `FileManager.trashItem`.
    static func moveToTrash(_ url: URL) throws -> URL? {
        var trashed: NSURL?
        try FileManager.default.trashItem(at: url, resultingItemURL: &trashed)
        return trashed as URL?
    }

    /// Deletes an archive item that an earlier copy of a record lived at, once the
    /// record points at `newPath`. Only a copy under a 1.x app-name folder
    /// (`sources/<name>/...`) is removed. A flat file at the archive root can be shared
    /// by records that have not migrated, and a record's own slot is replaced in place
    /// by `archiveSource`. Nothing is removed unless the new copy is inside the archive.
    static func removeSupersededSource(_ oldPath: String, replacedBy newPath: String) {
        let archiveRoot = archiveDir.resolvingSymlinksInPath().standardizedFileURL.path
        guard let newSlot = archivedSlot(containing: newPath),
              let oldSlot = archivedSlot(containing: oldPath),
              oldSlot.path != newSlot.path,
              oldSlot.deletingLastPathComponent().path != archiveRoot,
              FileManager.default.fileExists(atPath: oldSlot.path) else { return }
        do {
            try FileManager.default.removeItem(at: oldSlot)
        } catch {
            logStorageError("couldn't remove an earlier archived copy: \(error.localizedDescription)")
        }
    }

    /// Copies archive entries from the flat layout (`sources/<name>.<ext>`, one per
    /// app name) into their record's folder (`sources/<record-uuid>/<name>.<ext>`) and
    /// repoints the record at the copy. The flat files stay where they are. The caller
    /// saves the records first and then calls `removeFlatFiles` with the returned list,
    /// so a crash in between leaves every record on a path that still exists. A record
    /// whose copy fails keeps its flat path. Returns each flat file that was copied and
    /// that no record still points at, once, in the order the records named them. A flat
    /// file a failed record still names stays out of the list, so it is never removed.
    static func migrateFlatSlots(_ records: inout [ConversionRecord]) -> [URL] {
        let fm = FileManager.default
        let archive = archiveDir
        let archivePath = archive.resolvingSymlinksInPath().standardizedFileURL.path
        // Staging folders left by a copy that never finished.
        let leftovers = (try? fm.contentsOfDirectory(atPath: archive.path)) ?? []
        for name in leftovers where name.hasPrefix(".incoming-") {
            try? fm.removeItem(at: archive.appendingPathComponent(name))
        }

        var copied: [URL] = []
        for index in records.indices {
            let current = URL(fileURLWithPath: records[index].sourcePath).standardizedFileURL
            let parent = current.deletingLastPathComponent().resolvingSymlinksInPath().standardizedFileURL.path
            guard parent == archivePath, fm.fileExists(atPath: current.path) else { continue }

            let rawExt = current.pathExtension
            let folder = archive.appendingPathComponent(records[index].id.uuidString, isDirectory: true)
            let dest = folder.appendingPathComponent(SafeName.fileName(records[index].resolvedAppName))
                .appendingPathExtension(rawExt.isEmpty ? "src" : rawExt)
            do {
                try fm.createDirectory(at: folder, withIntermediateDirectories: true)
                // A copy left by an interrupted run is replaced by a fresh one.
                try? fm.removeItem(at: dest)
                try fm.copyItem(at: current, to: dest)
                records[index].sourcePath = dest.path
                if !copied.contains(current) { copied.append(current) }
            } catch {
                logStorageError("couldn't copy the archived source of \(records[index].resolvedAppName): \(error.localizedDescription)")
                if (try? fm.contentsOfDirectory(atPath: folder.path))?.isEmpty == true {
                    try? fm.removeItem(at: folder)
                }
            }
        }
        // A record whose copy failed still names its flat file, so that file is still in use.
        let stillNamed = Set(records.map { Self.resolvedPath($0.sourcePath) })
        return copied.filter { !stillNamed.contains(Self.resolvedPath($0.path)) }
    }

    /// The symlink-free, standardized path of a file, so two spellings of one file compare equal.
    private static func resolvedPath(_ path: String) -> String {
        URL(fileURLWithPath: path).resolvingSymlinksInPath().standardizedFileURL.path
    }

    /// Deletes the flat archive files that `migrateFlatSlots` copied. Call it only after
    /// the records that point at the copies are saved.
    static func removeFlatFiles(_ files: [URL]) {
        let fm = FileManager.default
        for file in files where fm.fileExists(atPath: file.path) {
            do {
                try fm.removeItem(at: file)
            } catch {
                logStorageError("couldn't remove a migrated archive file: \(error.localizedDescription)")
            }
        }
    }

    /// Store installs due for a weekly CWS version poll: has a storeId and hasn't
    /// been checked in the last week. Local-source-only records have no upstream
    /// to poll, so they're excluded.
    private func dueForUpdateCheck() -> [ConversionRecord] {
        let now = Date()
        return history.records.filter { rec in
            rec.storeId != nil
            // An app the user deleted from Finder stays in history as a removed
            // entry, and the history keeps its archived source. Rebuilding it here
            // would put the app back behind the user's back, so only an installed
            // app is checked.
            && rec.installedPath.map { FileManager.default.fileExists(atPath: $0) } == true
            && UpdatePolicy.dueForUpdateCheck(lastCheck: rec.lastUpdateCheck, now: now)
        }
    }

    /// Poll the CWS for newer versions of store installs and rebuild any that
    /// changed. Silent, best-effort. The per-record weekly gate means this is a
    /// no-op most days even though it's called on the daily tick. Auto-update
    /// enablement is checked by the caller (ConverterViewModel).
    /// Marks one flow (sweep pass or manual check) as started. Returns false when
    /// quit asked this updater to stop, so nothing new begins.
    private func beginFlow() -> Bool {
        guard !stopping else { return false }
        inFlight += 1
        isRunning = true
        return true
    }

    private func endFlow() {
        inFlight = max(0, inFlight - 1)
        if inFlight == 0 { isRunning = false }
    }

    func updateIfNeeded() {
        guard !isRunning, NativeEngine.bundledBinary != nil else { return }
        history.recoverMoved()
        let due = dueForUpdateCheck()
        guard !due.isEmpty else { return }
        guard beginFlow() else { return }
        Task { @MainActor in
            defer { endFlow() }
            for rec in due {
                guard !stopping else { break }
                _ = await update(rec)
            }
        }
    }

    /// What a store check found for one install.
    enum StoreCheck: Equatable {
        /// The store's version is the one installed (or no newer one was found).
        case upToDate
        /// A newer version was downloaded and the app was rebuilt from it.
        case updated(version: String)
        /// The store's version could not be read, or the rebuild failed. The
        /// installed version keeps working.
        case failed
        /// The rebuild was stopped by quit. Nothing is marked or announced, so the
        /// next launch checks again.
        case cancelled
        /// The Chrome Web Store could not be reached.
        case unreachable
    }

    /// Checks the store for one install right away, ignoring the weekly gate, and
    /// rebuilds it when a newer version is out. Returns nil for a record that did
    /// not come from the store.
    func checkNow(_ rec: ConversionRecord) async -> StoreCheck? {
        guard rec.storeId != nil else { return nil }
        guard NativeEngine.bundledBinary != nil else { return .failed }
        // A manual check rebuilds through the same engine path as the sweep, so it
        // counts as in-flight exactly like one: the quit guard and Sparkle must see
        // it (otherwise Cmd+Q kills the rebuild with no confirmation), and it must
        // not overlap the sweep's own pass.
        guard beginFlow() else { return .cancelled }
        defer { endFlow() }
        return await update(rec)
    }

    /// What a failed download says about the record. Three causes used to arrive as
    /// one: the app called every one of them "the store didn't answer" and pushed
    /// the next check out a week.
    enum DownloadFailure: Equatable {
        /// The user or quit stopped it: nothing about the extension is marked.
        case cancelled
        /// The store answered with something that is not a package, or could not be
        /// reached at all.
        case store
        /// The bytes arrived and could not be kept — a full disk, permissions,
        /// macOS clearing Caches between the two steps. Local, and says nothing
        /// about the extension.
        case local
    }

    /// The cause behind a failed download. Pure, so the three kinds are checked
    /// without a network or a disk.
    nonisolated static func downloadFailure(_ error: Error, stopping: Bool) -> DownloadFailure {
        if stopping || error is CancellationError { return .cancelled }
        if let url = error as? URLError {
            return url.code == .cancelled ? .cancelled : .store
        }
        if error is ChromeStore.DownloadError { return .store }
        return .local
    }

    private func update(_ rec: ConversionRecord) async -> StoreCheck {
        guard let sid = rec.storeId else { return .failed }
        let name = NSString(string: rec.resolvedAppName)
        // One attempt's lines in the log: the marker makes the log sheet show only
        // this check/rebuild, even when a sweep ran others before it.
        log.beginAttempt()
        log.append(T("settings.extensions.log.start", name))
        // Poll the CWS. The download is held as a task so a cancel reaches it: a
        // server that stops answering would otherwise keep this check — and the
        // `isRunning` flag the whole app reads — up for the session's timeout.
        let pending = Task { [download] in try await download(sid) }
        downloadTask = pending
        defer { downloadTask = nil }
        let crx: URL
        do {
            crx = try await pending.value
        } catch {
            switch Self.downloadFailure(error, stopping: stopping) {
            case .cancelled:
                log.append(T("settings.extensions.log.cancelled"))
                return .cancelled
            case .store:
                // A store hiccup or a delisted package: stamp the check (don't retry
                // until next week) and move on.
                history.stampUpdateCheck(id: rec.id)
                log.append(T("settings.extensions.log.unreachable"))
                return .unreachable
            case .local:
                // The package arrived and the app could not keep it. Stamping here
                // would hide the update for a week over a disk error, so the record
                // stays due and the next check runs.
                log.append(T("settings.extensions.log.download_failed"))
                return .failed
            }
        }
        // Unpacking and reading the manifest walk the whole package, so they run off the main actor.
        let crxPath = crx.path
        let latest = await ToolchainProbe.measureOffMain { ExtensionInspector.inspectSync(path: crxPath)?.version }
        guard let latest else {
            history.stampUpdateCheck(id: rec.id)
            log.append(T("settings.extensions.log.failed", name))
            return .failed
        }
        // Unchanged: just record the poll.
        guard UpdatePolicy.versionChanged(stored: rec.version, latest: latest) else {
            history.stampUpdateCheck(id: rec.id)
            log.append(T("settings.extensions.log.up_to_date", name))
            return .upToDate
        }
        // New version — archive the fresh source and rebuild from it.
        log.append(T("settings.extensions.log.found", name, NSString(string: latest)))
        return await rebuildRecord(rec, crxPath: crx.path, version: latest)
    }

    /// Archives a freshly downloaded package and rebuilds the record's app from it.
    /// A rebuild that quit cancels is not a failure: the record is left unmarked and
    /// unannounced, so the next launch checks again.
    func rebuildRecord(_ rec: ConversionRecord, crxPath: String, version latest: String) async -> StoreCheck {
        // Quit already asked for updates to stop, so nothing is archived or started.
        guard !stopping else { return .cancelled }
        // A re-sign is about to swap this record's installed bundle. Installing over
        // it now could be rolled back by that swap, leaving a stale app behind a
        // history record that claims the new version. Skip without stamping, so the
        // next launch checks again.
        guard !resignInFlight() else { return .cancelled }
        let sourcePath = Self.archiveSource(crxPath, recordID: rec.id, appName: rec.resolvedAppName) ?? crxPath
        history.updateSource(id: rec.id, path: sourcePath)
        switch await rebuild(sourcePath: sourcePath, appName: rec.resolvedAppName) {
        case let .installed(reportedPath):
            // The engine reports where it installed the app. That is the path to keep.
            let installed = reportedPath ?? rec.installedPath
            history.markUpdated(id: rec.id, version: latest,
                                installedPath: installed,
                                build: SigningAccount.inspectBuild(installedAppPath: installed))
            log.append(T("settings.extensions.log.updated",
                               NSString(string: rec.resolvedAppName), NSString(string: latest)))
            return .updated(version: latest)
        case .cancelled:
            log.append(T("settings.extensions.log.cancelled"))
            return .cancelled
        case .failed:
            // Build failed: stamp the poll so we don't hammer it, and surface it.
            history.stampUpdateCheck(id: rec.id)
            history.markUpdateFailed(id: rec.id)
            log.append(T("settings.extensions.log.failed", NSString(string: rec.resolvedAppName)))
            notifyFailure(rec)
            return .failed
        }
    }

    /// How a rebuild ended.
    private enum RebuildOutcome: Equatable {
        /// The engine exited cleanly. `installedPath` is where it said it put the app.
        case installed(installedPath: String?)
        case failed
        /// Quit stopped the engine before it installed anything.
        case cancelled
    }

    /// Run a full convert+install from source via the CLI, signing with the same
    /// Apple team a conversion would use. The rebuild holds the engine slot from the
    /// moment the lease grants it until the engine exits. Its lease token carries the
    /// cancel that reaches the engine's process group.
    private func rebuild(sourcePath: String, appName: String) async -> RebuildOutcome {
        let teams = await probe.snapshot().teams
        let request = ConversionRequest.rebuild(sourcePath: sourcePath, appName: appName,
                                                teamID: SigningAccount.signingTeam(from: teams)?.id,
                                                advanced: AdvancedConversionSettings.current)

        // A conversion the user started holds the engine slot. The lease queues this
        // rebuild behind it, so the update waits for the slot instead of polling it.
        let token: CLILease.Token
        do {
            token = try await lease.acquire(owner: .autoUpdate)
        } catch {
            // Another copy of the app owns the engine, so this rebuild reports a
            // failure instead of installing over the app that copy is building.
            return .failed
        }
        rebuildToken = token
        let attached = await lease.attach(token) { [runner] in runner.cancel() }
        var installedPath: String?
        var code: Int32 = -1
        // A cancel that arrived while the rebuild waited for the slot starts nothing.
        if attached && !stopping {
            code = await withCheckedContinuation { cont in
                let args = request.nativeArguments()
                let onLine: (String) -> Void = { [log] line in
                    // The engine streams off the main actor; the log lives on it.
                    Task { @MainActor in log.append(line) }
                    // The native engine reports the built app as a JSONL artifact
                    // event; a fixture engine still speaks prose, so both are read.
                    if let event = EngineEvent.decode(line),
                       case let .artifact(artifact) = event, artifact.kind == .app {
                        installedPath = artifact.path
                    } else if let path = ConversionOutput.installedPath(from: line) {
                        installedPath = path
                    }
                }
                let onExit: (Int32) -> Void = { c in cont.resume(returning: c) }
                do {
                    // A rebuild that never ends would hold the engine slot for the
                    // life of the app, and every conversion after it would wait
                    // behind it, so the run is bounded. The supervisor stops the
                    // process group at the deadline and reports the status it ended
                    // with, which arrives here as a failed rebuild: the record is
                    // marked and the slot goes back.
                    if let timed = runner as? TimedConversionEngine {
                        try timed.run(args: args, onLine: onLine, onExit: onExit,
                                      timeout: rebuildTimeout)
                    } else {
                        try runner.run(args: args, onLine: onLine, onExit: onExit)
                    }
                    // A cancel that came before the engine had a run to stop reached nothing.
                    if stopping { runner.cancel() }
                } catch {
                    cont.resume(returning: -1)
                }
            }
        }
        rebuildToken = nil
        await lease.release(token)
        if code == 0 { return .installed(installedPath: installedPath) }
        // A deadline stop is not the extension's fault and nothing was installed:
        // leave the record unmarked, like a quit cancel, so the next launch retries
        // instead of stamping a failure the store cannot fix.
        if runner.lastOutcome == .timedOut { return .cancelled }
        return stopping ? .cancelled : .failed
    }

    /// Stops the rebuild in flight, if there is one, and starts no further rebuild.
    /// Quit calls it after the user confirms, so the rebuild ends as a cancellation
    /// and not a failure. A download that has not reached a rebuild yet is stopped
    /// here too; the lease token carries the stop to the engine's process group.
    func cancelRunningUpdate() {
        stopping = true
        downloadTask?.cancel()
        guard let token = rebuildToken else { return }
        Task { await lease.cancel(token) }
    }

    /// Cancels the rebuild of every live updater. Quit calls this.
    static func cancelAllRunningUpdates() {
        for updater in live.allObjects { updater.cancelRunningUpdate() }
    }

    /// Lets every live updater start rebuilds again. A relaunch calls it when the
    /// new copy never started, because the stop it asked for has to be undone.
    static func resumeAllUpdates() {
        for updater in live.allObjects { updater.stopping = false }
    }

    /// Tell the user an update didn't go through; the installed version keeps
    /// working, so this is a heads-up rather than an alarm.
    private static func postFailureNotice(_ rec: ConversionRecord) {
        let center = UNUserNotificationCenter.current()
        center.requestAuthorization(options: [.alert, .sound]) { granted, _ in
            guard granted else { return }
            let content = UNMutableNotificationContent()
            content.title = String(localized: "Couldn't update \(rec.resolvedAppName)")
            content.body = String(localized: "The Chrome Web Store has a new version, but Agent Duck couldn't convert it. The version you have still works.")
            content.sound = .default
            // Nil trigger = deliver now. No identifier reuse needed; one per failure.
            center.add(UNNotificationRequest(identifier: rec.id.uuidString,
                                             content: content, trigger: nil))
        }
    }
}
