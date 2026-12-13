# Full review — everything unpushed since the published tag `10ffa1e`

**Date:** 2026-11-30
**Reviewer:** review sub-agent (read-only; the only file this session created is this one)
**Scope:** `git diff 10ffa1e..HEAD` — 16 commits: `98d79de`, `4529f71`, `8941411`, `881f821`, `c8942d4`, `b439e93`, `509c9b2`, `4363820`, `c9c3340`, `9b67440`, `d7efbd9`, `ef20c80`, `f8202f0`, `ebc7020`, `05490d9`, `cd676dc` (41 files, +1571/−78)
**Branch:** main — nothing pushed; worktree clean before and after.

Status: DONE_WITH_CONCERNS

Summary: All three gates are green (app 870 tests, engine 313 tests, copy tables 481 keys) and the wow-motion pass is well-scoped — every new animation is a transform/opacity driven by a single state flip, Reduce Motion is honoured at four of the five new sites, and neither `ConfettiBurst` nor the aurora runs a timer. One critical defect does block publish: `minimumXcodeVersion = (16, 0)` turns a working Xcode 15 setup on macOS 13.5–14.4 into a hard conversion failure with a remedy that OS cannot satisfy. Nine further findings follow, of which two are new code defects in the shim and the cascade, and one is a Reduce Motion regression against the existing `StampIn` helper.

## Findings

### 1. CRITICAL — the Xcode 16.0 floor refuses a supported macOS range and offers a fix that range cannot install

`Sources/CLIRunner.swift:120` sets `minimumXcodeVersion = (16, 0)`; `Sources/CLIRunner.swift:222-226` returns `.tooOld` from `xcodeStatus()`. That status is not advisory: `Sources/ConverterViewModel.swift:419-428` reads

```swift
guard snapshot.xcode == .ready else {
    carried?.staged?.finish()
    xcodeStatus = snapshot.xcode
    needsXcode = true
    failureSummary = Self.xcodeMessage(for: snapshot.xcode)
    phase = .failed
    ...
}
```

so pressing Convert on a Mac with Xcode 15 fails the run with *"Xcode 15.4 is too old; Agent Duck needs Xcode 16.0 or newer."* The app's deployment target is `macOS: "13.5"` (`project.yml:7`). Xcode 16 requires macOS 14.5, so **every macOS 13.5–14.4 user can install no newer than Xcode 15.x** — and both `.tooOld` action paths lead there: `Sources/Features/Setup/SetupView.swift:330` and `Sources/UserModeView.swift:632-641` call `openXcodeInstall()` → `macappstore://…/id497799835`, whose page on those systems says the app requires a newer macOS. The only escape offered is "Recheck", which cannot change the answer.

This is a regression, not a policy: before `8941411`, `xcodeStatus()` returned `.ready` whenever `xcodeReady()` held, and `.tooOld` is only reachable *after* `xcodeReady()` is true (`:198`, `:222`) — i.e. `safari-web-extension-packager` resolves and the first launch is complete, so the conversion would have succeeded. The code says so itself at `Sources/CLIRunner.swift:115-118`: 16.0 is "a support floor, not a capability boundary". `plans/reports/xcode-min-version-20261128.md` dismisses the interaction ("The app's macOS 13.5 deployment target is separate"), which is the reasoning I am contesting — the two are not separate when the failure is total and the remedy is impossible.

This is a decision recorded in a report, so I am not silently reversing it. Three concrete options:

- **(a) Lower the floor** to `(15, 0)` (oldest line that runs on 13.5) or `(13, 0)`, keeping the check as a "very old Xcode" warning. Cheapest, keeps the feature, restores the old behaviour for everyone affected.
- **(b) Make the floor OS-aware** — `.tooOld` only when the installed Xcode is older than what the running macOS can install, and otherwise warn. Correct, more code.
- **(c) Keep the block and raise `deploymentTarget`** to 14.5 in `project.yml`, and add `openXcodeDeveloperDownloads()` to the `.tooOld` panel so a 13.5 user at least gets "your Mac needs a newer macOS" instead of an App Store page that refuses. Docs must then say the app no longer supports 13.5.

