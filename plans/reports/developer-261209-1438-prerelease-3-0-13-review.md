# Developer deep-review - pre-publish 3.0.13-beta (261209-1438)

Vai tro: Developer (deepseek-v4-1-flash-1017, thinking high), delegate read-only - Smart approve chan ban ghi-code cua Developer nen PM ap dung fix; ban report nay la nguyen van phan hoi cua Developer.
Pham vi: v3.0.12-beta..HEAD (44 commit, 74 file). Cong cu: doc file + gen-copy --check (ok, 562 keys) + 4 lop test hẹp (Contrast/UpdaterTerminationRetry/UpdateChannel/StatusItemMenu: 41 tests, 0 fail).

---

Review complete. One ship-blocker in the updater's no-window path, one contrast test that measures a ground the app does not paint, plus docs and test-quality findings.

---

# Developer deep-review — `v3.0.12-beta..HEAD` (pre-publish, 3.0.13-beta)

Role: Developer. Read-only review; no files created or modified, nothing committed or pushed.

## What I ran

- `git log/diff --stat` over the range (44 commits, 74 files).
- Full-file reads of every priority hotspot plus the token/motion files.
- `python3 -I scripts/gen-copy.py --check` → `ok copy tables match the JSON (562 keys)`.
- An independent key cross-check: 562 keys in `copy/*.json` == 562 in each of the four `.strings` tables; en/vi and Copy/CopyAgent all at parity; every `T(`/`copy(` literal in `Sources/` resolves to a defined key; `menubar.menu.deliveries` has **zero** references left anywhere (code, tests, or resources).
- Narrow test pass: `ContrastTests + UpdaterTerminationRetryTests + UpdateChannelTests + StatusItemMenuTests` → **41 tests, 0 failures**, so everything below is a coverage gap or a correctness defect that no test currently fails on.

---

## Finding 1 — SHIP-BLOCKER: the "Checking for Updates…" alert is never dismissed when there is no key window

Evidence:
- [UpdaterUserDriver.swift:68](/Users/merlindumbledore/Projects/Vibeduck/Sources/UpdaterUserDriver.swift:68) `showUserInitiatedUpdateCheck`
- [UpdaterUserDriver.swift:376](/Users/merlindumbledore/Projects/Vibeduck/Sources/UpdaterUserDriver.swift:376) `presentSheet`
- [UpdaterUserDriver.swift:389](/Users/merlindumbledore/Projects/Vibeduck/Sources/UpdaterUserDriver.swift:389) `dismissCheckAlert`

```swift
func showUserInitiatedUpdateCheck(cancellation: @escaping () -> Void) {
    dismissCheckAlert()
    let alert = NSAlert()
    alert.messageText = T("updates.checking.title")
    alert.addButton(withTitle: T("updates.checking.cancel"))
    presentSheet(alert) { _ in cancellation() }   // line 73 — blocks in runModal when there is no key window
    checkAlert = alert                            // line 74 — never reached until the user dismisses it
}
```

Root cause. `presentSheet` takes the modal branch when `NSApp.keyWindow == nil` ([line 378-386](/Users/merlindumbledore/Projects/Vibeduck/Sources/UpdaterUserDriver.swift:378)) and calls `alert.runModal()`, which does not return until a button is pressed. Therefore `checkAlert` stays `nil` for the whole check, so every terminal callback — `showUpdateFound`, `showUpdateNotFoundWithError`, `showUpdaterError` — calls `dismissCheckAlert()`, which does nothing.

Two visible consequences, both on the scenario commit `bf533a3` ("show update-check feedback when no window is open") was written for:

1. The "Checking for Updates…" alert stays on screen after the check ends, and the result alert (`showUpdateFound` / not-found / error) runs as a *nested* app-modal on top of it. When the user answers the result alert and returns, the checking alert is still there. Clicking its Cancel then fires `cancellation()` — the closure ignores the response (`{ _ in cancellation() }`) — aborting a check that already finished.
2. `NSApp.keyWindow` at that moment is the stranded `NSAlert` panel, so the download log panel from `presentLogPanel()` sheets onto the alert instead of the main window, i.e. onto a window that is itself modal.

