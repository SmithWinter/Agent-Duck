import AppKit
import Combine
import Foundation
@preconcurrency import UserNotifications

extension ExtensionResigner.Health {
    /// What is wrong with an installed extension, in the words the Settings rows,
    /// the banner and the notification all use. Empty when the extension is healthy.
    var problem: String {
        switch self {
        case .ok: return ""
        case .adHoc: return String(localized: "No Apple signature: Safari turns it off every time it quits")
        case .missingSandbox: return String(localized: "Safari can't load it: signature lost its sandbox entitlement")
        case .invalidSignature: return String(localized: "Safari can't load it: the signature no longer matches the app — Fix to re-sign it")
        case .unsigned: return String(localized: "Safari can't load it: the app isn't signed")
        case .notRegistered: return String(localized: "Safari doesn't know about it — Fix to register it again")
        case .disabledInSafari: return String(localized: "Registered, but turned off in Safari — turn it on in Safari Settings → Extensions")
        case .native: return String(localized: "This is Safari's own extension — Agent Duck doesn't manage it")
        }
    }

    /// True when Safari can't load the extension as it stands. A native host is
    /// not one of those: it isn't this app's extension to fix, so it never reaches
    /// the banner, the menu-bar badge or a notification.
    var isIssue: Bool {
        self != .ok && self != .native
    }
}

/// Watches every converted extension for problems Safari would hide or disable,
/// and tells the user about new ones: a notification, a badge on the menu-bar
/// icon, and a banner in Settings → Extensions.
@MainActor
final class ExtensionHealthMonitor: ObservableObject {
    static let shared = ExtensionHealthMonitor()

    /// Record id → its problem, for every installed extension that isn't healthy.
    /// Safari's own extensions are not in it: their state is reported on the row,
    /// and nothing about them needs the user's attention.
    @Published private(set) var issues: [ConversionRecord.ID: ExtensionResigner.Health] = [:]
    /// Records whose `notRegistered` finding is held back pending the confirming
    /// scan. Rows read this so the pill does not flash the unconfirmed finding
    /// through the signature fallback while the monitor deliberately hides it.
    @Published private(set) var pendingConfirmation: Set<ConversionRecord.ID> = []

    /// Records whose converted app is no longer on disk. Kept apart from `issues`:
    /// deleting the app is the user's decision, not a fault Safari or the signature
    /// produced, so it earns no menu-bar badge, no banner and no Fix All entry.
    /// The record stays in history with its installed path, so the row can say
    /// where the app used to be and offer to convert the extension again.
    @Published private(set) var removed: Set<ConversionRecord.ID> = []
    /// Records whose removal is held back pending the confirming scan, so an app
    /// moved to another install folder does not flash as removed before
    /// `ConversionHistory.recoverMoved` re-points it.
    private(set) var pendingRemovedConfirmation: Set<ConversionRecord.ID> = []

    /// The "record:problem" and "record:removed" pairs already announced, so a
    /// finding that stays put is not announced again, on this launch or the next.
    static let announcedKey = "extensionHealth.announced"
    private static let removedPairSuffix = "removed"
    private static let interval: TimeInterval = 6 * 3600
    /// Launch scans wait so they don't compete with the window coming up.
    private static let launchDelay: UInt64 = 20_000_000_000
    /// After a conversion the CLI may still be registering the extension with
    /// Safari, and checking earlier would report it as unregistered.
    private static let conversionDelay: UInt64 = 10_000_000_000
    /// A `notRegistered` finding or a missing app from a first pass is confirmed by
    /// a second scan this long after it: PlugInKit's database can be mid-rescan,
    /// and an app moving between install folders is briefly missing everywhere.
    private static let defaultConfirmDelay: UInt64 = 5_000_000_000
    /// A folder event is one of a burst (Finder moves to the Trash, an engine
    /// writes its staging folder), so the scan waits for the burst to settle.
    private static let watcherDelay: UInt64 = 1_500_000_000
    /// Coming back to the app is the cheapest moment to look again, but two
    /// activations a second apart (a sheet closing, a window raised) must not run
    /// two scans.
    private static let activationDelay: UInt64 = 500_000_000
    private static let activationThrottle: TimeInterval = 10
    /// A history with a hundred apps in a hundred folders would open a descriptor
    /// per folder; the folders are normally one or two, and the rest are covered by
    /// the activation and periodic scans.
    private static let maxWatchedFolders = 16

