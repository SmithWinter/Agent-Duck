# UI Sounds and Sound Player Report

## Files

- `scripts/gen-sounds.py`: stdlib-only generator (`wave`, `struct`, `math`, `random` seeded at 261106). Renders 44.1 kHz 16-bit mono WAV, then converts each to AAC in CAF with `afconvert`.
- `Resources/Sounds/{reveal,suit-down,stamp,chime,error}.caf`
- `Sources/Features/Sound/SoundCue.swift`: `SoundCue` enum and `@MainActor enum SoundPlayer`.

## Results

| Cue | Duration | Size | Peak (decoded CAF) |
|-----|----------|------|--------------------|
| reveal | 1.200 s | 10,300 B | -4.50 dBFS |
| suit-down | 0.600 s | 8,021 B | -3.68 dBFS |
| stamp | 0.250 s | 5,471 B | -4.49 dBFS |
| chime | 0.380 s | 5,608 B | -4.48 dBFS |
| error | 0.300 s | 5,335 B | -4.45 dBFS |

Durations and formats come from `afinfo` (1 ch, 44.1 kHz, AAC). Peaks are the generator's rendered 16-bit PCM (-4.44 dBFS for all cues), and then decoded CAF peaks measured with `afconvert` to WAV. The suit-down overshoot comes from AAC encoding and stays under the -3 dBFS ceiling.

## Player behavior

- Plays only when `com.apple.systemsound` / `com.apple.sound.uiaudio.enabled` is not `false`. A missing key counts as enabled.
- Volume 0.6. Files load off the main thread on first use and are cached. The first play of each cue starts after its load finishes.
- No-op when the resource is missing. Looks up `Sounds/` first, then the bundle root, and tries `.caf` then `.wav`.

## project.yml snippet (for the controller)

Add under `targets` → Vibeduck `sources`, next to the `Resources/bin` entry:

```yaml
      - path: Resources/Sounds
        type: folder
        buildPhase: resources
```

A folder reference keeps the `Sounds/` subdirectory, which the lookup in `SoundPlayer` relies on.

## Verification

- `python3 -I scripts/gen-sounds.py` ran cleanly.
- `swiftc -typecheck Sources/Features/Sound/SoundCue.swift` passed, and also passed with `-swift-version 5 -strict-concurrency=complete` with no warnings.
- The app was not launched. Nothing was committed.

Status: DONE
Summary: Generated five original sound cues (CAF/AAC, all under -3 dBFS, 0.25 to 1.2 s, 5 to 10 KB each) with a stdlib-only script, and added a `SoundPlayer` that respects the macOS UI sound setting. Typecheck passes.
Concerns/Blockers: The app's entitlements are not sandboxed, so reading the `com.apple.systemsound` domain works. If the app is sandboxed later, the setting read may return nil and fall back to enabled. The first play of each cue waits on a background load, a few milliseconds of latency that has not been measured on device.
