import Foundation

/// One converted extension, persisted across launches.
struct ConversionRecord: Codable, Identifiable, Equatable {
    var id = UUID()
    var name: String
    var sourcePath: String
    /// The --app-name used, so a rebuild lands on the exact same .app.
    /// Optional so old records still decode; falls back to `name` when absent.
    var appName: String?
    var installedPath: String?
    var date: Date

    /// True when the build that produced this record came out ad-hoc signed —
    /// the CLI falls back to it when the team it detected can't sign, and Safari
    /// then disables the extension every time it quits. Optional so records
    /// written before the fallback existed still decode (nil → not known to be
    /// ad-hoc, which is what every team-signed record is).
    var adHoc: Bool?
    /// Whether the last Chrome Web Store update failed to rebuild. Shown in
    /// Settings; the installed version keeps working either way.
    var lastUpdateFailed: Bool?
    /// PNG of the extension's own icon. Held in memory only: the history stores
    /// it as a file beside history.json, and it is read back when the history loads.
    var iconData: Data?
    /// Chrome Web Store id for store-flow installs. Lets auto-update re-download
    /// the .crx when the store ships a new version.
    var storeId: String?
    /// Chrome extension id, whatever the source (store, a browser profile, a
    /// zip with a manifest key). `storeId` only covers store installs and also
    /// drives store auto-update, so it can't double as this. Lets Import from
    /// Chrome see an extension is already in Safari. Optional for old records.
    var chromeId: String?

    /// Upstream extension version (manifest "version") at build time. Auto-update
    /// compares the latest CWS manifest against this to decide whether to rebuild.
    /// Optional so old records still decode (nil → "unknown", adopt live version).
    var version: String?

    /// Last time auto-update polled the CWS for this record. Gates the weekly
    /// cadence: skip records checked within the last 7 days. Optional so old
    /// records decode (nil → check on next pass).
    var lastUpdateCheck: Date?

    /// True when the build was made with `--debug`, so its persisted log can be
    /// read. Nil for ordinary builds and for records written before the flag.
    var debug: Bool?

    /// True when the record was rebuilt from the app already on disk rather than
    /// from a conversion this install performed (see `ExtensionRecovery`). Such a
    /// record has no archived source and no store id, so nothing rebuilds it.
    /// Optional so records written before the scan existed still decode.
    var recovered: Bool?

    /// Effective app name for rebuilds.
    var resolvedAppName: String { appName ?? name }

    /// Which installed extension this record is. Store id first, then Chrome id,
    /// then the app name for a source that has neither. Two extensions that share
    /// a display name keep separate records when their ids differ.
    static func identityKey(storeId: String?, chromeId: String?, appName: String) -> String {
        storeId ?? chromeId ?? SafeName.fileName(appName)
    }

    var identityKey: String {
        Self.identityKey(storeId: storeId, chromeId: chromeId, appName: resolvedAppName)
    }

    /// Everything but the icon, which the history keeps as its own file.
    private enum CodingKeys: String, CodingKey {
        case id, name, sourcePath, appName, installedPath, date, adHoc, lastUpdateFailed
        case storeId, chromeId, version, lastUpdateCheck, debug, recovered
    }
}

/// An app a removal could not move to the Trash. The record is gone but the app
/// is still installed, so Safari can still load an extension the user removed.
/// The banner in Settings and the main window reads this list; `dismissed` hides
/// one from the UI without letting the recovery scan adopt the app back.
struct UntrashedApp: Codable, Identifiable, Equatable {
    /// The path is the identity: one app is one entry.
    var id: String { path }
    /// The name the record had, so the banner talks about the extension the user
    /// removed. A path imported from the wave that stored bare strings falls back
    /// to the file name without its extension.
    let name: String
    let path: String
    var dismissed: Bool = false
}

/// The conversion history the app shows and updates. Records persist through
/// `HistoryStore`; this class keeps the published list and the operations on it.
/// Every change is written at once, and a failed write is logged, not dropped.
@MainActor
final class ConversionHistory: ObservableObject {
    /// Records kept. The oldest beyond this are dropped with their archive slot and icon.
    static let capacity = 200

    /// How long a removal can be taken back. The undo panel closes on the same clock.
    /// Long enough to read the panel and change your mind: a removal deletes the
    /// app, its Safari registration and its archived source.
    static let undoWindow: TimeInterval = 15

    /// A removal that is waiting out the undo window: the record taken off the
    /// list, and the place it came from so undo can put it back there.
    struct PendingRemoval: Codable, Equatable {
        let record: ConversionRecord
        let index: Int
    }