    private var history: ConversionHistory?
    private var timer: Timer?
    var scanTask: Task<Void, Never>?
    private var rescanQueued = false
    private var rescanConfirming = false
    private var delayedScan: Task<Void, Never>?
    private var confirmScan: Task<Void, Never>?
    private var watcher: InstallFolderWatcher?
    private var recordsWatch: AnyCancellable?
    private var untrashedWatch: AnyCancellable?
    private var activationObserver: NSObjectProtocol?
    private var lastActivationScan: Date?
    private let defaults: UserDefaults

    /// The health sweep over the installed apps. A test replaces it, so the
    /// confirm flow can be driven without spawning pluginkit.
    var sweep: @Sendable ([(id: ConversionRecord.ID, path: String)]) async throws
        -> [ConversionRecord.ID: ExtensionResigner.Health] = { targets in
        try await ProcessSupervisor.offPool {
            var result: [ConversionRecord.ID: ExtensionResigner.Health] = [:]
            for target in targets {
                let health = ExtensionResigner.health(appPath: target.path)
                if health.isIssue { result[target.id] = health }
            }
            return result
        }
    }
    /// Where announcements go. A test counts them instead of posting.
    var postNotification: @Sendable (String, String, String) -> Void = { id, title, body in
        HealthNotifications.post(id: id, title: title, body: body)
    }
    /// The delay before the confirming scan. An instance property so a test can
    /// shrink it.
    var confirmDelay: UInt64 = ExtensionHealthMonitor.defaultConfirmDelay

    private init() {
        self.defaults = .standard
    }

    /// Test seam: a monitor with its own history, defaults store, sweep and
    /// notification sink.
    init(history: ConversionHistory, defaults: UserDefaults,
         sweep: @escaping @Sendable ([(id: ConversionRecord.ID, path: String)]) async throws
            -> [ConversionRecord.ID: ExtensionResigner.Health],
         post: @escaping @Sendable (String, String, String) -> Void) {
        self.history = history
        self.defaults = defaults
        self.sweep = sweep
        self.postNotification = post
    }

