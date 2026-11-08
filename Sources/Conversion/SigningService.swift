import Foundation

/// The signing answers a conversion or a batch reads before it starts: which Apple
/// teams this Mac can sign with, and whether Xcode knows about an Apple ID at all.
/// Reading them shells out and scans the keychain, so they are measured off the
/// main actor, and `ToolchainProbe` caches them until the app next becomes active.
/// Callers await the answer and never block on it.
enum SigningService {
    struct Answer: Equatable, Sendable {
        /// Every team this Mac can sign with, best first.
        let teams: [SigningAccount.Team]
        /// Whether Xcode knows about an Apple ID, even one with no team yet. This is
        /// what tells "never signed in" apart from "signed in, no certificate yet".
        let xcodeAccountPresent: Bool
    }

    /// The current answer, measured on first use and then served from the probe's cache.
    static func answer(probe: ToolchainProbe = .shared) async -> Answer {
        let snapshot = await probe.snapshot()
        return Answer(teams: snapshot.teams, xcodeAccountPresent: snapshot.xcodeAccountPresent)
    }
}
