import SwiftUI

/// The steps of an update, named the way the gear-bay scene tells them: the duck
/// listens for a new release, a supply crate opens, gear flies out, the duck puts
/// it on, and the run settles into ready or waiting.
///
/// The enum carries the copy and the tint of each step, so the scene and the
/// sheet's phase pill cannot disagree about what a step is called or coloured.
/// The raw values are stable: the transitions are pinned by tests.
enum UpdateUpgradePhase: String, CaseIterable, Equatable {
    /// The feed is being read; only the checking panel shows this one.
    case checking
    case downloading
    case extracting
    case installing
    case retryingQuit
    case waitingForWork
    case installsOnQuit
    case done

    /// The short label inside the phase pill, or nil for a step the sheet never
    /// shows (the checking panel has its own copy).
    var badgeKey: String? {
        switch self {
        case .checking:            return nil
        case .downloading:         return "updates.phase.download.badge"
        case .extracting:          return "updates.phase.extract.badge"
        case .installing:          return "updates.phase.install.badge"
        case .retryingQuit:        return "updates.phase.quit_retry.badge"
        case .waitingForWork:      return "updates.phase.waiting.badge"
        case .installsOnQuit:      return "updates.phase.installs_on_quit.badge"
        case .done:                return "updates.phase.done.badge"
        }
    }

    /// The heading over the status block, and the line VoiceOver hears when the
    /// run moves to this step.
    var titleKey: String {
        switch self {
        case .checking:            return "updates.checking.title"
        case .downloading:         return "updates.phase.download.title"
        case .extracting:          return "updates.phase.extract.title"
        case .installing:          return "updates.phase.install.title"
        case .retryingQuit:        return "updates.phase.quit_retry.title"
        case .waitingForWork:      return "updates.phase.waiting.title"
        case .installsOnQuit:      return "updates.phase.installs_on_quit.title"
        case .done:                return "updates.phase.done.title"
        }
    }

    /// The sentence under the heading. The quiet steps have none: nothing new
    /// happens for the user to read, and a line of filler would push the panel's
    /// buttons down for no gain.
    var bodyKey: String? {
        switch self {
        case .checking:            return nil
        case .downloading:         return "updates.phase.download.body"
        case .extracting:          return "updates.phase.extract.body"
        case .installing:          return "updates.phase.install.body"
        case .retryingQuit:        return "updates.phase.quit_retry.body"
        case .waitingForWork:      return "updates.phase.waiting.body"
        case .installsOnQuit:      return "updates.phase.installs_on_quit.body"
        case .done:                return "updates.phase.done.body"
        }
    }

    /// The SF Symbol on the phase pill.
    var symbol: String {
        switch self {
        case .checking:            return "magnifyingglass"
        case .downloading:         return "arrow.down.circle.fill"
        case .extracting:          return "shippingbox.fill"
        case .installing:          return "sparkles"
        case .retryingQuit:        return "clock.fill"
        case .waitingForWork:      return "clock.fill"
        case .installsOnQuit:      return "checkmark.circle.fill"
        case .done:                return "checkmark.circle.fill"
        }
    }

    /// What the pill is tinted with: the work in teal, a wait in amber, a done
    /// state in green.
    var accent: UpdateUpgradeAccent {
        switch self {
        case .checking, .downloading, .extracting, .installing: return .primary
        case .retryingQuit, .waitingForWork:                    return .warning
        case .installsOnQuit, .done:                            return .success
        }
    }

    /// True once the run has settled: the gear is on, and nothing moves again.
    /// The sheet stops drawing a progress bar and the scene stops looping here.
    var isSettled: Bool {
        self == .installsOnQuit || self == .done
    }

    /// True from the moment the gear lands on the duck. `.extracting` still has
    /// the pieces floating, so the duck is bare there.
    var wearsGear: Bool {
        switch self {
        case .checking, .downloading, .extracting: return false
        case .installing, .retryingQuit, .waitingForWork, .installsOnQuit, .done: return true
        }
    }

    /// The stamp in the stage's bottom corner once the run settles: the version
    /// is in place for `.done`, and the update waits for a quit otherwise.
    var stampKey: String? {
        switch self {
        case .installsOnQuit: return "updates.upgrade.stamp.on_quit"
        case .done:           return "updates.upgrade.stamp.ready"
        default:              return nil
        }
    }
}

/// The three tints a phase pill can wear. Each pair is the fill and the text
/// colour that clears WCAG AA on that fill over `Theme.Colors.surface`.
enum UpdateUpgradeAccent: Equatable {
    case primary
    case warning
    case success

    /// The fill: the icon's colour, and the 15% tint over the pill's surface.
    var tint: Color {
        switch self {
        case .primary: return Theme.Colors.primary
        case .warning: return Theme.Colors.accentYellowText
        case .success: return Theme.Colors.accentGreen
        }
    }

    /// The label colour: the `...Text` variant wherever the fill alone drops the
    /// words under 4.5:1 on the pill's tint.
    var textTint: Color {
        switch self {
        case .primary: return Theme.Colors.primaryText
        case .warning: return Theme.Colors.accentYellowText
        case .success: return Theme.Colors.accentGreenText
        }
    }
}
