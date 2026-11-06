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
        case .unsigned: return String(localized: "Safari can't load it: the app isn't signed")
        case .notRegistered: return String(localized: "Safari doesn't know about it — Fix to register it again")
        }
    }

    /// The tooltip for a row's problem, where the label alone doesn't say what to do.
    var help: String {
        switch self {
        case .adHoc:
            return String(localized: "This build has no Apple signature, so Safari only loads it while Allow Unsigned Extensions is on in the Develop menu. Use Re-sign to sign it with your Apple Development certificate.")
        case .notRegistered:
            return String(localized: "Safari has no record of this extension, so it won't appear in Safari's Extensions settings. Fix registers it again.")
        default:
            return ""
        }
    }
}

/// Watches every converted extension for problems Safari would hide or disable,
/// and tells the user about new ones: a notification, a badge on the menu-bar
/// icon, and a banner in Settings → Extensions.
@MainActor
final class ExtensionHealthMonitor: ObservableObject {
    static let shared = ExtensionHealthMonitor()

    /// Record id → its problem, for every installed extension that isn't healthy.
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

    private var history: ConversionHistory?
    private var timer: Timer?
    private var scanTask: Task<Void, Never>?
    private var rescanQueued = false
    private var delayedScan: Task<Void, Never>?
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
    func scan() {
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
            let found = await Task.detached(priority: .utility) { () -> [ConversionRecord.ID: ExtensionResigner.Health] in
                var result: [ConversionRecord.ID: ExtensionResigner.Health] = [:]
                for target in targets {
                    let health = ExtensionResigner.health(appPath: target.path)
                    if health != .ok { result[target.id] = health }
                }
                return result
            }.value
            scanTask = nil
            apply(found)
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
        if lines.count > 3 { body += "\n" + String(localized: "and \(lines.count - 3) more") }
        HealthNotifications.post(id: HealthNotifications.extensionsID,
                                 title: Self.headline(count: current.count),
                                 body: body)
    }

    /// "Agent D found a problem with 1 extension" or "N extensions need attention".
    static func headline(count: Int) -> String {
        count == 1
            ? String(localized: "Agent D found a problem with 1 extension")
            : String(localized: "Agent D found problems with \(count) extensions")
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
