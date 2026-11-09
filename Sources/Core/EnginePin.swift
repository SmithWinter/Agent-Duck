/// The viaduct engine this build bundles and runs. This is the only place the
/// engine version is set. `scripts/pin-engine.sh` rewrites these two values
/// after checking the release asset, so bump the pin with that script.
enum EnginePin {
    /// Exact version of the engine. Its release tag is `v<version>`.
    static let version = "1.18.0"

    /// SRI integrity of that version's release asset (`sha512-<base64>`).
    static let integrity = "sha512-pEREzRQGzPKNj+sJc5bEX0hEEvg+GHgaM6pGmeFXGF+40zKRUOGQNMLnflnL2x+szY9ZaxGb6Ni2SdjbVTXvuA=="
}
