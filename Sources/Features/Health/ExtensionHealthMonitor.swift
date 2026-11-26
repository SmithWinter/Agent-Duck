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
    private static let confirmDelay: UInt64 = 5_000_000_000

    private var history: ConversionHistory?
    private var timer: Timer?
    private var scanTask: Task<Void, Never>?
    private var rescanQueued = false
    private var delayedScan: Task<Void, Never>?
    private var confirmScan: Task<Void, Never>?
    private let defaults = UserDefaults.standard

    private init() {}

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
            let found = try? await ProcessSupervisor.offPool { () -> [ConversionRecord.ID: ExtensionResigner.Health] in
                var result: [ConversionRecord.ID: ExtensionResigner.Health] = [:]
                for target in targets {
                    let health = ExtensionResigner.health(appPath: target.path)
                    if health.isIssue { result[target.id] = health }
                }
                return result
            }
            scanTask = nil
            // A sweep that was stopped before it read anything leaves the badges as
            // they are rather than reporting every extension healthy.
            guard let found else { return }
            var toApply = found
            if !confirming, toApply.values.contains(.notRegistered) {
                toApply = toApply.filter { $0.value != .notRegistered }
                confirmScan?.cancel()
                confirmScan = Task { @MainActor in
                    try? await Task.sleep(nanoseconds: Self.confirmDelay)
                    guard !Task.isCancelled else { return }
                    self.scan(confirming: true)
                }
            }
            apply(toApply)
            if rescanQueued {
                rescanQueued = false
                scan()
            }
        }
    }

    private func apply(_ found: [ConversionRecord.ID: ExtensionResigner.Health]) {
        guard let history else { return }
        // A record removed while the scan ran must not keep its badge.
        let live = Set(history.records.map(\.id))
        let current = found.filter { live.contains($0.key) }
        issues = current
        announce(current, records: history.records)
    }

    /// Notifies only when a problem is new since the last announcement. Problems
    /// that have cleared are dropped from the stored set, so one that comes back
    /// is announced again.
    private func announce(_ current: [ConversionRecord.ID: ExtensionResigner.Health],
                          records: [ConversionRecord]) {
        let pairs = Set(current.map { "\($0.key.uuidString):\($0.value.rawValue)" })
        let announced = Set(defaults.stringArray(forKey: Self.announcedKey) ?? [])
        defaults.set(pairs.sorted(), forKey: Self.announcedKey)
        guard !current.isEmpty, !pairs.subtracting(announced).isEmpty else { return }

        let lines = records.compactMap { rec -> String? in
            guard let problem = current[rec.id] else { return nil }
            return "\(rec.name): \(problem.problem)"
        }
        var body = lines.prefix(3).joined(separator: "\n")
        if lines.count > 3 { body += "\n" + T("menubar.deliveries.more", lines.count - 3) }
        HealthNotifications.post(id: HealthNotifications.extensionsID,
                                 title: Self.headline(count: current.count),
                                 body: body)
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
