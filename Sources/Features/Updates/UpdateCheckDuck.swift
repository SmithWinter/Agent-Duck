import AppKit
import SwiftUI

/// The duck on the check-update scenes: the badge that rides the checking sheet
/// on the key window, and the one beside each result alert.
///
/// `CheckProgressContent` already draws the checking badge for the windowless
/// path; this is the same badge for the sheeted one, plus the three poses the
/// result alerts carry. Every stage here is built inactive: an alert is a still
/// picture with nothing to watch, so the pose holds and no moment plays. The
/// look follows the app mode through `withAppMode()`, exactly as the checking
/// panel does.
enum UpdateCheckDuck: CaseIterable {
    /// Reading the feed: the duck listening with its radar out.
    case checking
    /// A newer release is published: the duck, crate in hand, on its way to it.
    case found
    /// Nothing newer is published: the duck stands at rest.
    case notFound
    /// The check failed: the duck folds, the brim down over the eye.
    case failed

    /// The pose drawn. `.working` reads as "on the job" for both the check and
    /// the found release — reading the feed, hauling the new crate in — and an
    /// inactive stage freezes it, so nothing loops inside an alert.
    var state: DuckState {
        switch self {
        case .checking, .found: return .working
        case .notFound: return .idle
        case .failed: return .fail
        }
    }

    /// The prop naming the beat: the radar ping while the feed is read, the
    /// crate of the release that is coming, nothing at rest, the warning badge
    /// on a failure.
    var prop: DuckProp {
        switch self {
        case .checking: return .radar
        case .found: return .crate
        case .notFound: return .none
        case .failed: return .badgeAlert
        }
    }

    /// The square the alert accessory takes. `NSAlert` places the accessory
    /// under the informative text and reads its frame, so it is a fixed square
    /// rather than a row that stretches with the copy.
    static let accessorySide: CGFloat = 44
    /// The duck inside it: the badge size the checking panel draws.
    static let duckSide: CGFloat = 36
}

extension UpdateCheckDuck {
    /// The still stage as an `NSAlert` accessory view, sized here rather than
    /// left to `fittingSize`: AppKit lays the alert out from this frame.
    @MainActor
    func accessory() -> NSView {
        let hosting = NSHostingView(rootView: UpdateCheckDuckView(duck: self).withAppMode())
        hosting.frame = NSRect(x: 0, y: 0, width: Self.accessorySide, height: Self.accessorySide)
        return hosting
    }
}

/// The alert accessory's content: the still stage on its fixed square.
private struct UpdateCheckDuckView: View {
    let duck: UpdateCheckDuck

    var body: some View {
        DuckStageView(state: duck.state,
                      look: .followMode,
                      size: UpdateCheckDuck.duckSide,
                      prop: duck.prop,
                      isActive: false)
            .frame(width: UpdateCheckDuck.accessorySide, height: UpdateCheckDuck.accessorySide)
    }
}