    /// What the undo panel shows for one removal. The panel is reused for every
    /// removal, so this is how a removal tells it what to say.
    struct UndoRemovalNotice: Equatable {
        /// The extension this removal took off the list.
        let name: String
        /// The removal this one replaced, when a second removal landed inside the
        /// first one's window and finished it. Nil on the ordinary path, and the
        /// panel shows no extra line then.
        let supersededName: String?
    }

    @Published private(set) var records: [ConversionRecord] = []
    /// The removal waiting to be undone or committed. Nil when nothing is waiting.
    @Published private(set) var pendingRemoval: PendingRemoval?
    /// The apps removals could not move to the Trash, so the UI can say so and
    /// offer another try. Pruned of the ones that have since left the disk.
    @Published private(set) var untrashedApps: [UntrashedApp] = []
    private let store: HistoryStore
    private let defaults: UserDefaults
    /// Where external volumes are mounted. The app leaves this at `/Volumes`; a test
    /// points it at a folder of its own, so it can play a volume that is not mounted
    /// without one.
    private let volumesRoot: String
    /// The wait before a removal becomes real. Cancelled by undo and by a commit.
    private var commitTask: Task<Void, Never>?

    private static let pendingRemovalKey = "history.pendingRemoval"

    init(store: HistoryStore = .application, defaults: UserDefaults = HistoryStore.legacyDefaults,
         volumesRoot: String = "/Volumes") {
        self.store = store
        self.defaults = defaults
        self.volumesRoot = volumesRoot
        var loaded = store.open(defaults: defaults, sourcesDir: ExtensionUpdater.archiveDir)
        let copiedFlatFiles = ExtensionUpdater.migrateFlatSlots(&loaded)
        records = loaded
        // The flat files go only once history.json points at their copies. Until then a
        // crash or a failed save leaves each record on a path that still exists.
        if !copiedFlatFiles.isEmpty, persist() {
            ExtensionUpdater.removeFlatFiles(copiedFlatFiles)
        }
        // An app a removal left behind can leave the disk between launches (the
        // user emptied the Trash or dragged it elsewhere), so the list is read
        // back already pruned. An app on a volume this Mac has not mounted is not
        // on its way out: the marker stays, or the scan would adopt the app back as
        // soon as the volume returns, undoing a removal the user asked for.
        let savedUntrashed = loadUntrashedApps()
        untrashedApps = savedUntrashed.filter { !Self.appIsGoneFromDisk($0.path, volumesRoot: volumesRoot) }
        if untrashedApps.count != savedUntrashed.count { saveUntrashedApps() }
        // A removal still waiting when the app quit is finished now: its undo window
        // is gone, so the app must not be left on disk.
        if let saved = loadPendingRemoval() {
            pendingRemoval = saved
            commitPendingRemoval()
        }
    }

    /// Adds a conversion. A record that targets the same installed app is replaced in
    /// place, keeping its id: same identity and the same app name after sanitizing, or
    /// the same installed path. Any other record with that identity is kept, because a
    /// second app installed from the same listing is a second install. The source is
    /// archived into the record's own slot first, so the record points at the archive
    /// whenever archiving works.
    ///
    /// Returns the record it stored, so a caller that has to act on the row it just
    /// added — clearing the flag that reads as removed, say — works from that record
    /// instead of guessing where in the list it landed.
    @discardableResult
    func add(name: String, sourcePath: String, appName: String,
             installedPath: String?, build: SigningAccount.Build,
             iconData: Data?, storeId: String? = nil, chromeId: String? = nil,
             version: String? = nil, debug: Bool = false) -> ConversionRecord {
        let chrome = chromeId ?? storeId
        let key = ConversionRecord.identityKey(storeId: storeId, chromeId: chrome, appName: appName)
        let appKey = SafeName.fileName(appName)
        let newPath = installedPath.map(Self.standardizedPath)
        // A fresh install at a path an earlier removal left behind owns it again.
        if let newPath { forgetUntrashedApp(newPath) }
        // A fresh install at the path a removal is still waiting on takes that app
        // back, so the removal has nothing left to take: its window would otherwise
        // end by moving the app of the install just made to the Trash, while the row
        // for it reads as installed.
        if let newPath { finishPendingRemoval(at: newPath) }
        let replaced = records.firstIndex { rec in
            rec.identityKey == key
                && (SafeName.fileName(rec.resolvedAppName) == appKey
                    || (newPath.map { Self.standardizedPath(rec.installedPath ?? "") == $0 } ?? false))
        }
        // A replaced record keeps its id, so its slot is overwritten in place and
        // the record can't be left pointing at a folder that was deleted.
        let id = replaced.map { records[$0].id } ?? UUID()
        let previousSource = replaced.map { records[$0].sourcePath }
        let archived = ExtensionUpdater.archiveSource(sourcePath, recordID: id, appName: appName)

        var record = ConversionRecord(id: id, name: name, sourcePath: archived ?? sourcePath,
                                      appName: appName, installedPath: installedPath,
                                      date: Date(), adHoc: build.adHoc, iconData: iconData,
                                      storeId: storeId, chromeId: chrome, version: version)
        record.debug = debug ? true : nil
        if let iconData {
            do {
                try store.writeIcon(iconData, id: id)
            } catch {
                logStorageError("couldn't write the icon for \(name): \(error.localizedDescription)")
            }
        } else {
            store.removeIcon(id: id)
        }

        if let replaced {
            records.remove(at: replaced)
        }
        records.insert(record, at: 0)
        for dropped in records.dropFirst(Self.capacity) {
            ExtensionUpdater.discardArchivedSource(dropped.sourcePath)
            store.removeIcon(id: dropped.id)
        }
        records = Array(records.prefix(Self.capacity))
        if persist(), let previousSource {
            ExtensionUpdater.removeSupersededSource(previousSource, replacedBy: record.sourcePath)
        }
        return record
    }

