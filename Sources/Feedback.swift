import AppKit

/// Haptic feedback for the conversion flow, through the trackpad's
/// `NSHapticFeedbackManager`. Sounds are not played here: the bundled
/// `SoundPlayer` cues carry them, and they honor the macOS UI-sound setting.
/// Silently no-ops on hardware without haptics.
enum Feedback {

    /// A trackpad haptic tap. `.levelChange` is the soft "alignment" tick;
    /// `.generic` is a single bump.
    static func haptic(_ pattern: NSHapticFeedbackManager.FeedbackPattern = .levelChange) {
        NSHapticFeedbackManager.defaultPerformer
            .perform(pattern, performanceTime: .now)
    }

    /// One conversion step advanced.
    static func step() {
        haptic(.levelChange)
    }

    /// Conversion finished successfully.
    static func success() {
        haptic(.generic)
    }

    /// Conversion failed.
    static func failure() {
        haptic(.generic)
    }
}
