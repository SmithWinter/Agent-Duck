# Pre-publish executor report — v3.0.7-beta..HEAD (2026-12-05)

Range under review: `v3.0.7-beta..HEAD`, three commits — `3ca35ae` (no healthy
tick on foreign-origin rows), `6828744` (terminal-style animated log for update
scenes), `8938ad2` (stream update rebuilds into the terminal log sheet).

```text
Status: DONE_WITH_CONCERNS
Summary: Four real defects in the new terminal log scene are fixed and pinned by tests (a progress line that never named a percent, a postponed relaunch that left the panel stuck saying "then relaunching…", a floating panel that could be closed into a stale state, and a reveal task that never stopped). Two review observations are left unfixed because they are product or cosmetic decisions, and the animation/Sparkle paths are manually verifiable only.
Concerns/Blockers: the "waiting for background work" line that commit 6828744 advertises is invisible on the manual-install path (the panel is already dismissed by then); terminal rendering, sheet sizing and a real Sparkle postpone were not exercised headlessly.
```

## FINDINGS

1. **Fixed — the download percent never rendered.** `updates.log.progress` was
   authored as `"$ Downloaded {0}%"` in all four variants of
   `Resources/Localization/copy/copy-sheets.json`, but `copy(_:mode:args:)`
   applies `String(format:)`, which knows only printf specifiers. `{0}` is not
   one, so the in-place progress line rendered `$ Downloaded {0}` — argument
   dropped, and the lone trailing `%` swallowed with it (checked:
   `String(format: "$ Downloaded {0}%")` prints exactly that) — for the one line
   the commit message calls out ("an in-place `downloaded N%` line"). It was also
   the only key in 550 that used that style; the other 45 formatted keys use
   `%@`. Now `%@%%` in every variant, with the call site passing
   `NSString(string: String(percent))` to match how the neighbouring
   `settings.extensions.log.*` lines pass theirs. `scripts/gen-copy.py` could not
   catch this: it compares specifiers *between* languages and modes, and "none"
   is consistent.

2. **Fixed — a postponed relaunch that gave up left the panel lying and stuck.**
   `Updater.shouldPostponeRelaunchForUpdate` waited out `relaunchWaitLimit`
   (30 min) and then only reset a flag, so the log's last line stayed "Waiting
   for background work to finish, then relaunching…" while the update would in
   fact install at quit — and because `UpdateTerminalLog.isRunning` never went
   false on that path, `TerminalLogPanel` kept its done button disabled
   (`.disabled(isRunning && onCancel == nil)`). The timeout branch now calls a
   new `UpdaterUserDriver.showRelaunchDeferredToQuit()`, which appends a line
   saying the update installs when the app quits and calls `finish()`. The
   success branch keeps `showRelaunchPostponed(false)`: the app is about to
   relaunch there, so there is nothing to end.

3. **Fixed — closing the floating panel left the driver believing it was up.**
   `presentLogPanel` sheets onto `NSApp.keyWindow` and otherwise floats the
   panel. A floated `NSPanel` carries a live `.closable` traffic light (AppKit
   disables it for sheets), and nothing observed the close: `logPanel` stayed
   non-nil with `isReleasedWhenClosed = false`. That is not cosmetic —
   `showInstallingUpdate` uses `guard logPanel == nil` to decide whether the
   plain alert is needed, so a closed panel silently removed the install scene's
   only UI. `UpdaterUserDriver` is now the panel's `NSWindowDelegate` and clears
   `logPanel`/`logCancellation` in `windowWillClose`. Deliberately *not*
   cancelling the download there: closing a progress window hides the scene, it
   does not abort the work, and `dismissLogPanel` uses `orderOut` rather than
   `close`, so programmatic dismissal never reaches this path.