    /// The record with `id`, or nil when it has left the list. A sheet that shows one
    /// extension looks it up by id on every pass instead of holding the copy it
    /// opened with, so a rebuild or a re-sign inside the sheet shows the extension
    /// as it is now rather than the name and version it had when the sheet opened.
    func record(id: ConversionRecord.ID?) -> ConversionRecord? {
        guard let id else { return nil }
        return records.first { $0.id == id }
    }

    /// The installed paths the history is deliberately holding: every record's app,
    /// plus the app of a removal that is still waiting out its undo window. The
    /// recovery scan reads this, so neither an app a record already points at nor
    /// one a removal still owns is taken for an extension the history lost.
    var reservedAppPaths: Set<String> {
        var paths = Set(records.compactMap(\.installedPath).map(Self.standardizedPath))
        if let pending = pendingRemoval?.record.installedPath {
            paths.insert(Self.standardizedPath(pending))
        }
        return paths
    }

    /// Adds a record for every installed extension the history doesn't know,
    /// rebuilding the list after the app was deleted and reinstalled. Returns how
    /// many were added.
    ///
    /// A recovered record points at a source path that never exists, so every
    /// reader that acts on a source skips it: the app on disk is the only copy,
    /// and it is the one Safari is running.
    ///
    /// An app the history already represents is never adopted twice: the record
    /// that owns it (by identity, by path, or by the bundle id it builds) keeps its
    /// id, its store id and its archived source. Only a record that never recorded
    /// where its app went is pointed at the copy on disk, because that is the same
    /// app and a second record for it would show one extension twice.
    @discardableResult
    func adopt(_ found: [ExtensionRecovery.Found]) -> Int {
        guard !found.isEmpty else { return 0 }
        var added: [ConversionRecord] = []
        var rePointed = false
        // The removal in flight owns its app, and it can start or end while an adopt
        // is landing, so the set is taken here, not by the caller's scan.
        var reserved = reservedAppPaths
        for item in found {
            let path = Self.standardizedPath(item.installedPath)
            // The app inside an undo window is the removal's, not a lost extension:
            // adopting it would put the row back and then leave it pointing at an
            // app the commit moves to the Trash. An app a removal left behind when
            // its move to the Trash failed is one the user already let go of.
            guard !reserved.contains(path), !isUntrashedApp(path) else { continue }
            let key = ConversionRecord.identityKey(storeId: nil, chromeId: nil, appName: item.appName)
            let known = records.firstIndex { record in
                record.identityKey == key
                    || record.installedPath.map(Self.standardizedPath) == path
                    || ExtensionRecovery.bundleIDs(forAppName: record.resolvedAppName).contains(item.bundleID)
            }
            if let known {
                if records[known].installedPath?.isEmpty ?? true {
                    records[known].installedPath = item.installedPath
                    rePointed = true
                }
                continue
            }
            let id = UUID()
            var record = ConversionRecord(
                id: id,
                name: item.name,
                sourcePath: Self.recoveredSourcePath(for: id),
                appName: item.appName,
                installedPath: item.installedPath,
                date: item.date,
                adHoc: nil,
                iconData: nil,
                storeId: nil,
                chromeId: nil,
                version: item.version)
            record.recovered = true
            if let icon = ExtensionRecovery.iconPNG(forAppAt: item.installedPath) {
                do {
                    try store.writeIcon(icon, id: id)
                } catch {
                    logStorageError("couldn't write the icon for \(item.name): \(error.localizedDescription)")
                }
            }
            added.append(record)
            reserved.insert(path)
        }
        guard !added.isEmpty || rePointed else { return 0 }
        if !added.isEmpty {
            // Newest first, which is the order the list shows.
            records = Array((records + added).sorted { $0.date > $1.date }.prefix(Self.capacity))
        }
        persist()
        return added.count
    }

