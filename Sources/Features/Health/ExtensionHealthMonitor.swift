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

    /// The "record:problem" pairs already announced, so a problem that stays
    /// put is not announced again, on this launch or the next.
    private static let announcedKey = "extensionHealth.announced"
    private static let interval: TimeInterval = 6 * 3600
    /// Launch scans wait so they don't compete with the window coming up.
    private static let launchDelay: UInt64 = 20_000_000_000
    /// After a conversion the CLI may still be registering the extension with
    /// Safari, and checking earlier would report it as unregistered.
    private static let conversionDelay: UInt64 = 10_000_000_000
    /// A `notRegistered` finding from a first pass is confirmed by a second scan
    /// this long after it: PlugInKit's database can be mid-rescan and list nothing
    /// for a registered extension, and one empty listing would otherwise stick as
    /// a false pill until the next six-hour scan.
    private static let defaultConfirmDelay: UInt64 = 5_000_000_000

    private var history: ConversionHistory?
    private var timer: Timer?
    var scanTask: Task<Void, Never>?
    private var rescanQueued = false
    private var rescanConfirming = false
    private var delayedScan: Task<Void, Never>?
    private var confirmScan: Task<Void, Never>?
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

    /// Starts the launch scan and the six-hour timer. Idempotent.
    func start(history: ConversionHistory) {
        guard self.history == nil else { return }
        self.history = history
        timer = Timer.scheduledTimer(withTimeInterval: Self.interval, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.scan() }
        }
        scanSoon(after: Self.launchDelay)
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
    /// A `notRegistered` finding from a first pass is held back and confirmed by a
    /// second scan before it is applied, so a PlugInKit rescan window cannot raise
    /// a false "not registered" pill that sticks for hours.
    func scan(confirming: Bool = false) {
        guard let history else { return }
        guard scanTask == nil else {
            rescanQueued = true
            // A confirming pass that arrives mid-scan must stay confirming when it
            // is replayed: replayed as non-confirming, the held-back finding would be
            // suppressed a second time and a new confirmation scheduled for it.
            if confirming { rescanConfirming = true }
            return
        }
        let targets = history.records.compactMap { rec -> (id: ConversionRecord.ID, path: String)? in
            guard let path = rec.installedPath, FileManager.default.fileExists(atPath: path) else { return nil }
            return (rec.id, path)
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
            let toApply = split.toApply
            let heldBack = split.heldBack
            if !heldBack.isEmpty {
                confirmScan?.cancel()
                confirmScan = Task { @MainActor in
                    try? await Task.sleep(nanoseconds: self.confirmDelay)
                    guard !Task.isCancelled else { return }
                    self.scan(confirming: true)
                }
            }
            apply(toApply, heldBack: heldBack)
            drainQueuedScan()
        }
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

    /// Applies one scan's findings. `heldBack` are the `notRegistered` findings this
    /// pass is holding back for the confirming scan. Internal so a test can drive
    /// the confirm contract directly.
    func apply(_ found: [ConversionRecord.ID: ExtensionResigner.Health],
               heldBack: [ConversionRecord.ID: ExtensionResigner.Health] = [:]) {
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
        issues = current
        pendingConfirmation = Set(held.filter { current[$0.key] == nil }.map(\.key))
        announce(current, heldBack: held, records: history.records)
    }

    private static func pair(_ id: ConversionRecord.ID, _ health: ExtensionResigner.Health) -> String {
        "\(id.uuidString):\(health.rawValue)"
    }

    /// Notifies only when a problem is new since the last announcement. Problems
    /// that have cleared are dropped from the stored set, so one that comes back
    /// is announced again. A held-back pair the user was already told about stays
    /// in the stored set, so the confirming scan does not read it as new and post
    /// the notification a second time.
    private func announce(_ current: [ConversionRecord.ID: ExtensionResigner.Health],
                          heldBack: [ConversionRecord.ID: ExtensionResigner.Health],
                          records: [ConversionRecord]) {
        let pairs = Set(current.map { Self.pair($0.key, $0.value) })
        let announced = Set(defaults.stringArray(forKey: Self.announcedKey) ?? [])
        let heldPairs = Set(heldBack.map { Self.pair($0.key, $0.value) })
        defaults.set(pairs.union(announced.intersection(heldPairs)).sorted(), forKey: Self.announcedKey)
        guard !current.isEmpty, !pairs.subtracting(announced).isEmpty else { return }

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
    static let certificateExpiryID = "certificate-expiry"
    static let certificateRenewedID = "certificate-renewed"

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

    /// Opens Settings on a page, bringing the window forward.
    static func openSettings(_ tab: SettingsTab) {
        SettingsNavigation.shared.selectedTab = tab
        SettingsWindowController.show(vm: ConverterViewModel.shared)
    }

    /// The Settings page a notification's click should open, or nil for the main window.
    static func page(for identifier: String) -> SettingsTab? {
        switch identifier {
        case extensionsID: return .extensions
        case certificateExpiryID, certificateRenewedID: return .general
        default: return nil
        }
    }
}