    /// Starts the launch scan, the six-hour timer, the install-folder watcher and
    /// the activation scan. Idempotent.
    func start(history: ConversionHistory) {
        guard self.history == nil else { return }
        self.history = history
        timer = Timer.scheduledTimer(withTimeInterval: Self.interval, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.scan() }
        }
        // The app is menu-bar resident, so a window being raised is not the only
        // way back: every activation is a cheap chance to notice a deletion.
        activationObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.scanOnActivation() }
        }
        let watcher = InstallFolderWatcher()
        self.watcher = watcher
        watchFolders(of: history.records, untrashed: history.untrashedApps)
        recordsWatch = history.$records
            .dropFirst()
            .sink { [weak self] records in
                Task { @MainActor in
                    guard let self else { return }
                    self.watchFolders(of: records, untrashed: self.history?.untrashedApps ?? [])
                }
            }
        // The list of apps a removal left behind changes on its own: a retry that
        // works, a dismissal, a prune. Its folders stay watched even when the
        // record list is empty, so the deletion that clears the warning is a
        // watched event rather than something the next hourly scan finds.
        untrashedWatch = history.$untrashedApps
            .dropFirst()
            .sink { [weak self] apps in
                Task { @MainActor in
                    guard let self, let history = self.history else { return }
                    self.watchFolders(of: history.records, untrashed: apps)
                }
            }
        scanSoon(after: Self.launchDelay)
    }

    /// A scan after the app comes back to the front, at most one every ten
    /// seconds. It catches the volume that just mounted and the folder that was
    /// created after a conversion, neither of which a watched descriptor covers.
    func scanOnActivation() {
        let now = Date()
        if let last = lastActivationScan, now.timeIntervalSince(last) < Self.activationThrottle {
            return
        }
        lastActivationScan = now
        scanSoon(after: Self.activationDelay)
    }

    /// Points the watcher at the folders the installed apps live in. The apps a
    /// failed removal left behind are included even when no record is left: their
    /// parent folder is where the deletion happens that clears the warning.
    private func watchFolders(of records: [ConversionRecord], untrashed: [UntrashedApp] = []) {
        watcher?.update(folders: Self.watchedFolders(for: records, untrashed: untrashed)) { [weak self] in
            self?.folderChanged()
        }
    }

    /// The distinct parent folders of the installed apps that exist and can be
    /// read, so one folder with no permission cannot open a descriptor that never
    /// fires. `untrashed` adds the folders of apps a removal could not move.
    static func watchedFolders(for records: [ConversionRecord],
                               untrashed: [UntrashedApp] = []) -> Set<String> {
        let fm = FileManager.default
        let paths = records.compactMap { rec -> String? in
            guard let path = rec.installedPath, !path.isEmpty else { return nil }
            return path
        } + untrashed.map(\.path)
        let folders = paths.compactMap { path -> String? in
            let folder = URL(fileURLWithPath: path).deletingLastPathComponent()
                .resolvingSymlinksInPath().standardizedFileURL.path
            var isDirectory: ObjCBool = false
            guard fm.fileExists(atPath: folder, isDirectory: &isDirectory), isDirectory.boolValue else {
                return nil
            }
            return folder
        }
        return Set(folders.sorted().prefix(Self.maxWatchedFolders))
    }

    /// A watched folder changed. A re-sign or a conversion writes the same folders
    /// and runs its own scan afterwards; scanning under them could read a bundle
    /// mid-swap, so their events are skipped.
    private func folderChanged() {
        guard !BulkActions.shared.resignBusy, !ConverterViewModel.shared.isRunning else { return }
        scanSoon(after: Self.watcherDelay)
    }

    /// Drops a record from the removed set at once, before the post-conversion
    /// scan confirms it. A successful rebuild writes the app back where it was, and
    /// the row must stop saying the app is gone the moment the run lands — waiting
    /// for the delayed scan left it reading as removed for ten seconds after the
    /// install it just finished.
    func clearRemoved(_ id: ConversionRecord.ID) {
        removed.remove(id)
        pendingRemovedConfirmation.remove(id)
    }

    /// A scan once things have settled. Repeated calls share one pending scan.
    func scanSoon(after delay: UInt64? = nil) {
        let wait = delay ?? Self.conversionDelay
        delayedScan?.cancel()
        delayedScan = Task { @MainActor in
            try? await Task.sleep(nanoseconds: wait)
            guard !Task.isCancelled else { return }
            self.scan()
        }
    }

    /// Checks every installed extension. The checks run off the main thread. A
    /// request that arrives mid-scan runs once more afterwards, so scans never overlap.
    /// A `notRegistered` finding — and a missing app, the first pass of a removal —
    /// is held back and confirmed by a second scan before it is applied, so a
    /// PlugInKit rescan window cannot raise a false pill, and an app on its way to
    /// another install folder is not called deleted before `recoverMoved` re-points
    /// it.
    func scan(confirming: Bool = false) {
        guard let history else { return }
        // A warning about an app still on disk stops existing the moment the app
        // leaves it, so every scan starts by dropping the ones that are gone.
        history.pruneUntrashedApps()
        guard scanTask == nil else {
            rescanQueued = true
            // A confirming pass that arrives mid-scan must stay confirming when it
            // is replayed: replayed as non-confirming, the held-back finding would be
            // suppressed a second time and a new confirmation scheduled for it.
            if confirming { rescanConfirming = true }
            return
        }
        let records = history.records
        let fm = FileManager.default
        var targets: [(id: ConversionRecord.ID, path: String)] = []
        var missing: Set<ConversionRecord.ID> = []
        for rec in records {
            guard let path = rec.installedPath, !path.isEmpty else { continue }
            if fm.fileExists(atPath: path) {
                targets.append((rec.id, path))
            } else if Self.reportsAsRemoved(path) {
                // A nil path means the app was never installed, so it can never be
                // removed; only a path that was installed and is now gone counts.
                missing.insert(rec.id)
            }
        }
        scanTask = Task {
            // Each health check spawns `pluginkit` and blocks the thread it waits
            // on, so the sweep gets a thread of its own instead of a pool thread
            // the re-sign's own continuation needs.
            let found = try? await sweep(targets)
            scanTask = nil
            // A sweep that was stopped before it read anything leaves the badges as
            // they are rather than reporting every extension healthy — but the
            // request that arrived while it ran is still owed a scan, so it is
            // replayed here too.
            guard let found else {
                drainQueuedScan()
                return
            }
            let split = Self.splitForConfirmation(found, confirming: confirming,
                                                  pendingConfirmation: pendingConfirmation,
                                                  visible: issues)
            // A sweep takes a while, and a conversion that finishes inside it writes
            // its app back. The removal candidates are read against the disk again
            // here: a scan that started before that install would otherwise report
            // the extension as removed and keep it there until the next scan, even
            // though `clearRemoved` had already dropped it.
            let stillMissing = missing.filter { Self.stillMissing($0, in: records) }
            let removal = Self.splitRemovedForConfirmation(stillMissing, confirming: confirming,
                                                           pending: pendingRemovedConfirmation,
                                                           visible: removed)
            let toApply = split.toApply
            let heldBack = split.heldBack
            if !heldBack.isEmpty || !removal.heldBack.isEmpty {
                confirmScan?.cancel()
                confirmScan = Task { @MainActor in
                    try? await Task.sleep(nanoseconds: self.confirmDelay)
                    guard !Task.isCancelled else { return }
                    self.scan(confirming: true)
                }
            }
            apply(toApply, heldBack: heldBack,
                  removed: removal.toApply, heldBackRemoved: removal.heldBack)
            drainQueuedScan()
        }
    }

    /// True when a record's app is off disk right now, asked again after a sweep so
    /// an app a conversion wrote back inside that sweep is not read as a removal. A
    /// record with no path was never installed, so it can never be removed either.
    private static func stillMissing(_ id: ConversionRecord.ID, in records: [ConversionRecord]) -> Bool {
        guard let rec = records.first(where: { $0.id == id }),
              let path = rec.installedPath, !path.isEmpty else { return false }
        return !FileManager.default.fileExists(atPath: path)
    }

    /// True when a missing app is really gone rather than somewhere this process
    /// cannot see it: an external volume that is not mounted, or a folder it has no
    /// permission to read. Both say nothing about the app, so neither is reported
    /// as a removal.
    static func reportsAsRemoved(_ path: String) -> Bool {
        let prefix = "/Volumes/"
        if path.hasPrefix(prefix) {
            let name = path.dropFirst(prefix.count).split(separator: "/").first.map(String.init) ?? ""
            let volume = prefix + name
            if !name.isEmpty, !FileManager.default.fileExists(atPath: volume) { return false }
        }
        return !ConversionHistory.folderIsUnreadable(path)
    }

    /// Runs the scan that was requested while another one was in flight, with the
    /// confirming flag it asked for. Both are cleared first: a stale flag would
    /// apply a held-back `notRegistered` finding on a scan nobody asked for, and a
    /// flag left set would fire this replay on some later scan instead of now.
    private func drainQueuedScan() {
        guard rescanQueued else { return }
        let replayConfirming = rescanConfirming
        rescanQueued = false
        rescanConfirming = false
        scan(confirming: replayConfirming)
    }

    /// Splits a sweep's findings into what applies now and what is held back for a
    /// confirming scan. `notRegistered` findings are always held back on a first
    /// pass, so a PlugInKit rescan window cannot raise a false pill. On a confirming
    /// pass, findings already pending confirmation are the ones this pass exists to
    /// confirm, so they apply — and so does a finding already on screen
    /// (`visible`), otherwise a persistent problem would be held back on every
    /// confirming pass and reschedule one forever. Only a brand-new first-ever
    /// finding — a different record whose pluginkit sample flaked inside this
    /// window — is held back for a confirmation of its own. Pure, so tests pin the
    /// contract without timers.
    static func splitForConfirmation(
        _ found: [ConversionRecord.ID: ExtensionResigner.Health],
        confirming: Bool,
        pendingConfirmation: Set<ConversionRecord.ID>,
        visible: [ConversionRecord.ID: ExtensionResigner.Health]
    ) -> (toApply: [ConversionRecord.ID: ExtensionResigner.Health],
         heldBack: [ConversionRecord.ID: ExtensionResigner.Health]) {
        let heldBack = found.filter { $0.value == .notRegistered
            && (!confirming
                || (!pendingConfirmation.contains($0.key) && visible[$0.key] != $0.value)) }
        guard !heldBack.isEmpty else { return (found, [:]) }
        return (found.filter { !heldBack.keys.contains($0.key) }, heldBack)
    }

    /// The same hold-back for a missing app: a first pass never applies a removal,
    /// because an app the user just dragged to another install folder is briefly
    /// missing everywhere. On the confirming pass, a removal already pending or
    /// already on screen is what that pass exists to confirm, so it applies; a
    /// brand-new one waits for a confirmation of its own. Pure, so tests pin the
    /// contract without timers.
    static func splitRemovedForConfirmation(
        _ found: Set<ConversionRecord.ID>,
        confirming: Bool,
        pending: Set<ConversionRecord.ID>,
        visible: Set<ConversionRecord.ID>
    ) -> (toApply: Set<ConversionRecord.ID>, heldBack: Set<ConversionRecord.ID>) {
        let heldBack = found.filter { !confirming || (!pending.contains($0) && !visible.contains($0)) }
        return (found.subtracting(heldBack), heldBack)
    }

    /// Applies one scan's findings. `heldBack` are the `notRegistered` findings this
    /// pass is holding back for the confirming scan; `removed`/`heldBackRemoved`
    /// are the same split for missing apps, and `removed` nil keeps the current
    /// removal set (a caller that only has health findings). Internal so a test can
    /// drive the confirm contract directly.
    func apply(_ found: [ConversionRecord.ID: ExtensionResigner.Health],
               heldBack: [ConversionRecord.ID: ExtensionResigner.Health] = [:],
               removed foundRemoved: Set<ConversionRecord.ID>? = nil,
               heldBackRemoved: Set<ConversionRecord.ID> = []) {
        guard let history else { return }
        // A record removed while the scan ran must not keep its badge.
        let live = Set(history.records.map(\.id))
        var current = found.filter { live.contains($0.key) }
        let held = heldBack.filter { live.contains($0.key) }
        let announced = Set(defaults.stringArray(forKey: Self.announcedKey) ?? [])
        // A held-back finding the user was already told about — or that is already
        // on screen — stays visible through the confirmation window, so the pill
        // does not flap on every scan. Only a first-ever finding is hidden until
        // the second scan confirms it.
        for (id, health) in held {
            if issues[id] == health || announced.contains(Self.pair(id, health)) {
                current[id] = health
            } else {
                current[id] = nil
            }
        }
        // The same rule for a held-back removal, which keeps its state when the user
        // was already told, so the row does not flicker back to healthy mid-window.
        var keptRemoved: Set<ConversionRecord.ID>
        if let foundRemoved {
            keptRemoved = foundRemoved.filter { live.contains($0) }
        } else {
            keptRemoved = removed.filter { live.contains($0) }
        }
        let heldRemoved = heldBackRemoved.filter { live.contains($0) }
        for id in heldRemoved {
            if removed.contains(id) || announced.contains(Self.removedPair(id)) {
                keptRemoved.insert(id)
            } else {
                keptRemoved.remove(id)
            }
        }
        issues = current
        pendingConfirmation = Set(held.filter { current[$0.key] == nil }.map(\.key))
        pendingRemovedConfirmation = Set(heldRemoved.filter { !keptRemoved.contains($0) })
        removed = keptRemoved
        announce(current, heldBack: held, removed: keptRemoved, records: history.records)
    }

    private static func pair(_ id: ConversionRecord.ID, _ health: ExtensionResigner.Health) -> String {
        "\(id.uuidString):\(health.rawValue)"
    }

    private static func removedPair(_ id: ConversionRecord.ID) -> String {
        "\(id.uuidString):\(removedPairSuffix)"
    }

    /// Notifies only when a problem or a removal is new since the last
    /// announcement. Findings that have cleared are dropped from the stored set, so
    /// one that comes back is announced again — including a removal: reinstalling
    /// the app publishes a scan without its pair, so a later deletion is news
    /// again. A held-back pair the user was already told about stays in the stored
    /// set, so the confirming scan does not read it as new and post twice.
    ///
    /// Both kinds of pair are written in one call: the health pairs alone would
    /// drop every removal pair on the next scan and re-announce a removal that has
    /// not changed.
    private func announce(_ current: [ConversionRecord.ID: ExtensionResigner.Health],
                          heldBack: [ConversionRecord.ID: ExtensionResigner.Health],
                          removed: Set<ConversionRecord.ID>,
                          records: [ConversionRecord]) {
        let pairs = Set(current.map { Self.pair($0.key, $0.value) })
        let announced = Set(defaults.stringArray(forKey: Self.announcedKey) ?? [])
        let heldPairs = Set(heldBack.map { Self.pair($0.key, $0.value) })
        let removedPairs = Set(removed.map(Self.removedPair))
        defaults.set(pairs.union(announced.intersection(heldPairs)).union(removedPairs).sorted(),
                     forKey: Self.announcedKey)

        if !current.isEmpty, !pairs.subtracting(announced).isEmpty {
            let lines = records.compactMap { rec -> String? in
                guard let problem = current[rec.id] else { return nil }
                return "\(rec.name): \(problem.problem)"
            }
            var body = lines.prefix(3).joined(separator: "\n")
            if lines.count > 3 { body += "\n" + T("menubar.deliveries.more", lines.count - 3) }
            postNotification(HealthNotifications.extensionsID,
                             Self.headline(count: current.count),
                             body)
        }

        let newRemovals = removedPairs.subtracting(announced)
        let newlyRemoved = removed.filter { newRemovals.contains(Self.removedPair($0)) }
        guard !newlyRemoved.isEmpty else { return }
        let affected = records.filter { newlyRemoved.contains($0.id) }
        let body: String
        if affected.count == 1 {
            body = T("health.notify.removed.body_one", NSString(string: affected[0].name))
        } else {
            var lines = affected.prefix(3).map(\.name).joined(separator: "\n")
            if affected.count > 3 { lines += "\n" + T("menubar.deliveries.more", affected.count - 3) }
            body = lines
        }
        let headline = affected.count == 1
            ? T("health.notify.removed.headline_one")
            : T("health.notify.removed.headline_many", affected.count)
        postNotification(HealthNotifications.extensionsRemovedID, headline, body)
    }

    /// "1 extension needs attention" or "N extensions need attention", in the active mode's voice.
    @MainActor
    static func headline(count: Int) -> String {
        count == 1
            ? T("health.notify.headline_one")
            : T("health.notify.headline_many", count)
    }
}