This is the menu-bar path: when the user checks for updates from the status item while another app is frontmost, the app is `.accessory` and inactive, so `keyWindow` is `nil` and the broken branch is the one taken. The sheet branch is the exception, not the rule.

Proposed fix (literal diff, `Sources/UpdaterUserDriver.swift`):

```diff
     func showUserInitiatedUpdateCheck(cancellation: @escaping () -> Void) {
         dismissCheckAlert()
         let alert = NSAlert()
         alert.messageText = T("updates.checking.title")
         alert.addButton(withTitle: T("updates.checking.cancel"))
-        presentSheet(alert) { _ in cancellation() }
-        checkAlert = alert
+        // Claimed before presenting: the modal path blocks inside runModal, so a
+        // reference taken afterwards would leave every terminal callback with
+        // nothing to dismiss and the alert on screen for the rest of the run.
+        checkAlert = alert
+        presentSheet(alert) { [weak self] response in
+            // A terminal callback already retired this alert; a click on it then
+            // must not cancel a check that has finished.
+            guard let self, self.checkAlert === alert else { return }
+            self.checkAlert = nil
+            if response == .alertFirstButtonReturn { cancellation() }
+        }
     }
```

```diff
     private func dismissCheckAlert() {
-        if let window = checkAlert?.window { window.endSheet(window) }
-        checkAlert = nil
+        guard let alert = checkAlert else { return }
+        // Cleared first: ending a modal session re-enters the completion handler
+        // above, which must find nothing to speak for.
+        checkAlert = nil
+        guard let window = alert.window else { return }
+        if let parent = window.sheetParent {
+            parent.endSheet(window)
+        } else if window.isVisible {
+            // Presented modally (there was no key window to sheet onto): stop the
+            // modal session it is holding open, then take the panel down. Without
+            // this the check's own alert outlives the check.
+            NSApp.stopModal(withCode: .abort)
+            window.orderOut(nil)
+        }
     }
```

Test that fails without the fix. The repo already pins source-level invariants by reading `Sources/` (see `testOnlyBulkActionsStartsAResign`, `testShadowsAreNotPaintedWithTheInkToken`), so the same style applies here: `Tests/UpdaterCheckAlertTests.swift` — `testTheCheckingAlertIsClaimedBeforeItIsPresented` reads `Sources/UpdaterUserDriver.swift`, isolates the `showUserInitiatedUpdateCheck` body, and asserts the index of `checkAlert = alert` is **before** the index of `presentSheet(`. On today's code it is after; on the fix it is before. Pair it with the pure-behaviour half of the claim:

```swift
func testAClickOnARetiredCheckingAlertDoesNotCancelTheCheck()
// checkAlert === alert fails after the terminal callback retired it → no cancellation()
```

Manual check that no unit test can cover: with every window closed, start a check from the status menu while another app is frontmost. Today: the checking alert is still up behind the result alert, and it stays after the result is answered.

---

## Finding 2 — SHOULD-FIX: the new contrast test measures white, not the card the pills sit on

Evidence:
- [ContrastTests.swift:152](/Users/merlindumbledore/Projects/Vibeduck/Tests/ContrastTests.swift:152) `testStatusTextMeetsAAOnTheCardGroundItSits`
- [ContrastTests.swift:160](/Users/merlindumbledore/Projects/Vibeduck/Tests/ContrastTests.swift:160) `let tint = Contrast.blend(fill, over: scheme.surface, alpha: 0.15)`
- The card it claims to cover: [SettingsView.swift:1180](/Users/merlindumbledore/Projects/Vibeduck/Sources/SettingsView.swift:1180) `SettingsCard` → `RaycastCard(glass: true)` → [Theme.swift:230](/Users/merlindumbledore/Projects/Vibeduck/Sources/Theme.swift:230) `.background(.ultraThinMaterial, in: shape).overlay(shape.fill(surfaceCard.opacity(0.45)))`

