import AppKit

/// Bundled UI sound cues. Raw values match the file names in Resources/Sounds.
enum SoundCue: String {
    case reveal
    case suitDown = "suit-down"
    case stamp
    case chime
    case error
}

/// Plays bundled UI cues through NSSound.
///
/// Playback is skipped when the macOS "Play user interface sound effects"
/// setting is off. That setting lives in the `com.apple.systemsound` domain under
/// `com.apple.sound.uiaudio.enabled`. When the key is missing, the macOS default
/// (enabled) applies. Sounds load off the main thread on first use and are cached.
@MainActor
enum SoundPlayer {
    private static let volume: Float = 0.6
    private static var cache: [SoundCue: NSSound] = [:]
    /// Cues with a load in flight. A second play of the same uncached cue would
    /// otherwise start a second load and play a second copy over the first.
    private static var loading: Set<SoundCue> = []

    static func play(_ cue: SoundCue) {
        guard isUIAudioEnabled else { return }

        if let sound = cache[cue] {
            restart(sound)
            return
        }

        guard !loading.contains(cue), let url = url(for: cue) else { return }
        loading.insert(cue)
        Task.detached(priority: .userInitiated) {
            let loaded = NSSound(contentsOf: url, byReference: false)
            await MainActor.run {
                loading.remove(cue)
                guard let loaded else { return }
                loaded.volume = volume
                cache[cue] = loaded
                restart(loaded)
            }
        }
    }

    /// True unless the user has turned off UI sound effects in System Settings.
    private static var isUIAudioEnabled: Bool {
        let value = UserDefaults(suiteName: "com.apple.systemsound")?
            .object(forKey: "com.apple.sound.uiaudio.enabled")
        guard let number = value as? NSNumber else { return true }
        return number.boolValue
    }

    private static func url(for cue: SoundCue) -> URL? {
        for ext in ["caf", "wav"] {
            if let url = Bundle.main.url(forResource: cue.rawValue, withExtension: ext, subdirectory: "Sounds")
                ?? Bundle.main.url(forResource: cue.rawValue, withExtension: ext) {
                return url
            }
        }
        return nil
    }

    private static func restart(_ sound: NSSound) {
        if sound.isPlaying { sound.stop() }
        sound.play()
    }
}
