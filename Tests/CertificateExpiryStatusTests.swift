import XCTest
@testable import Vibeduck

/// The warning the Settings banner and the expiry notice show, decided from the
/// certificate's expiry date alone. The clock is passed in, so no test waits on it.
@MainActor
final class CertificateExpiryStatusTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private let day: TimeInterval = 86_400

    func testCertificateThatExpiredNowOrEarlierIsExpired() {
        XCTAssertEqual(CertificateExpiryMonitor.status(expires: now, now: now),
                       .expired(expires: now))
        XCTAssertEqual(CertificateExpiryMonitor.status(expires: now.addingTimeInterval(-day), now: now),
                       .expired(expires: now.addingTimeInterval(-day)))
    }

    func testOneSecondLeftIsExpiringWithOneDay() {
        let expires = now.addingTimeInterval(1)
        XCTAssertEqual(CertificateExpiryMonitor.status(expires: expires, now: now),
                       .expiringSoon(days: 1, expires: expires))
    }

    func testPartialDaysRoundUp() {
        let expires = now.addingTimeInterval(2.5 * day)
        XCTAssertEqual(CertificateExpiryMonitor.status(expires: expires, now: now),
                       .expiringSoon(days: 3, expires: expires))
    }

    func testThirtyDaysLeftIsStillTheWarningWindow() {
        let expires = now.addingTimeInterval(30 * day)
        XCTAssertEqual(CertificateExpiryMonitor.status(expires: expires, now: now),
                       .expiringSoon(days: 30, expires: expires))
    }

    func testJustOverThirtyDaysIsOk() {
        let expires = now.addingTimeInterval(30 * day + 1)
        XCTAssertEqual(CertificateExpiryMonitor.status(expires: expires, now: now),
                       .ok(expires: expires))
    }

    func testFarFutureCertificateIsOk() {
        let expires = now.addingTimeInterval(365 * day)
        XCTAssertEqual(CertificateExpiryMonitor.status(expires: expires, now: now),
                       .ok(expires: expires))
    }

    func testDefaultClockIsTheCurrentTime() {
        let inAYear = Date().addingTimeInterval(365 * day)
        XCTAssertEqual(CertificateExpiryMonitor.status(expires: inAYear), .ok(expires: inAYear))
    }
}