Root cause. The test's docstring says the pills are "Pinned to the card ground they actually paint on", but the code blends the 15% tint over `scheme.surface` — pure white (`0xFFFFFF`) — which is the ground the *other* pill test already covers. The dossier header and the Settings extension rows sit on a `SettingsCard`, i.e. `.ultraThinMaterial` plus 45% `surfaceCard`, which on a `canvas` background lands near the `canvas`/`surfaceCard` end of the ladder, not white. On the deployment target (macOS 15) that material branch is the one that paints.

The numbers, computed with the app's own `Contrast.blend`/`Contrast.ratio` (I re-ran the math against [Contrast.swift](/Users/merlindumbledore/Projects/Vibeduck/Sources/Design/Contrast.swift); it matches byte for byte):

| ground | red pill text | yellow pill text |
|---|---|---|
| `surface` (what the test uses) | 4.53 | 4.64 |
| `canvas` | 4.18 | 4.31 |
| `surfaceElevated` | 4.02 | 4.15 |
| `surfaceCard` | **3.83** | **3.92** |

So the "fix" for the dossier header may have made contrast *worse* than the canvas it replaced (the comment at the header says canvas was 4.18 / 4.31), while the test reports green because it measures white. The 4.53 / 4.64 figures in the designer's wave-3 re-audit are the `surface` numbers.

Weakening, stated honestly: I cannot unit-test what `.ultraThinMaterial` composites to, so "below AA on the glass" is an inference from the material's own definition, not a measurement. What is not an inference is that the test does not exercise a card ground at all and duplicates the pair table above it.

Proposed fix — make the test name true, and pin the worst case:

```diff
     func testStatusTextMeetsAAOnTheCardGroundItSits() {
         for scheme in schemes {
             let pairs: [(String, UInt, UInt)] = [
                 ("accentRedText", scheme.accentRedText, scheme.accentRed),
                 ("accentGreenText", scheme.accentGreenText, scheme.accentGreen),
                 ("accentYellowText", scheme.accentYellowText, scheme.accentYellowText),
             ]
+            // The card is glass, so the pill's ground is whatever the material
+            // resolves to over the sheet — never white. The darkest step of the
+            // ladder is the worst case it can land on, so that is the ground to
+            // clear, not `surface`.
+            let ground = scheme.surfaceCard
             for (name, text, fill) in pairs {
-                let tint = Contrast.blend(fill, over: scheme.surface, alpha: 0.15)
+                let tint = Contrast.blend(fill, over: ground, alpha: 0.15)
                 let ratio = Contrast.ratio(text, tint)
                 XCTAssertGreaterThanOrEqual(
                     ratio, minimumTextRatio,
-                    "\(scheme.name): \(name) on its 15% tint over the card ground is \(String(format: "%.2f", ratio)):1")
+                    "\(scheme.name): \(name) on its 15% tint over surfaceCard is \(String(format: "%.2f", ratio)):1")
             }
         }
     }
```

That test fails today (light: 3.83 and 3.92), which is the honest state of the palette. The follow-on decision — darker pill text, a solid (non-glass) card ground for the dossier header, or a lower tint alpha — is the designer's, not mine; if the palette stays, at least the test stops certifying a ground the app never paints.

---

## Finding 3 — SHOULD-FIX: `c0dba2f` introduced three nested scroll regions in FeedbackSheet

Evidence: [FeedbackSheet.swift:54](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Health/FeedbackSheet.swift:54) outer `ScrollView`; [:79](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Health/FeedbackSheet.swift:79) stats block `ScrollView` (104 pt); [:99](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Health/FeedbackSheet.swift:99) full-report `ScrollView` (160 pt) inside the `DisclosureGroup`.

Root cause. The wave's own rule was "footer buttons always reachable, no nested scroll views". The footer is now outside the scroll view, which is correct, but the two inner scrollers sit *inside* the new outer one. On macOS the wheel over a bounded inner scroller is captured by it, so over roughly half the sheet the surface does not scroll: the reader sees a middle that "does not move", which is the exact complaint the change was meant to end. `ExtensionDetailSheet` is clean — one scroller, no nesting — so this is specific to the feedback form.