Take (a) or (c); leaving (b) implicit is how the current state arrived.

**PM resolution (2026-11-30): option (c).** The floor stays at `(16, 0)` and the app's
deployment target moves to macOS 14.5 (`project.yml`, `LSMinimumSystemVersion` follows),
because Xcode 16 installs only on macOS 14.5+. The `.tooOld` panel additionally offers
Apple's developer downloads next to the App Store link. Docs updated to match
(README, user-guide, constraints, architecture).

### 2. MEDIUM — "is Xcode usable" now has three answers, and the fix path still uses the old one

`Sources/CLIRunner.swift:364-368`:

```swift
private static func outcome(of result: AdminResult) -> FixOutcome {
    if xcodeReady() { return .fixed }
```

`xcodeReady()` (`:129`) does not include the version check, so after `selectXcode()`, `finishXcodeFirstLaunch()` or the licence accept, a too-old Xcode reports **`.fixed`** while `xcodeStatus()` reports `.tooOld`. The user sees success and then the old-state card again.

`Sources/ConverterViewModel.swift:707` repeats it in the other direction: the `.rerun` action sets `xcodeStatus = .ready` unconditionally before `userConvert()`, so the gate is erased on retry.

Suggested fix: one predicate — `static func xcodeUsable() -> Bool { xcodeStatus() == .ready }` — used by `outcome(of:)`, and drop the hardcoded `.ready` at `ConverterViewModel.swift:707` in favour of re-reading the probe.

### 3. MEDIUM — the shim writes `chrome.runtime.lastError` under `'use strict'` with no guard

`Engine/Sources/EngineCore/NativeMessagingShim.swift:78-85`:

```js
return function (extensionId, message, callback) {
    rt.lastError = { message: LAST_ERROR };     // line 80
    var done = function () {
        if (typeof callback === 'function') { callback(); }
        rt.lastError = undefined;               // line 83
    };
```

The IIFE runs `'use strict'` (line 3). `runtime.lastError` is an *existing* WebKit member, and Chrome's IDL marks it `readonly`; a strict-mode assignment to a read-only data property (or to an accessor with no setter) throws `TypeError`. If WebKit defines it that way, the stub becomes the exact `TypeError` ADR-0006 exists to prevent — on the `sendNativeMessage` path only, so `connectNative` would keep working and the bug would look intermittent. `define()` at lines 106-113 already shows the right pattern for exactly this hazard, but it is used only for the two *new* members. No test can see this: `TransformTests` asserts on the shim text, never on its runtime behaviour.

Suggested fix: mirror `define()` for `lastError`, e.g. `try { rt.lastError = v } catch (e) { try { Object.defineProperty(rt, "lastError", { value: v, writable: true, configurable: true }) } catch (e2) {} }`, and use the same helper in both places. Worth a one-line note in ADR-0006 recording that this slot needed the fallback.

### 4. MEDIUM — the batch cascade cannot actually ripple across the transition that matters, and the comment's guarantee is not enforced

`Sources/Features/Main/WorkspaceGrid.swift:133-142` attaches the delay to `status`:

```swift
status
    .animation(
        Theme.Motion.pick(Theme.Motion.snappy.delay(min(Double(position - 1), 8) * 0.06),
                          reduceMotion: reduceMotion, reduced: Theme.Motion.fade),
        value: item.status)
```

Two problems.

**(a) No visible ripple on the path it targets.** `status` is a `@ViewBuilder` `switch` (`:167-186`): `.pending/.done/.failed/.skipped` render `StatusPill`, while `.preparing/.converting` render `busyChip` (an `HStack`). SwiftUI animates *properties* within one view identity; a change from `StatusPill` to `HStack` is a structural replacement, which has no transition here and therefore paints instantly regardless of the animation's delay. So `.converting → .done` — the only real batch-completion path — is not delayed at all, and `.pending → .done` only animates the pill's tint (the `Text` swaps instantly). If the intent is the domino described in `plans/261130-1530-wow-motion/plan.md` row #5, it needs a matched identity: one `StatusPill` whose text/kind are animated, or an explicit `.transition` plus `.animation` on the container. **Verify by eye on a 10-item run before deciding** — this is the one finding I could not settle by reading alone.

