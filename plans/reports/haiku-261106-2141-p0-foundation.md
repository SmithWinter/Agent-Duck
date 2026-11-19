# P0 foundation report (Vibeduck 2.0.0)

## Done
- **Mode**: `Sources/Design/AppMode.swift` adds `AppMode`, `ModeStore` (persisted under `appMode`, live publish), the `\.appMode` environment key, and `.withAppMode()`. It is applied at the main window, the Settings window, the Mission Briefing window and the menu-bar dropdown.
- **Copy pipeline**: `scripts/gen-copy.py` (run with `python3 -I`) reads `design/copy.json` and writes `Copy.strings` and `CopyAgent.strings` for en and vi. It validates every entry, checks that format placeholders match across languages and modes, writes sorted keys, and runs `plutil -lint`. 159 keys per table. Legacy `Localizable.strings` is untouched.
- **Lookup**: `Sources/Design/Copy.swift` adds `T(_:_:)` (agent table with standard fallback, then the key itself) and `CopyText`, a view that reads `\.appMode`.
- **Languages**: `AppLanguage` is English or Tiếng Việt only. On first launch, or when no AppleLanguages is saved (the old System users), it picks vi if the first macOS preferred language starts with "vi", otherwise en, and saves it once. The Settings → General language row is now a segmented control. The relaunch prompt is unchanged.
- **Tokens and components**: `Tokens.swift` adds the motion tokens (springs, durations, Reduce Motion `pick`), `Theme.Space.block` (48) and the grid and bright-teal colors. Theme's existing colors, type, radii and `liquidGlass` (macOS 26 `glassEffect`, else `ultraThinMaterial`) already matched the spec. `Components.swift` adds `CardSection`, `CardRow`, `StatusPill`, `PrimaryButtonStyle`, `SecondaryButtonStyle`, `InlineBanner` and the `.agentDecoration(...)` modifier, which is gated on mode and never takes hits.
- **Dev configuration**: `project.yml` adds `configs:` with `Dev: debug`. Dev sets the bundle id `com.smithwinter.vibeduck.dev`, the extension id `com.smithwinter.vibeduck.dev.Extension`, and `APP_DISPLAY_NAME` "Vibeduck Dev". Release is unchanged apart from `APP_DISPLAY_NAME` "Vibeduck". `StoreButton.identifier` is now derived from `Bundle.main.bundleIdentifier`. `LegacyMigration.run()` removes the old app copies only when the bundle id is `com.smithwinter.vibeduck`.
- **Sounds** (coordinator request): `project.yml` has a `Resources/Sounds` folder reference with `buildPhase: resources`. `Sounds/reveal.caf` is in both built apps.

## Verification
- `verify-app.sh` (Debug): `** BUILD SUCCEEDED **`, id `com.smithwinter.vibeduck`. The build log has zero compiler warnings.
- Dev build (`verify-dev-config.sh`, `-configuration Dev`, separate derived data `ddev`): `** BUILD SUCCEEDED **`, id `com.smithwinter.vibeduck.dev`, name "Vibeduck Dev", extension `com.smithwinter.vibeduck.dev.Extension`. Dev compiles with the DEBUG flag and -Onone.
- `python3 -I scripts/gen-copy.py`: four tables OK under `plutil -lint`.
- Both apps bundle `Resources/Sounds/reveal.caf`, and `en.lproj` and `vi.lproj` each contain `Copy.strings` and `CopyAgent.strings`.
- The app was not launched.

## Concerns
- **Name clash avoided**: `NoticeBanner` already exists in `Features/Health/HealthBanner.swift`, so the new banner is `InlineBanner`.
- **`Text(copy:)` not built as asked**: a `Text` initializer cannot read the environment. `CopyText(key)` is the environment-aware view, and `T(key)` covers plain strings.
- **Dev build and the Safari extension's JS**: `Extension/Resources/background.js` still sends native messages to `com.smithwinter.vibeduck.Extension`, and the appex notification names are hardcoded. Both are outside P0's ownership. A Dev build therefore cannot reach its own appex from the page's JavaScript until those are updated.
- **Dev and the update feed**: the Dev build still has the release `SUFeedURL` and `SUEnableAutomaticChecks: true`. Sparkle should refuse an update whose bundle id differs, but this is unverified. Consider disabling update checks for Dev.
- **Dev URL scheme**: both apps register the `vibeduck://` scheme, so store-page install links may open either one.
- **Dev and the menu-bar label**: `MenuBarLabel` does not get `.withAppMode()`. Nothing there reads the mode yet, so this is deliberate for P0.
- **Makefile**: the repo has no Makefile, so `make copy` is not wired up. The script header gives the direct command.
- **Shell flakiness**: the shell tool failed repeatedly during this session and recovered later. Nothing was committed.

Status: DONE_WITH_CONCERNS
Summary: P0 foundation builds in Debug and Dev with zero warnings, the copy tables are generated and lint clean, and the Sounds folder is bundled, with the Dev-side concerns listed above.
Concerns/Blockers: Dev-side JS and notification names still point at the release extension id, and the Dev build inherits the release update feed. Neither is fixed here because both are outside P0's files.