    /// Where a recovered record points when it has no archived source. Nothing is
    /// ever written here: the path exists so the record has one, and every reader
    /// that acts on a source checks the file first.
    static func recoveredSourcePath(for id: UUID) -> String {
        AppPaths.supportRoot
            .appendingPathComponent("recovered", isDirectory: true)
            .appendingPathComponent("\(id.uuidString).none")
            .path
    }

    /// Stamp a record after a successful auto-update: new upstream version built.
    /// Also stamps the update-check timestamp.
    func markUpdated(id: ConversionRecord.ID, version: String, installedPath: String?,
                     build: SigningAccount.Build) {
        guard let i = records.firstIndex(where: { $0.id == id }) else { return }
        records[i].version = version
        records[i].adHoc = build.adHoc
        records[i].lastUpdateCheck = Date()
        records[i].lastUpdateFailed = false
        if let p = installedPath { records[i].installedPath = p }
        persist()
        ExtensionHealthMonitor.shared.scanSoon()
    }

    /// Record that we polled the CWS for this extension (whether or not the
    /// version changed). Drives the weekly poll cadence.
    func stampUpdateCheck(id: ConversionRecord.ID) {
        guard let i = records.firstIndex(where: { $0.id == id }) else { return }
        records[i].lastUpdateCheck = Date()
        persist()
    }

    /// The store had a new version but rebuilding it failed.
    func markUpdateFailed(id: ConversionRecord.ID) {
        guard let i = records.firstIndex(where: { $0.id == id }) else { return }
        records[i].lastUpdateFailed = true
        persist()
    }

    /// Re-signs a record's installed app, then records the signature it ended up
    /// with, so the ad-hoc flag clears only when the bundle really is team-signed.
    /// Returns true when the app had to be signed ad-hoc for lack of a certificate.
    @discardableResult
    func resign(_ record: ConversionRecord,
                progress: (@Sendable (Double) -> Void)? = nil) async throws -> Bool {
        guard let path = record.installedPath else { return false }
        let signature = try await ExtensionResigner.resign(appPath: path, progress: progress)
        let build = SigningAccount.Build(adHoc: signature?.adHoc == true)
        if let i = records.firstIndex(where: { $0.id == record.id }) {
            records[i].adHoc = build.adHoc
            persist()
        }
        return build.adHoc
    }

    /// Point a record at a fresh source copy (an update re-downloaded it).
    func updateSource(id: ConversionRecord.ID, path: String) {
        guard let i = records.firstIndex(where: { $0.id == id }) else { return }
        let previous = records[i].sourcePath
        records[i].sourcePath = path
        guard persist() else { return }
        ExtensionUpdater.removeSupersededSource(previous, replacedBy: path)
    }

    /// Drops every record, with its archived source and icon. The records leave
    /// history.json first, so a failed save leaves the files where the saved records expect them.
    func clear() {
        let dropped = records
        records.removeAll()
        guard persist() else { return }
        for record in dropped {
            ExtensionUpdater.discardArchivedSource(record.sourcePath)
            store.removeIcon(id: record.id)
        }
    }

