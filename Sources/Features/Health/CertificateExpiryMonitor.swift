import Foundation

/// Watches the Apple Development certificate extensions are signed with. Warns
/// ahead of its expiry, flags it once it has run out, and notices when a renewed
/// certificate appears, since the extensions still carry the old signature until
/// they are re-signed.
@MainActor
final class CertificateExpiryMonitor: ObservableObject {
    static let shared = CertificateExpiryMonitor()

    enum Status: Equatable {
        /// No Apple Development certificate. Not a warning here: the ad-hoc
        /// notices already cover it.
        case noCertificate
        case ok(expires: Date)
        case expiringSoon(days: Int, expires: Date)
        case expired(expires: Date)
    }

    @Published private(set) var status: Status = .noCertificate
    /// A newer certificate was found and the extensions haven't been re-signed
    /// with it yet. Cleared by a clean Re-sign all.
    @Published private(set) var renewalPending: Bool

    private static let warningWindow: TimeInterval = 30 * 86_400
    private static let notifyInterval: TimeInterval = 86_400
    private static let interval: TimeInterval = 6 * 3600
    private static let launchDelay: UInt64 = 25_000_000_000

    private enum Key {
        static let sha1 = "certificateExpiry.lastSHA1"
        static let expiry = "certificateExpiry.lastExpiry"
        static let lastNotified = "certificateExpiry.lastNotified"
        static let renewalPending = "certificateExpiry.renewalPending"
    }

    private let defaults = UserDefaults.standard
    private var timer: Timer?
    private var started = false
    private var checking = false

    private init() {
        renewalPending = UserDefaults.standard.bool(forKey: Key.renewalPending)
    }

    /// Starts the launch check and the six-hour timer. Idempotent.
    func start() {
        guard !started else { return }
        started = true
        timer = Timer.scheduledTimer(withTimeInterval: Self.interval, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.check() }
        }
        Task {
            try? await Task.sleep(nanoseconds: Self.launchDelay)
            self.check()
        }
    }

    /// Reads the certificate off the main thread, then applies the result.
    func check() {
        guard !checking else { return }
        checking = true
        Task {
            // The keychain scan and the `defaults` reads behind it block the thread
            // they wait on, so they run on a thread of their own; this task only
            // awaits the answer. A nil answer (no certificate) is a real result and
            // must still reach `apply`, so only a cancelled wait returns early.
            let found: SigningAccount.DevelopmentCertificate?
            do {
                found = try await ProcessSupervisor.offPool {
                    SigningAccount.developmentCertificateExpiry()
                }
            } catch {
                checking = false
                return
            }
            checking = false
            apply(found)
        }
    }

    /// The status for a certificate expiring at `expires`.
    static func status(expires: Date, now: Date = Date()) -> Status {
        let remaining = expires.timeIntervalSince(now)
        if remaining <= 0 { return .expired(expires: expires) }
        if remaining <= warningWindow {
            return .expiringSoon(days: Int((remaining / 86_400).rounded(.up)), expires: expires)
        }
        return .ok(expires: expires)
    }

    /// Called after a clean Re-sign all, once every extension carries the new certificate.
    func renewalResigned() {
        guard renewalPending else { return }
        renewalPending = false
        defaults.set(false, forKey: Key.renewalPending)
    }

    private func apply(_ found: SigningAccount.DevelopmentCertificate?) {
        guard let found else {
            status = .noCertificate
            return
        }
        status = Self.status(expires: found.expires)
        rememberCertificate(found)
        notifyExpiryIfDue()
    }

    /// Stores the newest certificate seen. A certificate that expires later than
    /// the stored one is a renewal: the banner and a notification follow, once.
    /// The first certificate ever seen is recorded silently. An older certificate
    /// never replaces a newer one, so two valid certificates in the keychain can't
    /// flip-flop the banner.
    private func rememberCertificate(_ found: SigningAccount.DevelopmentCertificate) {
        guard let storedExpiry = defaults.object(forKey: Key.expiry) as? Date else {
            store(found)
            return
        }
        guard found.expires > storedExpiry else { return }
        store(found)
        if defaults.string(forKey: Key.sha1) != nil {
            renewalPending = true
            defaults.set(true, forKey: Key.renewalPending)
            HealthNotifications.post(
                id: HealthNotifications.certificateRenewedID,
                title: T("cert.renewed.headline"),
                body: T("cert.renewed.description"))
        }
    }

    private func store(_ found: SigningAccount.DevelopmentCertificate) {
        defaults.set(found.sha1, forKey: Key.sha1)
        defaults.set(found.expires, forKey: Key.expiry)
    }

    /// A warning notification at most once a day while the certificate is expiring or expired.
    private func notifyExpiryIfDue(now: Date = Date()) {
        switch status {
        case .expiringSoon(let days, _):
            guard notificationDue(now: now) else { return }
            let title = days == 1
                ? T("cert.expiry.headline_one")
                : T("cert.expiry.headline_days", days)
            HealthNotifications.post(
                id: HealthNotifications.certificateExpiryID,
                title: title,
                body: T("cert.expiry.description"))
        case .expired:
            guard notificationDue(now: now) else { return }
            HealthNotifications.post(
                id: HealthNotifications.certificateExpiryID,
                title: T("cert.notify.expired.title"),
                body: T("cert.expiry.description_expired"))
        case .noCertificate, .ok:
            return
        }
        defaults.set(now, forKey: Key.lastNotified)
    }

    private func notificationDue(now: Date) -> Bool {
        guard let last = defaults.object(forKey: Key.lastNotified) as? Date else { return true }
        return now.timeIntervalSince(last) >= Self.notifyInterval
    }
}