**(b) The comment overclaims.** The comment says live states "stay on the card's immediate animation above, so the busy chip never lags". Modifier precedence does not give that: an inner `.animation(_:value:)` wins for its own subtree, and `status` is that subtree — busy states included. It holds today only because the `StatusPill ↔ busyChip` swap is not animatable, i.e. for the same reason the cascade is invisible. Add a `.transition` to `busyChip` (a natural next step) and the acknowledged ≤0.48 s lag becomes real on every `preparing → converting` tick. Suggested fix: scope the delay to settled states only, e.g. `.animation(reduceMotion ? fade : (item.status.isBusy ? snappy : snappy.delay(…)), value: item.status)`.

The documented trade-off itself is fine and I am not objecting to it — `min(Double(position - 1), 8) * 0.06` caps at 0.48 s, `position` is 1-based (`:112`), so the first card's delay is 0 and never negative.

### 5. MEDIUM — Reduce Motion: the failed seal still rotates; the plan's reduce-motion render test was not written

`Sources/Features/Main/MainCards.swift:255-262`:

```swift
.rotationEffect(.degrees(stamped ? -12 : 0))
.scaleEffect(stamped || reduceMotion ? 1 : 2.4)
.opacity(stamped ? 0.9 : 0)
.animation(Theme.Motion.pick(Theme.Motion.durationStamp.delay(0.15), reduceMotion: reduceMotion), value: stamped)
```

Scale and the spring are gated; rotation is not. Under Reduce Motion, `stamped` still flips and the seal **rotates 0 → −12°** over the 0.15 s fade. The existing helper already gets this right — `Sources/Features/Animation/Motion.swift:97-104` wraps the rotation in `settled` (which includes `reduceMotion`) — so the hand-rolled version is a regression against the file next door. Suggested fix: `.rotationEffect(.degrees(reduceMotion ? 0 : (stamped ? -12 : 0)))`, or pass the seal through `StampIn` with a `tilt:` argument.

Separately: `plan.md` §Validation requires "có test mép render với `accessibilityReduceMotion = true` nếu có view mới". `Tests/ConfettiBurstTests.swift` tests only `hash`; `grep -rn ReduceMotion Tests/` returns `MenuBarIconStateTests` alone. The requirement is unmet — which is why #5's rotation slipped through. Not worth a UI test harness for one modifier, but the seal's gate should at least be a pure function with an assertion.

### 6. MEDIUM — the confetti overlay outlives its burst and re-enables hit testing on an inert card

`Sources/Features/Main/MainCards.swift:158-170`:

```swift
.allowsHitTesting(false)
.overlay {
    if !reduceMotion, confetti > 0 {
        ConfettiBurst(progress: confetti, colors: Self.confettiColors)
    }
}
```

Two things follow from `confetti` never returning to 0 (`:179-180` animates 0.001 → 1 and stops there):

- The overlay stays mounted for the life of the card with 40 `Rectangle`s at `progress == 1`, `opacity == 0`. No timer leaks and no ongoing animation — the burst is genuinely a pure function of `progress`, which I verified — but the views remain laid out, and the plan's own constraint "confetti là ~40 view một lần, không chặn hit-testing" is only half met.
- `.allowsHitTesting(false)` is applied *before* the overlay, so it does not cover it. SwiftUI's `opacity(0)` does not disable hit testing, and `position(x:y:)` does not clip, so particles flung up to ~300 pt above the card can remain hit-testable proxies over the area above it. The card is deliberately inert ("a click on it does nothing", `:161-162`); this quietly exempts whatever the confetti covers.

Suggested fix: `.allowsHitTesting(false).accessibilityHidden(true)` on the overlay, and unmount when it finishes — e.g. a `Task { try? await Task.sleep(for: .seconds(1.2)); confetti = 0 }` in `onAppear` (macOS 13.5-safe, unlike `withAnimation(_:completion:)`).

### 7. LOW — `abandon()` removes the generation unconditionally, unlike the two removals beside it