    /// Point a record at the install folder its app moved to, so the history keeps
    /// its store id, its Chrome id, its archived source and its icon.
    ///
    /// A missing app is not proof of a deletion. The folder holding it can be
    /// unreadable (a volume that is not mounted, a home folder on a network share
    /// that is not ready at login), and the user can move the app to another
    /// install folder. So a record whose folder can't be read is left exactly as it
    /// is, and one whose app now lives in another install folder is re-pointed at
    /// it.
    ///
    /// A record whose app is gone from every install folder keeps its place in
    /// history, with its archived source and its icon: the user deleted the app,
    /// not the record. `ExtensionHealthMonitor` reports that record as removed, and
    /// the user decides whether to convert again or remove the entry.
    /// `found` is a pre-scanned list of converted apps in `folders`; when nil the
    /// scan runs here on the calling thread. UI-triggered refreshes pass the scan
    /// from `recoverMovedAsync` so the folder scan — reading every `.app` in the
    /// install folders — never runs on the main actor.
    func recoverMoved(folders: [URL] = ExtensionRecovery.installFolders,
                      found: [ExtensionRecovery.Found]? = nil) {
        let fm = FileManager.default
        let missing = records.filter { rec in
            guard let p = rec.installedPath else { return false }
            return !fm.fileExists(atPath: p)
        }
        guard !missing.isEmpty else { return }
        // A folder that is there but can't be read says nothing about the app
        // inside it, so those records are not judged at all.
        let unreadable = Set(missing.filter { rec in
            rec.installedPath.map(Self.folderIsUnreadable) ?? false
        }.map(\.id))
        let judgeable = missing.filter { !unreadable.contains($0.id) }
        guard !judgeable.isEmpty else { return }
        // The apps still installed somewhere, each claimed by one record: the list
        // is newest first, so the newest record keeps the app it finds. An app
        // another record already points at belongs to that record, and so does the
        // app of a removal waiting out its undo window, so neither is up for
        // adoption.
        let owned = reservedAppPaths
        var found = (found ?? ExtensionRecovery.scan(folders: folders))
            .filter { !owned.contains(Self.standardizedPath($0.installedPath)) }
        var changed = false
        for rec in judgeable {
            let ids = ExtensionRecovery.bundleIDs(forAppName: rec.resolvedAppName)
            guard let i = found.firstIndex(where: { ids.contains($0.bundleID) }) else { continue }
            let path = found.remove(at: i).installedPath
            guard let index = records.firstIndex(where: { $0.id == rec.id }) else { continue }
            records[index].installedPath = path
            changed = true
        }
        if changed { persist() }
    }

    /// The refresh-button form of `recoverMoved`: the folder scan — the only
    /// expensive disk part, reading every `.app` in the install folders — runs off
    /// the main actor; only the record updates and the persist run on it. The sync
    /// form stays for launch-time and updater callers that are already off the UI
    /// path or run once.
    func recoverMovedAsync(folders: [URL] = ExtensionRecovery.installFolders) async {
        let found = await Task.detached(priority: .utility) {
            ExtensionRecovery.scan(folders: folders)
        }.value
        recoverMoved(folders: folders, found: found)
    }

    /// True when the folder holding `path` is there but can't be read, which is
    /// what an unmounted volume or a home folder on a network share looks like. A
    /// folder that is gone takes the app with it, so it is not this case.
    /// `ExtensionHealthMonitor` asks the same question before it reports a missing
    /// app as removed, so both agree on what "the app is really gone" means.
    static func folderIsUnreadable(_ path: String) -> Bool {
        let fm = FileManager.default
        let folder = URL(fileURLWithPath: path).deletingLastPathComponent().path
        var isDirectory: ObjCBool = false
        guard fm.fileExists(atPath: folder, isDirectory: &isDirectory), isDirectory.boolValue else {
            return false
        }
        return !fm.isReadableFile(atPath: folder)
    }

    /// True when the app at `path` really left the disk rather than merely leaving
    /// sight. An app that is there has not. A missing one says nothing either, on its
    /// own: it can sit on an external volume that is not mounted, or in a folder this
    /// process cannot read, and both look exactly like a deletion. A caller that acts
    /// on the absence — dropping the marker that blocks adoption, or calling the
    /// record removed — asks this first.
    static func appIsGoneFromDisk(_ path: String, volumesRoot: String = "/Volumes") -> Bool {
        guard !FileManager.default.fileExists(atPath: path) else { return false }
        return !volumeIsAbsent(path, volumesRoot: volumesRoot) && !folderIsUnreadable(path)
    }

