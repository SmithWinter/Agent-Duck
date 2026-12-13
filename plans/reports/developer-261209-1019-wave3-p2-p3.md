# Wave 3 — P2/P3 backlog cleared (Developer)

**Outcome:** all sixteen backlog items are implemented and committed on `main` as fifteen local commits, none pushed: the eight P2 findings (#8–#15) from the original audit, the four P3 findings (#16–#19), the three new P3s from the 2026-12-09 re-audit, and QC's nested-scroll risk. Every touched behaviour builds clean and the narrow suites that cover it pass (41 tests, 0 failures). One real accessibility gap turned up while widening the contrast test and is recorded in the suite as a strict expected failure plus an objection below, because closing it needs a design decision rather than a code fix.

The one item that needs a human eye is the running app: I verified compilation, the pure reveal/menu/contrast logic, and the layout arithmetic by reading it, but I did not drive a conversion through the UI in this session.

## Commits

| Commit | Finding |
|---|---|
| `0eb1988` | P2-8 update rows |
| `aa811d4` | P2-9 search rows |
| `1636aae` | P2-10 menu-bar menu |
| `381c016` | P2-11 sheet bodies |
| `04f7a25` | P2-12 panel-query row |
| `8703c4c` | P2-13 token sweep |
| `7efd33c` | P2-14 dedupe |
| `a16afd7` | P2-15 motion |
| `6ea0ff5` | P3-16 sheet ground |
| `7aadcb3` | P3-18 log hairline |
| `bcd1b28` | P3-19 cross-fade |
| `8fc0c55` | P3-17 agent stamp |
| `bd985ad` | P3-a contrast scope |
| `80c90b9` | P3-b destructive width |
| `9562eb7` | P3-c + nested scroll |

## Findings

### P2-8 — update rows have dividers and a version row of their own
Dividers now separate the three rows, and the version is a `SettingsRow` like its neighbours: bold title, mono `appVersion` in the trailing slot, check button beside it. New copy key `settings.general.updates.version_label` in both variants ("Version" / "Phiên bản"; agent mode "Version on duty" / "Phiên bản đang trực"), regenerated through `scripts/gen-copy.py`.
`Sources/SettingsView.swift:287`, `:289`, `:425`. Copy: `Resources/Localization/copy/*.json`. Test: `LocalizationParityTests`.

### P2-9 — both search fields are glass boxes with their own row
`GlassTextFieldStyle` gained a `leadingSymbol` and a `.glassSearch` preset, so the magnifier is part of the field rather than a sibling. The extensions search in Settings and the recent-conversions search both wear it. In the 360 pt column the origin filter bar and the problems toggle moved under the field instead of sharing its line. `SettingsRow.textMinWidth` 280 → 220 and `storeControlsWidth` 232 → 216 so a Settings card folds all its rows together at 720 pt instead of collapsing one row's buttons early.
`Sources/Theme.swift:477`, `Sources/SettingsView.swift:617`, `:91`, `:1217`, `Sources/UserModeView.swift:1109`, `:1112`. Test: `ListRowLayoutTests`.

### P2-10 — one conversions list in the status menu, and a marked update entry
`deliveriesItem` is gone: it duplicated the recent-conversions submenu as eight disabled rows. The submenu keeps its old behaviour — a click opens the dossier, and a record whose source still exists offers Convert Again. The "Check for Updates" entry now reads a pure `StatusItemController.updateEntry(baseTitle:readyTitle:updateAvailable:)` and shows `arrow.down.circle.fill` with the waiting-release title when an update is pending, in both menus (status item and the application menu). Neither path raises the main window any more: `UpdaterUserDriver` presents the sheet windowless, so the disable-gating stays as it was.
`Sources/Features/Shared/StatusItemController.swift:222`, `:242`, `:247`, `Sources/App.swift:552`. Tests: `StatusItemMenuTests` (`testTheUpdateEntryNamesAWaitingRelease`, and the recent-submenu assertions that replaced the deliveries ones).

### P2-11 — the middle of both sheets scrolls, the footer does not
`FeedbackSheet` keeps title and footer fixed and scrolls the form; `ExtensionDetailSheet` keeps the title and the action row fixed and scrolls the header, cards, loader and note. The buttons are always reachable, whatever the window height.
`Sources/Features/Health/FeedbackSheet.swift:54`, `Sources/Features/ExtensionDetail/ExtensionDetailSheet.swift:57`.

### P2-12 — the panel query has a labelled row
The bare field pushed to the right edge became a `SettingsRow` with a title and a caption, shown only while the override toggle is on, with its own fade. New copy keys `settings.advanced.panel_query.field` and `.example`.
`Sources/Features/Advanced/AdvancedSettingsPage.swift:90`, `:106`.

### P2-13 — the audit's bare values read from tokens
Added `Theme.Font.headingLG()` (20 semibold) and `captionStrong()` (12 semibold), then converted the nine listed `.font(.system(...))` sites, the two `.roundedBorder` fields to `.glass`, the two hand-written ghost buttons to `.raycastGhost`, three `28` paddings to `Theme.Space.xl`, the `16` radii to `Theme.Radius.xl`, and the `2`/`6` gaps in the log and the rows to `Space.xxs`/`Space.xs`/`Space.sm`. No site outside the audit's list was touched.
`Sources/Theme.swift:163`, `:170`, plus the listed call sites in `SettingsView`, `UserModeView`, `IntroView`, `StoreButtonPromptSheet`, `CertificateExpiryDialog`, `UninstallConfirmSheet`, `WebStoreLinkSheet`, `ChromeImportView`, `AgentChrome`.

### P2-14 — one confetti palette, one extension tile, a dark knob shadow
`Theme.Colors.confetti` is the single palette both bursts read (built from the app's own accents, not three system primaries). `ExtensionGlyph` and the old inline tiles are one `HistoryIcon` in `Sources/Design/Components.swift` — one radius, one glass background, one `captionStrong` monogram — used by the import sheet, the list rows, the queue and the workspace grid. The log's traffic lights are `accentRed`/`accentYellow`/`accentGreen`. The switch knob's shadow is `Theme.Colors.knobShadow` (fixed black 22%), not `ink`, which turned into a white glow in dark mode.
`Sources/Theme.swift:70`, `:76`, `:546`, `Sources/Design/Components.swift:112`, `Sources/Features/Shared/TerminalLogView.swift:109`. Tests: `ContrastTests.testShadowsAreNotPaintedWithTheInkToken`, `testSwitchKnobShadowIsAFixedDarkValue`.

### P2-15 — one owner per animation
Every animation the audit listed now comes from `Theme.Motion` through `pick`: the window's phase swap and input path, the settings page and health pill, the row switch, the drop target, the setup settle, the route crate, the duck's rest and the intro/workspace stagger (both on `Theme.Motion.entranceDelay` with its cap). The group fold lost its second driver — the header button animates, the `Group` only renders. `ReadyCard` gained a transition and an animation for `vm.inspecting`, so the spinner gives way instead of being cut off. `runningGear` became a modifier that reads Reduce Motion itself, and the duplicate `symbolBounce`/`symbolWorking` pair in `SettingsView` is deleted in favour of `MainMotion`. `TerminalLogView` follows the end only while the reader is near it (`onScrollGeometryChange` + `Theme.Motion.fade`), and the cancel button fades in and out with the run.
`Sources/Features/Main/MainMotion.swift:25`, `:44`, `Sources/Features/Shared/TerminalLogView.swift:15`, `:56`, `:77`, `:84`, `Sources/Features/Main/MainCards.swift:70`, `Sources/SettingsView.swift:751`, `Sources/UserModeView.swift:1016`.

### P3-16 — one ground for sheets
`AdHocGuideSheet`, `StoreButtonPromptSheet`, `OfficialVersionNotice` and `ChromeImportView` were drawing `AmbientBackground()`; they now sit on the flat `Theme.Colors.canvas` like the other sheets, and `CertificateExpiryDialog`, which declared no ground at all, got the same one. The main window and setup keep the aurora, which is now the documented rule rather than a pattern to infer.
`Sources/Features/Main/AdHocGuideSheet.swift:63`, `Sources/Features/StoreButton/StoreButtonPromptSheet.swift:68`, `Sources/Features/SafariAlternatives/OfficialVersionNotice.swift:251`, `Sources/Features/ChromeImport/ChromeImportView.swift:96`, `Sources/Features/Health/CertificateExpiryDialog.swift:96`.

### P3-17 — one agent stamp in three presets
`AgentStamp` lives in `Sources/Design/Components.swift:150` with `compact`, `regular` and `hero` presets that carry scale, tilt, tint, radius and border weight; the copy, radius family and padding tokens are shared. Callers keep only their entrance: the delivered card slams it (`StampIn`, and it now plays the stamp sound itself, since the mark no longer owns an `onAppear`), the overlay fades it on the scene schedule, the intro shows it still.
`Sources/Design/Components.swift:150`, `Sources/Features/Main/MainCards.swift:162`, `Sources/Features/Intro/IntroView.swift:91`, `Sources/Features/AgentMode/TransformationOverlay.swift:79`.

### P3-18 — the terminal panel has an edge in Light mode
The elevated fill sat almost on the sheet behind it, so the panel drew a hairline like the other log and card boxes.
`Sources/Features/Shared/TerminalLogView.swift:94`.

### P3-19 — the cross-fade stays under Reduce Motion
The state-change guard also tested the Reduce Motion setting, so the comment promising an opacity-only fade described a branch that setting never reached. The fade stays — opacity, no travel — only the bounce stands down. Both comments now describe what runs.
`Sources/Features/Shared/StatusItemController.swift:86`.

### P3-a — the contrast test now checks the pills the app really paints
`testStatusTextMeetsAAOnItsPillTint` covers the real 15% capsules — red, green, yellow, plus the `mute` pair the ad-hoc and native pills use — and a new `testOriginChipTextMeetsAAOnEveryGroundItSits` walks the 12% `OriginLabel` chips over `surface`, `surfaceElevated` and `canvas`. Widening the scope found a real gap, recorded in `testStatusTextOnTheCanvasGroundIsTheKnownGap` as a strict expected failure: on the sheet canvas the light red pill is 4.18:1 and the yellow one 4.31:1, while both clear AA on a card. `surfaceCard` was left out of the ladder and `LightHex.accentRedText` was not touched, both as agreed in wave 2.
`Tests/ContrastTests.swift:127`, `:158`, `:184`.

### P3-b — the destructive style no longer forces its own width
`RaycastDestructiveButtonStyle` dropped `.frame(maxWidth: .infinity)`; `UninstallConfirmSheet` stretches its own label instead, since the fill wraps the label and not the button's outer frame.
`Sources/Theme.swift:398`, `Sources/Features/ExtensionDetail/UninstallConfirmSheet.swift:50`.

### P3-c and the nested-scroll risk — the delivered card pins its head
`cardBodyScrolls` is now `.failed` only. `DeliveredCard` splits into a fixed `head` (seal and titles) and a `tail` (signing pill, the two notes, carry detail) that sits in a `ViewThatFits`: while the tail fits, nothing scrolls it; when it does not, the tail gets the card's one scroll region. `SettingsCarryDetail` takes `scrolls:`, so it keeps its 96 pt capped scroll view only in the fitting case and expands inside the tail's scroll view otherwise — the card never nests two scrollers. At 600 pt in agent mode with the carry list open, the seal and titles stay put and only the tail moves, which is the described fix for the risk.
`Sources/UserModeView.swift:326`, `Sources/Features/Main/MainCards.swift:126`, `:135`, `:195`, `:238`, `:295`, `:306`.

## Tests

Run with the testhost argument, as required:

```
xcodebuild test -project Vibeduck.xcodeproj -scheme Vibeduck -destination 'platform=macOS' \
  -derivedDataPath .build/test-dd \
  PRODUCT_BUNDLE_IDENTIFIER=com.smithwinter.vibeduck.testhost \
  -only-testing:VibeduckTests/ContrastTests -only-testing:VibeduckTests/StatusItemMenuTests \
  -only-testing:VibeduckTests/LocalizationParityTests -only-testing:VibeduckTests/ListRowLayoutTests \
  -only-testing:VibeduckTests/RevealMotionTests -only-testing:VibeduckTests/TerminalRevealTests \
  -only-testing:VibeduckTests/ConfettiBurstTests
```

41 tests, 0 failures. `ContrastTests` 14/14 — including the known-gap test, which logs its expected failure at 4.18:1 the way it should.

A second batch covered the suites nearest the remaining changes:

```
  -only-testing:VibeduckTests/BulkActionsTests -only-testing:VibeduckTests/UpdateTerminalLogTests \
  -only-testing:VibeduckTests/ConversionQueuePanelTests -only-testing:VibeduckTests/DetailSheetRequestTests \
  -only-testing:VibeduckTests/ChangelogBundleTests
```

41 more tests, 0 failures. `python3 -I scripts/gen-copy.py --check` reports the tables match the JSON (562 keys). Every commit was built with the same scheme and derived data; the tree is clean and nothing is pushed.

Not verified by execution: the running UI. The delivered card's pinned head, the terminal log's follow-the-end behaviour and the sheet grounds are layout and interaction changes that only app runs confirm — worth a look before the wave closes.

## Objections

1. **The light red and yellow pills miss AA where they sit on the sheet canvas.** `ExtensionDetailSheet`'s header and the health banner paint their pills straight on `canvas`; at 15% that puts the red label at 4.18:1 and the yellow at 4.31:1, both below the 4.5:1 bar, while the same pills clear it on a card (4.53 and 4.64). This is a design decision, not a token slip: either those headers get a card ground, or the light red and yellow text tokens darken a step. I did not change either — `accentRedText` was approved at `0xCE1D23` in wave 2, and the ground is layout. The new test pins the gap as a strict expected failure, so it will fail loudly the moment someone closes it.

2. **The hero stamp lost one point and one weight step.** The overlay's mark was 15 pt bold; the nearest type token is `headingSM()` (16 pt medium). Everything else about the hero preset is unchanged (teal, `sm` radius, 2.5 border, −12°). If the seal must read heavier at that size, it needs a 16 pt semibold token rather than a private `.system` call.

3. **Two motion constants outside the audit's list were left alone.** The drop-hover pulse driver (`easeInOut(0.55)`) and the empty-state drift driver (`easeInOut(4.8)`) are phase counters guarded by `!reduceMotion`, not view animations; the audit did not name them and converting them to a token would change feel rather than consistency. `Theme.Colors.confetti` and the drift blobs likewise keep their loops, both already behind Reduce Motion.

## Unresolved questions

- Who owns objection 1: does Designer want a card ground under the detail-sheet header and the health banner, or a darker light red/yellow text token? The other path is cheaper and touches no layout, but it moves two tokens the Designer signed off in wave 2.
- Should the hero stamp get a 16 pt semibold type token (objection 2), or is the lighter hero acceptable at the overlay's scale?
- The delivered card's tail scroll region only appears when the card runs out of room; with the carry list open at 600 pt it will. Do we want the seal's halo and confetti to stay inside the pinned head as they do now, or should the burst ignore the head's clip? I kept the current behaviour: the burst is an overlay on the whole card and is not clipped.