`Sources/Features/Health/BulkActions.swift:180-183` does `resigningGenerations.removeValue(forKey: rec.id)` with no generation check, while `:163-167` and `:381-385` both guard with `if resigningGenerations[rec.id] == gen`. The guarded pair exists precisely so a late/abandoned attempt cannot delete a newer attempt's token; `abandon` is the third writer and skips it. I traced the interleavings and could not construct a live failure — `resignBusy` keeps a new attempt from starting while the row still holds a token, and `abandon` is the call that clears it — so this is a consistency defect, not a demonstrated bug. Suggested fix: `func abandon(_ rec: ConversionRecord, progressRange: Range<Double>, generation: UUID? = nil)` and check when a token is supplied.

### 8. LOW — the origin cache is still not invalidated by an out-of-band app replacement

Carried from `final-review-20261130.md` finding 3, now partially fixed: `9b67440` added `ConversionRecord.clearOriginCache()` at `Sources/ConverterViewModel.swift:559-561` (post-install) and at the three scan entry points (`Sources/Features/Shared/ExtensionRecovery.swift:105, 121, 141`). Thread safety is sound — every read and write is under `originCacheLock` (`:279-288`).

What remains: an app replaced at the same path by something outside those flows (the user drops a foreign build over `/Applications/<name>.app`, an updater rewrites it in place) keeps its cached origin until some later scan, and `refreshHealth` — which runs after every re-sign precisely to re-classify the row — does not clear it. Suggested fix: key the cache on `(path, mtime)`, or clear it in `refreshHealth`'s completion. Low because the wrong answer is a mislabelled row and one skipped re-sign target, self-healing on the next scan.

### 9. LOW — a mixed file loses the `NOT_REWRITABLE` signal at the reason-code level

`Engine/Sources/EngineCore/Transforms.swift:459`:

```swift
reason: rewritten > 0 ? "NATIVE_MESSAGING_CALL_UNSUPPORTED" : "NATIVE_MESSAGING_CALL_NOT_REWRITABLE",
```

A file with both a rewritten call and a destructured/bracket-accessed one reports only `UNSUPPORTED`; the "some call sites were left alone" fact survives only inside `detail`, so anything keyed on the reason code (a report consumer, a future repair pass) cannot see that the file is still partly unmigrated. Folding to one entry per file is right — the previous review asked for exactly that and the spec invariant at `docs/specs/report-format.md:402` now holds — but the code chosen is the weaker of the two. Suggested fix: keep the single entry and make the reason depend on the remaining gap (`seen > rewritten` → `NOT_REWRITABLE`), since that is the actionable one; or name the merged reason for what it says.

### 10. LOW — `Quirk.degradation` is now stale and nothing reads it

`Engine/Sources/EngineQuirks/Registry.swift:143` still declares `degradation: "NATIVE_MESSAGING_CALL_NOT_REWRITABLE"`, which the transform no longer emits on its main path. `grep -rn "\.degradation\b" Engine/Sources Engine/Tests Sources Tests` returns only the property assignment, so the field is dead. A future reader will trust it. Suggested fix: drop the field, or turn it into `degradations: [String]` listing both codes.

### 11. LOW — a shebang at byte 0 breaks shim placement; a BOM-only file gets a stray `;`

`Engine/Sources/EngineCore/Transform.swift:414-416` starts at `end = 0` (or 3 past a BOM) and `skipSpaceAndComments` stops at `#`, so a file beginning with `#!/usr/bin/env node` yields `prologueEnd == 0` and `Transforms.swift:441` inserts the shim *before* the hashbang, which must be the first byte — the file stops parsing entirely. Rare in extension bundles, total when it happens, and it fails in the one direction the ASI fix at `:436-440` was designed to avoid. Also cosmetic: for a BOM-only file `prologueEnd == 3` and `bytes[2] == 0xBF` satisfies `needsSemicolon` (`:436-438`), so the output gains a leading `;` that terminates nothing.

Suggested fix: skip a leading `#!…\n` before computing the prologue end, and treat `prologueEnd == bomLength` as "no directive".

### 12. LOW — the generation test still does not touch production code

Carried from `final-review-20261130.md` finding 10, still open. `Tests/BulkActionsTests.swift:172-206` re-implements the guard inside the test's own closure