Proposed fix (smallest change that keeps one scroll region): drop the inner scrollers and let the outer one own the scrolling.

```diff
-                    ScrollView {
-                        Text(verbatim: StatsReport.statsBlock(entries))
-                            .font(Theme.Font.mono())
-                            ...
-                            .padding(Theme.Space.sm)
-                    }
-                    .frame(height: 104)
+                    Text(verbatim: StatsReport.statsBlock(entries))
+                        .font(Theme.Font.mono())
+                        .foregroundStyle(Theme.Colors.body)
+                        .textSelection(.enabled)
+                        .frame(maxWidth: .infinity, alignment: .leading)
+                        .padding(Theme.Space.sm)
+                        .frame(height: 104, alignment: .topLeading)
+                        .clipped()
```
and the same shape for the full-report block (`frame(height: 160, alignment: .topLeading).clipped()`), which is collapsed by default anyway.

Test: not unit-testable (it is a hit-testing property). The verification is the existing screenshot regression at 13-inch: open the form, expand the full report, wheel over the stats block and confirm the sheet scrolls.

---

## Finding 4 — SHOULD-FIX (docs): `docs/features/shared.md` documents a deleted file and a renamed member

Evidence:
- [docs/features/shared.md:55](/Users/merlindumbledore/Projects/Vibeduck/docs/features/shared.md:55): "`ExtensionGlyph` vẽ icon … (`ExtensionGlyph.swift:6-33`)"
- [:105](/Users/merlindumbledore/Projects/Vibeduck/docs/features/shared.md:105): table row `| Sources/Features/Shared/ExtensionGlyph.swift | Icon extension hoặc monogram |`
- [:100](/Users/merlindumbledore/Projects/Vibeduck/docs/features/shared.md:100): "`deliveriesItem` `:134`"

Root cause. `8efc355`/`6bc1880` deleted `ExtensionGlyph.swift` (zero references remain in `Sources/` and `Tests/` — I verified) and `012fffa` renamed `deliveriesItem` to `recentItem` ([StatusItemController.swift:261](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Shared/StatusItemController.swift:261)). The docs table still lists the file as an existing source and names a member that no longer exists.

Fix: replace the `ExtensionGlyph` sentence with `HistoryIcon` in `Sources/Design/Components.swift`, delete the table row, and change `deliveriesItem` `:134` to `recentItem` `:261` with the current line numbers. No test; this is the docs-impact rule, and the pre-publish pipeline includes docs.

---

## Finding 5 — NICE-TO-HAVE: `updateAvailable` is never cleared when the user skips

Evidence: [Updater.swift:187](/Users/merlindumbledore/Projects/Vibeduck/Sources/Updater.swift:187) sets it true; it is cleared only by `updaterDidNotFindUpdate` ([:193](/Users/merlindumbledore/Projects/Vibeduck/Sources/Updater.swift:193)). `UpdaterUserDriver.showUpdateFound` replies `.skip` or `.dismiss` without telling `Updater` anything.

Effect: after "Skip This Version", the status mark keeps the teal dot and both menus keep saying "Check for Updates — New Version Ready" for a release Sparkle will never offer again, until some later successful check returns nothing. The new `updateEntry` wording makes the stale claim louder than it used to be.

Fix sketch: add `func clearUpdateAvailable() { updateAvailable = false }` to `Updater` and call it from `showUpdateFound` on the `.skip` / `.dismiss` branches. Test: `Updater.clearUpdateAvailable()` flips `updateAvailable` from true to false (pure, but needs the singleton — the existing `UpdateChannelTests` style already touches `Updater` statics, so an injected seam would be cleaner).

---

## Finding 6 — NICE-TO-HAVE: `testTheChannelIsOffUntilTheUserAsksForIt` is a tautology

Evidence: [UpdateChannelTests.swift:51](/Users/merlindumbledore/Projects/Vibeduck/Tests/UpdateChannelTests.swift:51). It creates a fresh `UserDefaults` suite and asserts `bool(forKey:)` is `false`.

