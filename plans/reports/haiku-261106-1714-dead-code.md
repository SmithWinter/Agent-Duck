# Dead code removal: Vibeduck (macOS SwiftUI app)

Date: 2026-11-06 (Asia/Saigon). Scope: `Sources/**` and `Extension/**` only. Not committed.

## Result

- Paywall, free-plan and Pro paths removed, plus the Sparkle bundle relocation.
- Further unreferenced members removed (Theme helpers and views, `CLIRunner.resolveNpm`, unused `SetupView` state).
- Stale comments about the paywall, license and free quota rewritten.
- `/private/tmp/claude-501/-Users-merlindumbledore-Projects-viaduct-opengui/3914e373-bc00-47b4-b181-b5a7e9a45430/scratchpad/verify-app.sh`: `** BUILD SUCCEEDED **`.
- A scratch copy of the same build, run after touching the 11 edited files so they recompile, produced zero `warning:` lines in its log.
- `grep -rn "Pro\b\|paywall\|Paywall\|freeRemovesAt\|needsPro" Sources`: only `SF Pro` in `Sources/Theme.swift` lines 7 and 77 (font name, unrelated).
- App not launched.

## 1. Paywall and free-plan removal (task list)

| File | Removed | Evidence |
|---|---|---|
| `Sources/Features/Shared/ConversionQueue.swift` | `StopReason.needsPro`; both `if vm.showPaywall` branches (in `convert` and `watchSigningAnswer`); the `.needsPro` leftover string "Needs Vibeduck Pro"; "free quota" in the type doc comment | grep `showPaywall\|needsPro` now returns nothing in `Sources` |
| `Sources/Features/Shared/ConversionQueueView.swift` | `.needsPro` title ("Free conversions used up") and subtitle ("the rest need Vibeduck Pro"); the "Unlock Pro" button and its `asyncAfter` that set `showPaywall` | footer now `if queue.doneCount > 0 { ... }` |
| `Sources/ConverterViewModel.swift` | `@Published var showPaywall`; `freeRemovesAt: nil` argument to `history.add`; stray `// Unlimited conversions in Vibeduck` marker; comments "Pro-only", "a valid license", "license check", "free-plan removal", "freemium gate", "free conversion" | No paywall sheet or view existed: `showPaywall` had no readers besides the queue code above |
| `Sources/ConversionHistory.swift` | `ConversionRecord.freeRemovesAt` field and doc; `add(...)` parameter `freeRemovesAt` and its assignment; `pendingFreeRemovals`; `keepAllFreeExtensions()`; `removeExpiredFreeExtensions(now:)` | grep: no callers of the three members outside this file; `freeRemovesAt` only in this file and the view model call above. Old saved JSON that still carries the key decodes fine (unknown keys ignored). |
| `Sources/Features/Migration/LegacyMigration.swift` | `relocateBundle()` and its call in `run()`; `import AppKit` (no AppKit symbols remain); section markers renumbered 1-3 | Only remaining `allowRealQuit` writer is `Sources/Updater.swift:57` and `:60`, so `AppDelegate.allowRealQuit` stays |
| `Sources/Features/Setup/SetupView.swift` | `@State triedKey` and `@FocusState keyFocused` with their comment; doc "like Activate Pro over its key field" | Symbol scan: each name had 1 occurrence (its declaration) |
| `Sources/Features/Setup/SetupFlow.swift` | comment "no free conversion spent" | comment only |
| `Sources/Features/CompatibilityCheck/CompatibilityCheck.swift` | comment wording "spend a free conversion" | comment only |
| `Sources/InstallProgressBridge.swift` | comment wording "no license/trial specifics" | comment only (same privacy rule, reworded) |

## 2. Other dead code removed