```swift
let oldCallback = { (value: Double) in
    Task { @MainActor in
        guard bulk.resigningGenerations[rec.id] == gen1 else { return }
```

and then asserts its own copy behaves. Delete the real guard at `Sources/Features/Health/BulkActions.swift:152-158` and this test still passes. Suggested fix: call `resignRecord(rec, generation:)` twice on the same id with a progress-emitting body and assert that the superseded attempt's callback does not move `resignProgress`.

### 13. LOW — presentation nits in the new motion

- `Sources/Design/Components.swift:167-176`: the comet is an 8 pt circle plus a 6 pt-radius shadow inside a 4 pt bar. The geometry is right — `ZStack(alignment: .leading)` puts the circle's centre at `x = 4`, and `.offset(x: barWidth - 4)` lands it exactly on the fill's tip, and both bar width and comet offset are linear in `value`, so they stay locked under interpolation. But nothing clips, so the dot overhangs the bar by 2 pt above and below, and at 100 % the glow can crowd the label. It also pops in unannounced when `value` crosses 0.001 (the insertion has no transition). Worth a `.clipShape(Capsule())` on the track or a fade-in.
- `Sources/Features/Main/MainCards.swift:252-262`: the 44 pt seal sits `.topTrailing` offset `(-Space.md, Space.md)`, inside the card's content column. In a narrow window it can sit on the right edge of `headline` (`.lineLimit` absent, `multilineTextAlignment: .center`). Needs one look at a long headline — I did not run the app.
- `Engine/Tests/EngineCLITests/TransformTests.swift:348` is still named `testBothDegradationsWhenSeenGreaterThanRewritten` while asserting `degradations.count == 1`. Rename to match the folded-entry behaviour.

### 14. INFO — `originCache` is mutable static state under Swift 5 / targeted concurrency

`Sources/Features/Shared/ExtensionRecovery.swift:265-266` is a `private static var` guarded by an `NSLock`. Correct today (`SWIFT_VERSION: "5.0"`, `SWIFT_STRICT_CONCURRENCY: targeted` in `project.yml:20,23`), but it becomes an error the moment the project moves to the Swift 6 language mode. A `final class` holder with the lock inside it costs nothing and removes the future migration debt.

## TestsRun

All three gates run from the repo root after confirming `git status --porcelain` was empty; the tree was still clean afterwards (the `xcodegen` staleness check inside `test.sh` passed without touching `Vibeduck.xcodeproj`).

| Gate | Command | Result |
|---|---|---|
| App | `bash scripts/test.sh` | **green.** `xcodegen` project check clean; `** TEST SUCCEEDED **`; **870 tests executed, 0 failures** in 37.3 s. Then all six script gates: `ok: appcast writer`, `ok: a dry run publishes nothing`, `ok: re-sign sweep continues past refusals and exits non-zero`, `ok copy tables match the JSON (481 keys)`, `ok: every String(localized:) literal has a vi entry` (96 literals across 138 files, 349 vi keys), `ok: batch test picker + stats + reports + store id parser`. Final line `all green`. |
| Engine | `cd Engine && swift test` | **green.** **313 tests executed, 3 skipped, 0 failures** in 11.5 s; swift-testing target ran 0 tests. |
| Copy tables | `python3 -I scripts/gen-copy.py --check` | **green.** `ok copy tables match the JSON (481 keys)`, exit 0. |

Environment: Xcode 27.2 (27B52), Swift 6.4.2 toolchain, target arm64. `scripts/test.sh` passed `PRODUCT_BUNDLE_IDENTIFIER=com.smithwinter.vibeduck.testhost` as an xcodebuild argument because `/Applications/Agent Duck.app` is installed, and ran serially.

Gate coverage is good for what it can see. The gaps that matter here are structural, not accidental: no engine test executes the shim (finding 3), no test renders a view under Reduce Motion (finding 5), and the generation test never enters `resignRecord` (finding 12).

## Clean-room and secrets