That asserts Foundation's behaviour on an empty domain, not the app's. It passes if `betaChannelKey` is wrong, if `betaChannel` were ever defaulted to `true`, and if the opt-in were never read at all. To actually pin "a fresh install stays on official": assert `Updater.feedURL(beta: UserDefaults(suiteName:)…bool(forKey: betaChannelKey), …) == official`, or construct `Updater` with an injected defaults store. The rest of the file (`feedURL`, `canOfferCheck`, `claimsCheck`, and the Info.plist pairing test) is honest and worth keeping.

---

## Finding 7 — NICE-TO-HAVE: the run's last lines can land below the fold

Evidence: [TerminalLogView.swift:79](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Shared/TerminalLogView.swift:79) `if isRunning { Cursor(isSolid:).id(shown.count) }`; [:88](/Users/merlindumbledore/Projects/Vibeduck/Sources/Features/Shared/TerminalLogView.swift:88) `proxy.scrollTo(shown.count, anchor: .bottom)`.

`scrollTo(shown.count)` resolves only because the cursor carries that id, and the cursor exists only while `isRunning`. When a run ends, `startRevealing()` sets `visible = total` in one update, so `isRunning == false` and no id `shown.count` is in the tree at the moment `onChange(of: shown.count)` fires — the final reveal does not scroll. The new `followsTheEnd` guard makes this path load-bearing (before `c0dba2f` the same no-op was silent). Fix: give the trailing element an id that outlives the run, e.g. keep `Cursor` mounted with `opacity(isRunning ? 1 : 0)` and `.accessibilityHidden(true)`, so `.id(shown.count)` always exists. Test: none practical; note it as pre-existing, now reachable.

Related risk worth a manual check, not a finding: `onScrollGeometryChange` and `onChange(of: shown.count)` are order-dependent. If geometry is evaluated before the scroll inside a reveal tick, `followsTheEnd` flips false and auto-follow stops for the session. The 24 pt threshold absorbs one 4-line tick at this font size on paper, but I have not run it.

---

## Things I checked and found sound

- **Localization.** 562 keys, exact parity across `copy/*.json`, `Copy.strings`/`CopyAgent.strings` in both languages; `gen-copy.py --check` ok; no dangling `menubar.deliveries.*` or `menubar.menu.deliveries`; every literal key in code resolves. The removal of the menu's second list is complete. `ExtensionHealthMonitor.swift:263` still uses `menubar.deliveries.more`, which is still defined.
- **`DeliveredCard` head/tail (6b99083).** The `ViewThatFits(in: .vertical)` pair is sound: `tail(carryScrolls: true)` keeps the carry list's own bounded scroller (`maxHeight: 96`) only while the whole tail fits, and the fallback wraps `tail(carryScrolls: false)` so the carry list expands inline. Never two scrollers. `showsCarryDetail` is animated on the parent with `Theme.Motion.micro`/fade. Confetti overlay is `allowsHitTesting(false)` + `accessibilityHidden(true)`, and unmounts at progress 1 with a `playToken` guard.
- **Motion consolidation.** Exactly one `static func pick` and one set of spring/curve tokens, both in `Tokens.swift`; no duplicate `Animation.spring` anywhere. `RunningGearModifier`, `PulseSymbolModifier`, `BounceSymbolModifier` each carry their own `reduceMotion` guard, and `PhaseStepper.swift:202` now calls `.runningGear(running)` without the redundant argument. `StampIn` under Reduce Motion swaps the spring for the shared fade and drops the stagger — correct reasoning. Remaining literal animations (`DuckScene` beats, `DropGlyph`/`emptyFloat` 4.8 s drift, `hoverPulse`, confetti/halo) are either choreography or `!reduceMotion`-guarded at the call site.
- **Destructive button width (69ce28e).** Removing `maxWidth: .infinity` from the style and stretching the caller's label is right; `UninstallConfirmSheet` keeps the half-row pair. `onPrimary` on `accentRedText` is pinned (5.49:1 light) — the fill choice is correct, unlike the old `accentRed` at 3.91:1.
- **Termination retry.** The budget genuinely lives on the install, not the callback: `TerminationRetryBudget` is reset only by `showDownloadInitiated`, `applicationTerminated == true`, and teardown, and `takeAttempt` saturates at `spent` so the ten-report test is a real pin. `showInstallingUpdate` never opens a second panel; the outer `guard logPanel == nil` plus the first-report guard can't double-present.
- **`logPanelWidth`.** `minimum 420`, `content` capped to `host - 32`; tests pin 508 / 528 / 600 / floor. `Theme.Space.xxl == 32` confirms the arithmetic.
- **`ExtensionHealthMonitor.drainQueuedScan`.** `scanTask = nil` precedes the drain, so the replay's `guard scanTask == nil` passes; the failed-sweep path now replays too, and the new test drives a genuinely failing sweep. Correct.
- **`RecentConversions` re-sign ownership.** The per-view `resign()` is gone; the sheet reads `BulkActions` like the Settings row does, with generation-tagged progress and a synchronous claim in `resignOne`. `testOnlyBulkActionsStartsAResign` enforces the single owner.
- **`generated` glyph removal.** Zero `ExtensionGlyph` references in `Sources/` and `Tests/`; the four call sites use `HistoryIcon` (+ explicit 26 pt frames in the queue and import rows).