    /// True when `path` belongs to a volume that is not mounted right now. A clean
    /// unmount takes `/Volumes/<name>` with it; an unclean one leaves the mount point
    /// behind as an empty folder. Neither holds anything, so neither says anything
    /// about the app inside it.
    static func volumeIsAbsent(_ path: String, volumesRoot: String = "/Volumes") -> Bool {
        let root = volumesRoot.hasSuffix("/") ? volumesRoot : volumesRoot + "/"
        guard path.hasPrefix(root) else { return false }
        let name = path.dropFirst(root.count).split(separator: "/").first.map(String.init) ?? ""
        guard !name.isEmpty else { return false }
        let volume = root + name
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: volume, isDirectory: &isDirectory),
              isDirectory.boolValue else { return true }
        let contents = (try? FileManager.default.contentsOfDirectory(atPath: volume)) ?? []
        return contents.isEmpty
    }

    /// One spelling of a path, so two spellings of one file compare equal.
    /// Symlinks resolve, and Unicode is normalized to the decomposed (NFD) form,
    /// so an app name spelled NFC or NFD still matches the same file on disk.
    private static func standardizedPath(_ path: String) -> String {
        URL(fileURLWithPath: path).resolvingSymlinksInPath().standardizedFileURL.path
            .decomposedStringWithCanonicalMapping
    }

    /// Takes an extension off the list at once, but waits `undoWindow` before the
    /// removal is real. `undoRemoval()` puts the record back where it was.
    /// Returns what the undo panel shows, so a caller can see whether this removal
    /// finished an earlier one.
    @discardableResult
    func remove(_ record: ConversionRecord) -> UndoRemovalNotice {
        // A removal still waiting is finished first: its window is over, and
        // leaving it pending would orphan its app on disk. Its name goes to the
        // panel, so the user learns that removal can no longer be taken back.
        let superseded = pendingRemoval?.record.name
        commitPendingRemoval()
        let index = records.firstIndex { $0.id == record.id } ?? 0
        records.removeAll { $0.id == record.id }
        persist()
        ExtensionHealthMonitor.shared.scan()
        pendingRemoval = PendingRemoval(record: record, index: index)
        persistPendingRemoval()
        let notice = UndoRemovalNotice(name: record.name, supersededName: superseded)
        UndoRemovalWindow.show(notice, history: self)
        scheduleCommit()
        return notice
    }

    /// Puts the record waiting to be removed back where it came from. Returns its
    /// name, or nil when the window ran out first and there was nothing to take
    /// back — so the caller announces only the removal that really came back.
    @discardableResult
    func undoRemoval() -> String? {
        commitTask?.cancel()
        commitTask = nil
        guard let pending = pendingRemoval else { return nil }
        // Converting the same extension again inside the window puts a record back
        // at that app. There is nothing left for undo to restore then: the app is
        // installed and listed, and a second record for one app would list the
        // extension twice — with the two rows sharing one app on disk.
        let pendingPath = pending.record.installedPath.map(Self.standardizedPath)
        if let pendingPath = pendingPath,
           records.contains(where: { $0.installedPath.map(Self.standardizedPath) == pendingPath }) {
            pendingRemoval = nil
            persistPendingRemoval()
            ExtensionHealthMonitor.shared.scan()
            return nil
        }
        records.insert(pending.record, at: min(pending.index, records.count))
        persist()
        pendingRemoval = nil
        persistPendingRemoval()
        ExtensionHealthMonitor.shared.scan()
        return pending.record.name
    }

    /// Makes the removal real now, skipping the wait. The undo panel calls this
    /// when it closes. Returns false when nothing was waiting, so a caller can
    /// tell a commit from a no-op.
    @discardableResult
    func commitPendingRemoval() -> Bool {
        commitTask?.cancel()
        commitTask = nil
        guard let pending = pendingRemoval else { return false }
        pendingRemoval = nil
        persistPendingRemoval()
        removeImmediately(pending.record)
        return true
    }

    /// Ends the removal waiting on `path` without touching the app: a fresh install
    /// owns the path again, and that app is the one Safari is already running. The
    /// saved removal goes too, so quitting inside the window cannot finish it on the
    /// next launch, and the undo panel closes on the cleared state rather than
    /// counting down over an app that is installed and listed again.
    private func finishPendingRemoval(at path: String) {
        guard let pending = pendingRemoval,
              pending.record.installedPath.map(Self.standardizedPath) == path else { return }
        commitTask?.cancel()
        commitTask = nil
        pendingRemoval = nil
        persistPendingRemoval()
        ExtensionHealthMonitor.shared.scan()
    }

    /// Starts the undo window. A second removal replaces the first one's wait.
    private func scheduleCommit() {
        commitTask?.cancel()
        commitTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: UInt64(Self.undoWindow * 1_000_000_000))
            guard !Task.isCancelled else { return }
            self.commitPendingRemoval()
        }
    }

    /// Writes the waiting removal, so quitting mid-window still finishes it on the
    /// next launch. A nil `pendingRemoval` clears the key.
    private func persistPendingRemoval() {
        guard let pendingRemoval else {
            defaults.removeObject(forKey: Self.pendingRemovalKey)
            return
        }
        do {
            defaults.set(try JSONEncoder().encode(pendingRemoval), forKey: Self.pendingRemovalKey)
        } catch {
            logStorageError("couldn't save the pending removal: \(error.localizedDescription)")
        }
    }

    private func loadPendingRemoval() -> PendingRemoval? {
        guard let data = defaults.data(forKey: Self.pendingRemovalKey) else { return nil }
        return try? JSONDecoder().decode(PendingRemoval.self, from: data)
    }

    private static let untrashedAppsKey = "history.untrashedApps"

    /// The apps to tell the user about: the ones a removal left behind that they
    /// have not dismissed yet.
    var visibleUntrashedApps: [UntrashedApp] {
        untrashedApps.filter { !$0.dismissed }
    }

    /// Remembers an app whose removal could not move it to the Trash. The record is
    /// gone but the app is still in its install folder, so without this the next
    /// scan would read it as an extension the history lost and adopt it back as a
    /// new record — undoing a removal the user asked for.
    private func rememberUntrashedApp(_ path: String, name: String) {
        let standardized = Self.standardizedPath(path)
        if let i = untrashedApps.firstIndex(where: { $0.path == standardized }) {
            // The same app failed again after the user dismissed the banner: the
            // warning is news again, so it comes back.
            guard untrashedApps[i].dismissed else { return }
            untrashedApps[i].dismissed = false
            saveUntrashedApps()
            return
        }
        untrashedApps.append(UntrashedApp(name: name, path: standardized))
        saveUntrashedApps()
    }

    /// A genuine install at that path owns it again, so the marker goes.
    private func forgetUntrashedApp(_ path: String) {
        let standardized = Self.standardizedPath(path)
        guard untrashedApps.contains(where: { $0.path == standardized }) else { return }
        untrashedApps.removeAll { $0.path == standardized }
        saveUntrashedApps()
    }

    /// True for an app a removal left behind, dismissed or not. The recovery scan
    /// asks this before adopting an app, so dismissing the banner hides the notice
    /// without putting the extension back on the list.
    func isUntrashedApp(_ path: String) -> Bool {
        let standardized = Self.standardizedPath(path)
        return untrashedApps.contains { $0.path == standardized }
    }

    /// Drops the entries whose app has left the disk — the user emptied the Trash,
    /// dragged the app elsewhere, or the retry worked. A later install at that path
    /// is adopted normally again.
    ///
    /// An app the Mac cannot see right now is not one that left: an external volume
    /// that is not mounted takes its apps with it, and dropping the marker then
    /// would let the next launch adopt the app back as a fresh record the day the
    /// volume returns — undoing a removal the user asked for. `appIsGoneFromDisk` is
    /// the same question `ExtensionHealthMonitor` asks before it calls a missing app
    /// removed, so the two agree on what "gone" means.
    func pruneUntrashedApps() {
        let present = untrashedApps.filter { !Self.appIsGoneFromDisk($0.path, volumesRoot: volumesRoot) }
        guard present.count != untrashedApps.count else { return }
        untrashedApps = present
        saveUntrashedApps()
    }

    /// Tries the move again for every app the banner lists, and returns how many
    /// are still stuck so the caller can replay the warning. An app that leaves the
    /// disk drops off the list, here and in the record that blocks adoption.
    @discardableResult
    func retryTrash() -> Int {
        guard !untrashedApps.isEmpty else { return 0 }
        var kept: [UntrashedApp] = []
        for app in untrashedApps {
            guard FileManager.default.fileExists(atPath: app.path) else { continue }
            do {
                try ExtensionUpdater.trash(URL(fileURLWithPath: app.path))
            } catch {
                logStorageError("couldn't move the app for \(app.name) to the Trash: \(error.localizedDescription)")
            }
            // The move can report success and leave the item where it was (a
            // volume without a Trash), so the disk decides, not the call.
            if FileManager.default.fileExists(atPath: app.path) { kept.append(app) }
        }
        untrashedApps = kept
        saveUntrashedApps()
        return kept.count
    }

    /// Hides the banner without letting the recovery scan adopt the app back: the
    /// path stays blocked until the app leaves the disk.
    func dismissUntrashedAlerts() {
        guard untrashedApps.contains(where: { !$0.dismissed }) else { return }
        for i in untrashedApps.indices { untrashedApps[i].dismissed = true }
        saveUntrashedApps()
    }

    /// The saved list. Wave 9 stored bare paths, so they are read back as apps named
    /// after their file, and a build that wrote this list still reads it.
    private func loadUntrashedApps() -> [UntrashedApp] {
        if let data = defaults.data(forKey: Self.untrashedAppsKey),
           let saved = try? JSONDecoder().decode([UntrashedApp].self, from: data) {
            return saved
        }
        let legacy = defaults.stringArray(forKey: Self.untrashedAppsKey) ?? []
        return legacy.map { path in
            UntrashedApp(name: URL(fileURLWithPath: path).deletingPathExtension().lastPathComponent,
                         path: path)
        }
    }

    private func saveUntrashedApps() {
        do {
            defaults.set(try JSONEncoder().encode(untrashedApps), forKey: Self.untrashedAppsKey)
        } catch {
            logStorageError("couldn't save the apps a removal left behind: \(error.localizedDescription)")
        }
    }

    /// Drop a record AND take its archived source and installed .app off disk, so
    /// auto-update can never rebuild it. The record and source go at once so the
    /// list updates immediately, and the .app follows straight away: the node
    /// engine's `--uninstall`, which also removed the login item older engines
    /// registered for native-messaging hosts, went with the engine, and the native
    /// engine takes no `--uninstall`.
    /// The .app goes to the Trash like an archived source does: it leaves the
    /// install folder at once, the user keeps the system-level undo, and a move
    /// that fails is logged instead of swallowed. An app the move leaves behind is
    /// remembered, so the recovery scan does not adopt it back.
    private func removeImmediately(_ record: ConversionRecord) {
        ExtensionUpdater.discardArchivedSource(record.sourcePath)
        store.removeIcon(id: record.id)
        records.removeAll { $0.id == record.id }
        persist()
        ExtensionHealthMonitor.shared.scan()

        guard let appPath = record.installedPath else {
            logStorageError("no installed app path for \(record.name), nothing to move to the Trash")
            return
        }
        // A removal waits out its undo window before the app leaves the disk, so the
        // same extension can be converted again inside that window. The fresh install
        // puts its app back at the same path and its record now owns it, so the
        // waiting removal finishes here without taking it: the app at that path is no
        // longer the one being removed, and the new row would read as removed with
        // its app gone seconds after the conversion reported success.
        let standardizedAppPath = Self.standardizedPath(appPath)
        guard !records.contains(where: { $0.installedPath.map(Self.standardizedPath) == standardizedAppPath })
        else { return }
        do {
            try ExtensionUpdater.trash(URL(fileURLWithPath: appPath))
        } catch {
            logStorageError("couldn't move the app for \(record.name) to the Trash: \(error.localizedDescription)")
            // A move that fails on an app the user already deleted in Finder is
            // the expected end of the removal: nothing is left on disk, so there is
            // nothing to warn about and nothing to block.
            guard FileManager.default.fileExists(atPath: appPath) else {
                forgetUntrashedApp(appPath)
                return
            }
            rememberUntrashedApp(appPath, name: record.name)
            HealthNotifications.notifyTrashFailed(name: record.name)
        }
    }

    /// True if a store extension (by CWS id) is installed — a record exists and
    /// its .app is still on disk. Drives the store page's Remove-vs-Add button.
    func isInstalled(storeId: String) -> Bool {
        records.contains { rec in
            rec.storeId == storeId
                && (rec.installedPath.map { FileManager.default.fileExists(atPath: $0) } ?? false)
        }
    }

    /// Same check keyed on the Chrome id, for sources that didn't come from
    /// the store (Edge/Opera profiles, unpacked folders).
    func isInstalled(chromeId: String) -> Bool {
        records.contains { rec in
            (rec.chromeId ?? rec.storeId) == chromeId
                && (rec.installedPath.map { FileManager.default.fileExists(atPath: $0) } ?? false)
        }
    }

    /// Every record installed from a CWS store id.
    func installs(storeId: ChromeExtensionID) -> [ConversionRecord] {
        records.filter { $0.storeId == storeId.rawValue }
    }

    /// Remove every install for a CWS store id (the store-page uninstall path):
    /// deletes each build's .app + archived source and drops the record.
    @discardableResult
    func removeByStoreId(_ storeId: ChromeExtensionID) -> Bool {
        let matches = installs(storeId: storeId)
        matches.forEach { removeImmediately($0) }
        return !matches.isEmpty
    }

    /// Writes the records. Returns false when the write failed, which is logged.
    @discardableResult
    private func persist() -> Bool {
        do {
            try store.write(records)
            return true
        } catch {
            logStorageError("couldn't save the history: \(error.localizedDescription)")
            return false
        }
    }
}
