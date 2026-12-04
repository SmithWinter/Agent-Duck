# F-04 executor report — Notification Center widget (2026-12-04)

```text
Status: DONE_WITH_CONCERNS
Summary: WidgetKit target ships (embedded .appex, green gate, 948 tests) but the plan's App Group handoff is unbuildable in this repo: app groups need a provisioning profile, and the project builds unsigned/ad-hoc. The snapshot now travels through the widget's own sandbox container instead.
Concerns/Blockers: app-group deviation needs PM/QC sign-off; runtime rendering is still a manual gate; adding the widget before the app writes again shows the empty state until the next conversion or launch.
```

## What shipped

- `Sources/Core/WidgetSnapshot.swift` — the Codable snapshot (last run name/status/
  time, total count) plus `WidgetSnapshotStore`: atomic write, `read()` returns nil
  for a missing or corrupt file, container folder injectable for tests, and
  `refreshed(previous:newestName:newestDate:totalCount:)` for the launch pass.
- App side: `noteFinishedRun(_:name:)` after a delivered run and on the post-run
  failure branch (pre-run gates such as a missing Xcode do not overwrite the last
  conversion), `refreshWidgetSnapshot()` once in `bootstrap`. Both call
  `WidgetCenter.shared.reloadAllTimelines()`. A `TestHost` guard keeps XCTest from
  writing into the machine's real container.
- `Widget/` — `@main WidgetBundle`, `TimelineProvider` (`.atEnd`), small + medium
  views with an empty state, its own `vi.lproj/Localizable.strings`.
- `project.yml` — `VibeduckWidget` target (`app-extension`, sandbox, hardened
  runtime, own Info.plist/entitlements, Dev bundle-id suffix) embedded from
  `Vibeduck`; `Vibeduck.xcodeproj` regenerated and committed.
- `scripts/release.sh` — `sign_app` now signs the widget appex before the app and
  reads its entitlement back.
- `Tests/WidgetSnapshotTests.swift` — 17 tests.
- `docs/features/widget.md`, linked from `docs/features/README.md`; F-04 marked
  done in `plans/261201-0000-post-waves-followups/plan.md`.

## FINDINGS

1. **The plan's App Group cannot be signed here.** Adding
   `com.apple.security.application-groups` makes `xcodebuild` stop before
   compiling: `"Vibeduck" has entitlements that require signing with a development
   certificate` (automatic signing, empty `DEVELOPMENT_TEAM`), and with
   `CODE_SIGN_STYLE: Manual` + `CODE_SIGN_IDENTITY: "-"` it becomes
   `"VibeduckWidget" requires a provisioning profile`. Both were reproduced on this
   machine. The project builds unsigned on purpose (`release.sh` passes
   `CODE_SIGNING_ALLOWED=NO`) and signs ad-hoc or with the local Apple Development
   identity afterwards; `scripts/test.sh` has to sign the test host to run, so an
   app-group build would break the gate on any machine without a profile.
2. **Fallback that needs no entitlement:** the snapshot lives in the widget's own
   container —
   `~/Library/Containers/<widget-id>/Data/Library/Application Support/widget-snapshot.json`,
   widget id = app id + `.widget` (`com.smithwinter.vibeduck.dev.widget` in Dev, so
   the two installs stay apart). The app is not sandboxed and writes there; the
   widget reads its own Application Support folder, which its sandbox always allows.
   `forWidget(...)` returns nil when the container does not exist yet, so the app
   never invents a container the system did not create.
3. **`release.sh` was mandatory, though the plan did not list it.** The release
   builds with signing disabled, so the new appex ships unsigned unless `sign_app`
   signs it; `codesign --verify --deep --strict` (and the check on the app inside
   the DMG) would fail on the nested bundle. Added the signing line plus a sandbox
   readback, mirroring the Safari extension's check.
4. **Shared Codable, one definition.** `Sources/Core/WidgetSnapshot.swift` is listed
   as its own source in both targets (`sources: - path: Sources/Core/WidgetSnapshot.swift`
   in the widget), so the app writes and the widget decodes the same type. No mirror
   type, no drift. The file uses Foundation only.
5. **One name rule.** `runDisplayName` was extracted from `recordFinishedRun` so the
   history record, the widget snapshot and the failure path cannot disagree on what
   an extension is called; the empty-input fallback needed one new localizable
   literal (`Unknown extension`) with its vi entry.
6. **Widget localization is really separate.** The built appex carries
   `Contents/Resources/vi.lproj/Localizable.strings` (verified in the build
   product), so the widget's table does not collide with the app's.

## TESTS

```bash
# gate (includes the xcodegen-stale check, the 948-test suite, appcast, dry run,
# re-sign sweep, copy tables, localization literals, batch picker)
bash scripts/test.sh
# => all green, exit 0
#    Executed 948 tests, with 0 failures
#    WidgetSnapshotTests: Executed 17 tests, with 0 failures
#    ok copy tables match the JSON (533 keys)
#    scanned 104 String(localized:) literals in 145 files; 371 vi keys  -> ok

xcodebuild build -project Vibeduck.xcodeproj -scheme Vibeduck \
  -destination 'platform=macOS' -derivedDataPath .build/test-dd
# => ** BUILD SUCCEEDED **

# appex embedded and sound
ls '.build/test-dd/Build/Products/Debug/Agent Duck.app/Contents/PlugIns/'
# => VibeduckExtension.appex  VibeduckTests.xctest  VibeduckWidget.appex
codesign -d --entitlements - \
  '.build/test-dd/Build/Products/Debug/Agent Duck.app/Contents/PlugIns/VibeduckWidget.appex'
# => com.apple.security.app-sandbox = true
/usr/libexec/PlistBuddy -c 'Print :NSExtension:NSExtensionPointIdentifier' \
  '.build/test-dd/Build/Products/Debug/Agent Duck.app/Contents/PlugIns/VibeduckWidget.appex/Contents/Info.plist'
# => com.apple.widgetkit-extension
codesign --verify --deep --strict '.build/test-dd/Build/Products/Debug/Agent Duck.app'
# => app verify ok

python3 -I scripts/gen-copy.py --check   # => ok (also run by the gate)
```

Not tested (cannot be, headless): adding the widget to Notification Center, a real
conversion updating it, and the same two on the Dev build.

## OBJECTIONS

1. **Deviation from the accepted plan — App Group → widget container.** Reason and
   evidence in FINDINGS 1-2. If the project ever moves to a provisioning profile,
   the app-group version is the better one (no container timing, no writing into
   another bundle's container) and this file is the only place that changes.
2. **Known limitation, documented:** the widget's container exists only after the
   widget has run once, so a user who adds the widget before the next conversion or
   app launch sees the empty state first. Fixing it would mean creating a container
   by hand, which risks the extension not loading at all — a worse failure than an
   empty card.
3. **Runtime behaviour is a manual gate** (the plan already said so): PM/user must
   add the widget, convert once, and confirm the card updates, on release and Dev.
4. **Writes into another bundle's container** are allowed by the file system for a
   non-sandboxed app, but they are not an Apple-blessed API. The read side is
   standard. Worth a QC opinion before publishing.
5. `scripts/release.sh` changed although the plan did not list it (FINDINGS 3); no
   other pipeline file was touched. No app group, no competitor names, no secrets,
   no new file at `Sources/` root.
6. Commits are local only: `feat(widget)` for the feature, plus a docs commit. Not
   pushed, no PR, as instructed.