| File | Removed | Evidence |
|---|---|---|
| `Sources/CLIRunner.swift` | `static func resolveNpm()` | grep for `resolveNpm` returns only its own declaration. `whichViaShell` still used by `resolveNode`. |
| `Sources/Theme.swift` | `Theme.Font.displayXL()`, `headingXL()`, `bodyLG()` | grep: no references |
| `Sources/Theme.swift` | `Theme.Colors.heroStripeStart`, `heroStripeEnd` | referenced only by `HeroStripe` (removed below) |
| `Sources/Theme.swift` | `struct LiquidGlassGroup`, `struct HeroStripe`, `struct Keycap` | grep: declarations only |
| `Sources/Theme.swift` | "(removed by request)" wording in the `BrandLockup` comment | comment only |

Commented-out code: a scan of `Sources` and `Extension` for commented-out statements found none. The hits were prose comments, which were left as they are.

Unused JS: a scan of `Extension/Resources/*.js` found no function or `const`/`let`/`var` binding with a single occurrence.

## 3. Checked and kept (not dead)

The symbol scan flagged these; each is reached by a framework or system path, or is used inside an interpolated string:

- `App.swift`: `applicationWillFinishLaunching`, `applicationDidFinishLaunching`, `applicationShouldTerminate`, `applicationShouldHandleReopen` (NSApplicationDelegate); `appDelegate` (`@NSApplicationDelegateAdaptor` property wrapper, required).
- `App.swift:426,432` `userNotificationCenter(...)` and `IntroView.swift:195`, `SettingsWindowController.swift:45` `windowWillClose` (delegate callbacks).
- `Updater.swift:27` `feedURLString(for:)` (SPUUpdaterDelegate callback Sparkle calls).
- `CLIUpdater.swift` `enum CodingKeys` (used by `Decodable` synthesis).
- `Theme.swift` `GlassTextFieldStyle._body` (TextFieldStyle requirement), `makeBody` (ButtonStyle/ToggleStyle requirement).
- `VibeduckIntents.swift`: `ConvertExtensionIntent`, `openAppWhenRun`, `localizedStringResource`, `VibeduckShortcuts`, `appShortcuts` (AppIntents discovery; the first is a Shortcuts action with no Swift call site).
- `Extension/SafariWebExtensionHandler.swift` `beginRequest` (NSExtensionRequestHandling).
- `CLIRunner.shellQuote` (used at line 277), `SettingsView.appVersion` (used at line 248), `HealthBanner.dateText` (used in interpolated strings), `AdvancedConversionSettings` local `safe`, `CLIRunner` local `escaped`, `CLIUpdater` local `encoded`: all used in code or inside `\( )` interpolation.

## 4. Suspected (not removed, need a decision)

- `ConvertExtensionIntent` (Shortcuts action): no Swift call site, but it is a user-visible Shortcuts action. Remove only if you want that action gone.
- Enum cases and properties that share names with other types (for example `isFinished`, `description`) could hide unused members, because the scan is name-based. A full check needs the compiler or a periodic review.
- Properties that are written but never read were not checked exhaustively.

## 5. Concerns outside my ownership

- `Resources/Localization/vi.lproj/Localizable.strings` still has entries for the removed strings ("Needs Vibeduck Pro", "Free conversions used up", "the rest need Vibeduck Pro", "Unlock Pro"). Its owner should delete them. I did not touch `Resources/**`.
- `README.md` and `CHANGELOG*.md` may still mention Pro or the free plan. Not touched.
- Git: many of the edited files already had uncommitted changes from other work, so `git diff` mixes their changes with mine. Nothing was committed.
- `verify-app.sh` runs `xcodegen generate`, which rewrites `Vibeduck.xcodeproj/project.pbxproj`. That file was already modified before this task.
- Behaviour change, as requested: the app no longer moves `Viaduct.app` to `Vibeduck.app` at launch. Updates arrive through the installer package, which removes the old app.

Status: DONE_WITH_CONCERNS
Summary: Removed the paywall, free-plan and Pro paths and the Sparkle bundle relocation, plus eight unreferenced members and the stale comments around them; the build succeeds with no warnings. The Vietnamese `Localizable.strings` still has the removed strings and needs its owner to delete them.
Concerns/Blockers: `Resources/Localization/vi.lproj/Localizable.strings` is outside my scope and still contains the removed Pro strings.
