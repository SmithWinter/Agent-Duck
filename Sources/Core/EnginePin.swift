/// The viaduct engine this build installs and runs. This is the only place the
/// engine version is set. `scripts/pin-engine.sh` rewrites these two values
/// after checking the tarball against npm, so bump the pin with that script.
enum EnginePin {
    /// Exact npm version of `@magicelk235/viaduct`.
    static let version = "1.18.0"

    /// npm SRI integrity of that version's tarball (`sha512-<base64>`).
    static let integrity = "sha512-pEREzRQGzPKNj+sJc5bEX0hEEvg+GHgaM6pGmeFXGF+40zKRUOGQNMLnflnL2x+szY9ZaxGb6Ni2SdjbVTXvuA=="
}