---

## OBJECTIONS

1. **I object to shipping the no-window update path as it stands.** Finding 1 is on the exact scenario the wave set out to fix, and it is reachable with the default configuration (menu-bar check, app not frontmost). It needs the fix or a documented decision to present the checking alert as a floating panel instead of a modal — which would also remove the nested app-modal risk entirely, since `runModal` currently freezes the gather path for as long as the user ignores the alert.
2. **I object to the wave being called contrast-complete.** The docstring claims a card ground; the assertion measures white, and the darker grounds fail. Shipping it makes the next audit read wave 3 as "pills clear AA on the card", which is not established. Finding 2's test change should land in this release, even if the palette decision lands in the next.
3. **I object to the nested scrollers in `FeedbackSheet`** while the wave's own acceptance line says "no nested scroll views". Either drop the inner scrollers or strike that line from the report.
4. **Process:** [Vibeduck.xcodeproj/project.pbxproj](/Users/merlindumbledore/Projects/Vibeduck/Vibeduck.xcodeproj/project.pbxproj) was hand-edited to drop the `ExtensionGlyph.swift` entries. AGENTS.md says edit `project.yml`, never the generated project. The edit is byte-equivalent to what `xcodegen generate` would produce and the release regenerates it, so there is no drift — but it should be called out in the report rather than left as an undocumented exception.
5. **`showUpdateFound` / `showReady` / `showUpdateNotFoundWithError` all use `activateAndRunModal` unconditionally**, so a user who *does* have the main window in front gets an app-modal alert that blocks the whole app rather than a sheet — the app already knows how to sheet (`presentSheet`). That inconsistency is a design decision I did not make; flagging it so it is made deliberately rather than by accident.

## Not verified

- No runtime reproduction of Finding 1 (needs the real app: menu-bar check with all windows closed, another app frontmost). The reading of `runModal` blocking and `checkAlert` being assigned after it is direct from the source.
- `.ultraThinMaterial`'s exact composite value on macOS 15 — Finding 2's failing numbers are for the ladder steps; the glass value sits between `canvas` and `surfaceCard`, both of which fail for red/yellow.
- No full `scripts/test.sh` run (read-only brief); the four narrow classes I ran are green.

Status: DONE_WITH_CONCERNS
Summary: Localization, motion, the DeliveredCard scroll split and the re-sign ownership all hold up, but the update-checking alert is unset on the no-key-window path so it strands on screen and the log panel sheets onto it — and the new contrast test measures white while claiming the card ground the pills actually paint on.
Concerns/Blockers: Finding 1 is a ship-blocker on the exact scenario the wave targeted; Finding 2 means the a11y claim is unproven and the darker ladder steps fail AA for the red and yellow pill text.