4. **Fixed — the reveal task never stopped.** `TerminalLogView.startRevealing`
   looped `while !Task.isCancelled` with the buffer count it captured, so once it
   had caught up with the lines it kept waking every 50 ms and re-reading a
   constant array for as long as `isRunning` stayed true. Panels are dismissed
   mid-run on a normal install (#3 and the `showReady` → `dismissProgress` path),
   and SwiftUI does not call `onDisappear` for a window that is merely
   ordered out, so the task's own captured state box kept it alive after its view
   was gone. The loop now stops on `TerminalReveal.owesLines`, a tested helper; a
   later append re-enters through `onChange(of: lines.count)`.

5. **Reported, not fixed — the "waiting" line is invisible on the common path.**
   `showReady(toInstallAndRelaunch:)` calls `dismissProgress()` before asking, so
   by the time Sparkle installs and reaches the postpone hook the panel is gone;
   `showInstallingUpdate` appends to that same off-screen log and falls back to
   the buttonless `NSAlert`. The line is visible only when the install runs
   without the ready prompt (automatic installs — `project.yml` sets
   `SUAutomaticallyUpdate: true`) or when the released relaunch keeps a panel up.
   So commit 6828744's claim ("a deferred restart no longer looks like a dead
   button") holds for automatic installs and not for a manual one. Fixing it
   means re-presenting the panel inside `showRelaunchPostponed` *and* deciding
   what cancel means at install stage (Sparkle's download cancellation is already
   spent by then, so today's cancel button would be inert) — a product decision,
   not a repair. Left to the PM/QC round.

6. **Reported, cosmetic — streamed engine lines can land after a phase marker.**
   `ExtensionUpdater.rebuild`'s `onLine` hands each line to the main actor with
   `Task { @MainActor in log.append(line) }`, one task per line. The awaiting
   `rebuild` body resumes on the main actor too, so its trailing markers
   (`… updated to …`, `… failed …`) can be appended before the last few engine
   lines that were enqueued ahead of them. Order within the log sheet is
   therefore roughly, not strictly, the engine's. Batching the hop (one task per
   buffer) or appending through an ordered queue would fix it; neither is worth
   the churn for a cosmetic line order in a debug sheet.

7. **Reported, intentional trade-off — a healthy foreign row loses its spoken
   status.** Hiding the mark also removes the row's `.help`/`.accessibilityLabel`
   carrying the status text, so VoiceOver reports only the origin pill for a
   healthy App Store or third-party app. The origin pill still says what the app
   is, and the rule as written is defensible; noting it so the accessibility
   angle is a decision rather than an oversight.

## Verified as not broken

- `ExtensionOrigin.showsHealthMark` / `signedByThisApp` at every call site:
  `SettingsView` guards on `installed`, `UserModeView` does not need to because
  `.ok` already implies an installed app; own and converted rows are unchanged
  for all eight health cases; a *problem* on a foreign app still shows (`.ok` is
  the only hidden value); `.native` health still shows Safari's mark.
- The Settings log sheet does update as lines stream. `storeChecker` is an
  unobserved `let`, which looks like a frozen snapshot, but
  `ExtensionUpdater.forHistory` returns the view model's own updater and
  `ConverterViewModel` forwards that object's `objectWillChange` into `vm`, which
  `SettingsView` does observe.
- `ConversionLog.onPublish` mutating `@Published logLines` is main-actor only:
  every `append` inside `ExtensionUpdater` runs on its `@MainActor` methods, and
  the engine's off-main `onLine` hops before appending.
- One attempt per record: the sweep is sequential (`for rec in due { await
  update(rec) }`), so `beginAttempt()` cannot clear another record's lines
  mid-flight, and `attemptLines` excludes the marker by index rather than by
  searching text.
- Reduce Motion: `TerminalLogView` renders every buffered line and rests the
  cursor solid; `TerminalLogPanel` adds no motion of its own.
- Sparkle's postpone contract: idle still returns `false` immediately,
  `keepsWaiting` is untouched, and `UpdaterRelaunchWaitTests` stays green.
- Clean-room: no competitor names, identifiers or paths were added; the
  pre-existing `~/.viaduct` / `com.viaduct.` interop is untouched.

## TESTS

New: `Tests/UpdateTerminalLogTests.swift` (9) and one case in
`Tests/TerminalRevealTests.swift` (1).

- The progress line names the percent in both modes and contains no brace
  placeholder — fails on the pre-fix tables.
- `setProgress` writes the percent into the rendered line, rewrites only when the
  percent changes, and `displayLines` puts it after the buffered lines.
- `append` trims to 400 keeping the tail; `finish` appends the last line, stops
  the run and drops the progress line; `reset` starts clean so a repeated percent
  is not swallowed.
- The deferred-install and waiting keys exist in both copy tables, and no
  checked-in copy table uses a `{n}` placeholder anywhere.
- `TerminalReveal.owesLines` is false once caught up, including a clamped count.

Gate, on a clean tree at HEAD:

```text
bash scripts/test.sh          -> all green (exit 0), 972 tests, 0 failures
swift test --package-path Engine -> 316 tests, 3 skipped, 0 failures (exit 0)
python3 -I scripts/gen-copy.py --check -> ok (550 keys)
xcodegen generate && git status --porcelain -> empty
```

## OBJECTIONS

- The feature claim in 6828744 is only half delivered (finding 5). If the PM
  wants the deferred restart to speak on a manual install too, it needs a product
  decision on the install-stage cancel button, not a patch.
- Headless-unverifiable here, for the manual gate: the terminal panel's actual
  rendering (monospaced colouring, blinking cursor, reveal pacing), the
  `NSPanel` sheet sizing against `TerminalLogPanel`'s fixed 560 pt width, the
  traffic-light behaviour of a sheet versus a floated panel, and a real Sparkle
  download/install/postpone cycle against the live feed.
- No version bump, no `CHANGELOG` edit and no `scripts/release.sh` change, per the
  brief. Nothing was pushed; the two fix commits sit on `main` locally.

Status: DONE_WITH_CONCERNS
Verdict: SHIP