/// The one place the app's own notifications are posted and routed, so the
/// extension and certificate monitors share an authorization prompt and a click
/// handler.
@MainActor
enum HealthNotifications {
    static let extensionsID = "extension-health"
    /// Deleted from Finder rather than faulty: its own identifier, so its banner
    /// never replaces a problem notification that is still up.
    static let extensionsRemovedID = "extension-removed"
    static let certificateExpiryID = "certificate-expiry"
    static let certificateRenewedID = "certificate-renewed"
    /// A removal that could not move the app to the Trash. Its own identifier, so
    /// it never replaces a health or removal notice that is still up.
    static let trashFailedID = "trash-failed"

    /// Posts one notification. A fixed identifier replaces the previous banner
    /// instead of stacking. Nonisolated because the authorization callback runs
    /// on a background queue.
    nonisolated static func post(id: String, title: String, body: String) {
        let center = UNUserNotificationCenter.current()
        // Authorization prompts only on the first call; later calls return the stored answer.
        center.requestAuthorization(options: [.alert, .sound]) { granted, _ in
            guard granted else { return }
            let content = UNMutableNotificationContent()
            content.title = title
            content.body = body
            content.sound = .default
            center.add(UNNotificationRequest(identifier: id, content: content, trigger: nil))
        }
    }

    /// Posts the notice that a removal left its app on disk. The undo window has
    /// just run out, so the user may be in another app by now: the notification is
    /// where they learn the extension is still loadable in Safari. The test host
    /// posts nothing, the same as the other launch-time side effects.
    static func notifyTrashFailed(name: String) {
        guard !TestHost.isRunning else { return }
        let mode = ModeStore.shared.mode
        post(id: trashFailedID,
             title: copy("settings.extensions.trash_failed.title_one", mode: mode,
                         args: [name]),
             body: copy("settings.extensions.trash_failed.detail", mode: mode))
    }

    /// Opens Settings on a page, bringing the window forward.
    static func openSettings(_ tab: SettingsTab) {
        SettingsNavigation.shared.selectedTab = tab
        SettingsWindowController.show(vm: ConverterViewModel.shared)
    }

    /// The Settings page a notification's click should open, or nil for the main window.
    static func page(for identifier: String) -> SettingsTab? {
        switch identifier {
        case extensionsID, extensionsRemovedID, trashFailedID: return .extensions
        case certificateExpiryID, certificateRenewedID: return .general
        default: return nil
        }
    }
}