- `git diff 10ffa1e..HEAD | grep -iE "viaduct|sparkle-private"` → the only matches are the clean-room rule restated in `plans/261130-1530-wow-motion/plan.md` and the previous report's own audit line. **Zero** new competitor references, **zero** `__vibeduck`→`__viaduct` identifiers, **zero** `~/.viaduct` paths.
- The new shim uses only the `__vibeduck*` prefix (`NativeMessagingShim.swift:108-109`); `define()` protects the two names and touches nothing else on `chrome.runtime`.
- `git diff --name-only 10ffa1e..HEAD | grep sparkle-private-key` → none; `sparkle-private-key.txt` is still gitignored (`.gitignore:20`).
- Pre-existing and outside this diff: `com.viaduct.` / `.viaduct` strings in `Sources/Core/ConversionRequest.swift:30`, `Sources/Features/Shared/ExtensionRecovery.swift:78,85`, `Sources/Features/Advanced/AdvancedConversionSettings.swift:53`, `Sources/Features/StoreButton/SafariExtensionReinstaller.swift:14`, and the deliberate `__viaduct` regression guard at `Tests/SeedScriptBuilderTests.swift:94`. These are interop and migration recognition for the retired engine — not new, and not what AGENTS.md forbids (a shipped JS identifier or a documented `~/.viaduct` path). Flagging them only so a future clean-room sweep does not re-litigate them.

## Answers to the four checks in the brief

1. **`.animation(value:)` scope.** Correct in all five new sites: `PercentLoader` scopes to `value` on the `GeometryReader` so the `%` label stays outside it (`Components.swift:180`); `QueueCard` scopes to `item.status` on `status` alone, leaving `detail` and the `PercentLoader` to the card-level animation (`WorkspaceGrid.swift:135`); the seal scopes to `stamped` on the `Image`; each aurora blob scopes to `drift`; and `UserModeView` swaps only the token on the pre-existing `vm.phase` scope. The problem is not scope but identity — finding 4.
2. **Reduce Motion at every new site.** Four of five honour it: the comet (`Components.swift:171`), the confetti (`MainCards.swift:167`, `:178`), the cascade (`WorkspaceGrid.swift:139-141`, via `reduced: Theme.Motion.fade` so it degrades to the 150 ms cross-fade with no delay), and the aurora (`Theme.swift:234`). The seal is the exception (finding 5). No new site introduces motion that Reduce Motion cannot turn off.
3. **`ConfettiBurst` leaks.** No. There is no timer, no `@State`, no `Timer`, no `repeatForever` — every particle is a pure function of `progress` and `hash` is a deterministic sine hash, which the tests pin. The one lifetime issue is that it is never unmounted after finishing (finding 6), which is a view that stays quiet rather than a leak that grows.
4. **The cascade delay trade-off.** As documented: delay = `min(position − 1, 8) × 0.06 s`, so ≤0.48 s and 0 for the first card, `position` being 1-based. It is confined to the status pill, so the card's live border (`isLive`, `:150-151`) and the `PercentLoader` below stay immediate. I accept the trade-off; my objection is that on the transition it was written for, the delay has nothing animatable to delay (finding 4).

## Objections

None blocking on the review process itself. Three notes for the PM's decision:

- **Finding 1 is a decision, not just a bug.** I am not overriding the 16.0 floor — `plans/reports/xcode-min-version-20261128.md` records it as deliberate. My claim is narrower: the recorded rationale does not account for the macOS 13.5 deployment target, and shipping it as written regresses that range. Options (a), (b), (c) in finding 1; my recommendation is (a) if the check is meant to help, or (c) if 13.5 support is genuinely ending — either way the answer should be written down before the tag.
- **Finding 4 asks for a visual check I could not perform.** I can prove the modifier cannot animate a view-type swap; I cannot prove from source that the result looks wrong, because SwiftUI's identity rules for `@ViewBuilder` branches are the sort of thing a five-second look settles. If the ripple *is* visible on a 10-item run, the finding collapses to part (b), the comment fix, plus the `busyChip` transition risk.
- **Findings 7, 8, 9, 10, 11 and 12 are all low and none of them should hold the tag.** Findings 2, 3, 5 and 6 are worth the same working session, since three of the four are one-line changes and finding 3 is the one that could reproduce the class of bug the last review round was spent on.
