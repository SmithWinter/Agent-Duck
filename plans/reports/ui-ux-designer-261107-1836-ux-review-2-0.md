# Vibeduck 2.0.0 UX review (read-only)

Date: 2026-11-07 18:36 (Asia/Saigon). Scope: the uncommitted 2.0.0 redesign working tree, measured against `plans/261106-2105-v170-ui-ux-redesign/` (plan, implementation, design-system, ia, copy, mockups, review).
Method: I read the source and the design documents, opened the mockup PNGs, and ran scripted checks on the four generated copy tables and on `String(localized:)` coverage. No project files were changed. I could not compile or launch the app because the shell kept failing ("no active turn"), so runtime claims are inferred from code and marked where they still need a live check.

Severity scale: **Critical** (the core flow breaks), **High** (a common user gets stuck or an accessibility requirement fails), **Medium** (friction or a gap against the spec), **Low** (polish).

---

## 0. Top findings, ranked

| # | Sev | Finding | Where |
|---|-----|---------|-------|
| 1 | Critical | **A single conversion never reaches "Delivered" while the window is visible.** `finishUserPhase` sets `.finishing` and waits for `completeFinishing()`. Its only caller was the old orbit animation (`ConvertAnimations.swift`, now deleted). The only remaining caller fires when `NSApp.isHidden` during a store-page poll. The card stays on "all steps done", Cancel is disabled, the card tap and drops are rejected, the chime never plays, and the converted app's "enable in Safari" window never opens. | `ConverterViewModel.swift:709-739`, `App.swift:273-279`, `UserModeView.swift:192,298-303,422`, `PhaseStepper.swift:21-24` |
| 2 | High | **In a batch, the ad-hoc signing alert is likely hidden behind the queue sheet.** The alert is attached to the window root. The queue sheet is presented from the same root and cannot be dismissed while running. AppKit queues a second window-modal sheet, so the row says "Answer the signing question in the Vibeduck window" while no question can be shown. The only way out is Cancel Batch. (Needs a runtime check.) | `App.swift:123-147`, `App.swift:524-527`, `ConversionQueue.swift:179-182`, `Copy.strings:174` |
| 3 | High | **"Try Again" does not retry.** It calls `resetUserFlow()`, which clears the picked file, so the user has to find and pick it again. | `UserModeView.swift:276-281`, `ConverterViewModel.swift:577-593` |
| 4 | High | **The delivered screen tells the user to "Open Safari Settings" but has no button for it.** The primary button is "Open extension", which launches the host app. The design's CTA is "Open Safari Settings" plus a health pill. The batch sheet already has the right action (`SFSafariApplication.showPreferencesForExtension`). | `MainCards.swift:96-168`, `UserModeView.swift:252-268`, `Copy.strings:64-65`, `ConversionQueue.swift:263-277`, mockup `main-delivered-std-en.png` |
| 5 | High | **⌘Q and Dock → Quit do not quit.** The app closes its windows and stays in the menu bar, and there is no setting to change this. Only the menu-bar "Quit" really quits. This breaks a core macOS convention. The IA's "Keep running in the menu bar" toggle was never built. | `App.swift:33-45`, `App.swift:175-179`, `SettingsView.swift:206-223`, IA §2 Tab 1, mockup `settings-general-std-en.png` |
| 6 | High | **Every Settings switch has no name and no keyboard access.** `GlassToggleStyle` toggles via `onTapGesture`, so Space and Full Keyboard Access cannot operate it and clicking the row title does nothing. Every call site passes `EmptyView()` plus `.labelsHidden()`, so VoiceOver reads an unnamed switch. This covers auto-update, Agent mode, weekly store updates, debug builds, signature warnings and panel query. | `Theme.swift:318-351`, `SettingsView.swift:261-267,298-303,386-391`, `AdvancedSettingsPage.swift:134-139,148-152,162-167` |
| 7 | High | **Status text fails WCAG AA in light mode.** Measured contrast on white: accentYellow `#D4A017` ≈ 2.4:1, accentGreen `#1A9D5A` ≈ 3.5:1, accentRed `#E5484D` ≈ 3.9:1, ash `#9A9AA0` ≈ 2.8:1. These colours are used for 12 pt text in the pills, the ad-hoc warning, "needs engine", "update failed" and the queue statuses, and the 15% tinted pill backgrounds lower the contrast further. | `Theme.swift:42,46-48`, `Components.swift:41-46`, `HealthBanner.swift:124-135`, `MainCards.swift:145-147`, `ConversionQueueView.swift:96,118,137,145,150`, `AdvancedSettingsPage.swift:242`, `SettingsView.swift:483` |
| 8 | High | **Users without an Apple ID (ad-hoc builds) hit a dead end.** The copy says to turn on "Allow Unsigned Extensions in the Develop menu", which needs Safari's "Show features for web developers" first. Neither step has a button or how-to, and Safari forgets the setting on every quit. Users on Vietnamese macOS see the Safari menus as "Phát triển" and "Tiện ích mở rộng", but the copy names them in English. | `Copy.strings:62`, `vi Copy.strings:62,326-328`, `MainCards.swift:144-150` |
| 9 | Medium | **Health problems are only actionable inside Settings.** The main window's "N need attention" chip cannot be clicked, and the main window has no banner. | `UserModeView.swift:524-546` |
| 10 | Medium | **Dropping a file that is not an extension gives a blank card with Convert enabled.** `handleDrop` accepts any file URL, and `ReadyCard` renders nothing when `extInfo` is nil. A dragged Chrome Web Store link (a web URL) is ignored without any message. | `UserModeView.swift:58,421-440`, `MainCards.swift:59-91` |

---

## 1. Design vs implementation gaps

| Sev | Gap | Evidence |
|-----|-----|----------|
| High | The Delivered state lacks the "Open Safari Settings" CTA and the health pill (see #4). | `UserModeView.swift:252-268` |
| High | General has no "Menu Bar: keep running" toggle (see #5). | `SettingsView.swift:206-223` vs IA §2 |
| Medium | The main window is a two-column dashboard (760 × 600 minimum) with a header bar, a gear button and a status bar. The mockups and IA show a centred single column at 540 × 600 minimum with Recent below. The deviation may be intentional, but the mockups were not updated, so screenshot comparison per phase is impossible. | `UserModeView.swift:36-50`, IA §1, `main-idle-std-en.png` |
| Medium | Language switching needs a relaunch, while IA §6.3 asks for a live switch. Agent mode does switch live, so the two settings behave inconsistently. | `Copy.swift:16-23`, `SettingsView.swift:240-252` |
| Medium | Extension row actions lack "Details…" and "Check Store Update" (IA §2 Tab 2, IA §7.1). The dossier opens only by single-clicking the name area, which users are unlikely to find. | `SettingsView.swift:465-490,520-544` |
| Medium | The converting state has no live elapsed timer (IA §3), and the main window never shows the "this is the slow part, a minute or two" reassurance, which exists only in the store-page snapshot copy. | `PhaseStepper.swift:5-91`, `Copy.strings:141` |
| Low | The Standard drop glyph is `shippingbox.fill`. The spec gives Standard a puzzle piece and reserves the crate for Agent mode. | `DropGlyph.swift:26`, design-system §7 |
| Low | The Agent-mode sidebar accent line and badge (design-system §6.2) are not built. | `SettingsView.swift:144-155` |
| Low | Standard mode reserves an empty 26 pt route row, which wastes vertical space. | `AgentChrome.swift:33-52`, `UserModeView.swift:124` |
| Info | The reveal is now a duck run of about 4.5 s (stamp at 2.91 s plus a 1.6 s hold). The spec says a 600 ms compound animation, and the greeting copy differs from the design's "Welcome back to HQ, boss". implementation.md documents the suit-up, so this is a doc refresh, not a bug. | `AgentModeCoordinator.swift:17-24`, `Copy.strings:180-183` |
| Info | The design documents disagree with each other. plan.md says "hidden skin unlocked by a secret gesture", while ia/review say "always-visible toggle". Every mockup draws the fedora duck in Standard mode, which contradicts ia §5.3. design-system §5.5 names the wrong defaults key (`com.apple.sound.beep.feedback`); the code correctly uses `com.apple.sound.uiaudio.enabled`. | `plan.md:6`, `ia.md:227`, `design-system.md` §5.5, `SoundCue.swift:44-49` |
| Low | A fourth and fifth sound (`error`, `suit-down`) exist beyond the approved three-sound set. | `SoundCue.swift:4-10`, `MainCards.swift:196` |

## 2. User-flow friction

**First run**
- Medium: In setup, the Apple account step is titled "Apple Developer Certificate", which reads as the paid programme. Its description says "sign in", its mono path says "Manage Certificates → +", and the step completes only when a team certificate exists. Signing in and creating the certificate are two separate actions, but the row presents them as one. While Xcode is not ready, the primary button is disabled with no reason given. `Copy.strings:288,293-294`, `SetupView.swift:145-153,243-249`, `SetupFlow.swift:140-141`.
- Medium: Choosing "Later" on the account step never explains what you give up (Safari switches the extension off on every quit). The user first learns this from the pre-convert alert. `SetupView.swift:184-191`.
- Low: The Xcode gate plays the error sound and shakes the card. That is an expected setup step, not a failure. `MainCards.swift:194-197`, `UserModeView.swift:66-68`.

**Convert**
- Critical: Stuck at finishing (#1). High: "Try Again" (#3). High: no Safari enable step on Delivered (#4).
- Medium: The failure card says "Copy log to inspect". A non-technical user has no next step: no "Show details", no "Report a problem", and no mapping from raw CLI `✗` lines to plain language (the summary is the raw line, capped at four lines). `Copy.strings:75`, `MainCards.swift:186-217`, `ConverterViewModel.swift:716-722`.
- Medium: The phase labels promise "Signing with Apple Development certificate…" even on ad-hoc runs, and the labels are shifted against the CLI phases (packaging is shown as "Building Xcode project", building as "Signing"). `PhaseStepper.swift:10-17`, `ConvertPhase.swift:10`.
- Low: Cancel clears the selection as well, so the user has to pick the file again. `UserModeView.swift:298`.
- Low: The drag-hover highlight and 1.02 scale still show during converting, even though the drop is rejected. `UserModeView.swift:58,174-183,422`.
- Low: The main CTA has no `.keyboardShortcut(.defaultAction)`, so Return does not convert. `UserModeView.swift:237-242`.

**Batch and import**
- High: Signing alert behind the sheet (#2).
- Medium: The queue sheet blocks the window for the whole batch, there is no "Retry failed", and failed rows show only "Conversion failed." with no log access. `App.swift:524-527`, `ConversionQueueView.swift:147-153,163-185`.
- Low: The main button reads "Import from Chrome…" but the sheet scans six browsers. `Copy.strings:78`.

**Health, certificate, re-sign**
- Medium: The non-actionable chip (#9). The certificate notice shows both a banner and a modal sheet on every Settings open once the 1-day snooze expires. `SettingsView.swift:107-119,138-141,572-585`.
- Medium: Jargon is shown to every user: "Safari Unregistered", "Ad-Hoc Signature", "Lost sandbox entitlement", "Team ABC123", "Engine 1.x", "Safari PlugInKit", and a hint that mentions "Viaduct OpenGUI". `Copy.strings:228,243,247,250,95-98`, `MainDashboard.swift:44-70`, `ExtensionDetailSheet.swift:43-48`.
- Low-Med: The Welcome copy promises the app "auto-repairs sandbox flaws". Repair is a manual Fix All. `Copy.strings:9`, vi `:9`.

**Uninstall and updates**
- Low: Turning on "weekly store updates" silently registers a login item. The row has no caption saying so. `SettingsView.swift:385-391`, `ConverterViewModel.swift:276-288`.
- Low: App updates are only reachable from Settings and the menu bar, not from the application menu. `App.swift:157-170`.

## 3. Native macOS conformance

| Sev | Issue | Where |
|-----|-------|-------|
| High | ⌘Q is hijacked and the menu-bar item cannot be turned off (#5). | `App.swift:33-45,175-179` |
| Medium | The main menu has no "Convert Extension… ⌘O". The menu-bar extra's ⌘O, ⌘, and ⌘Q only work while that menu is open, and File holds only Import (⇧⌘I). | `ChromeImportView.swift:27-37`, `App.swift:415-460` |
| Medium | Icon-only toolbar and row controls have no labels: the back/forward chevrons, the reinstall button (it has a tooltip only) and the row "⋯" menu. The ⋯ hit target is about 16 pt. | `SettingsView.swift:100-103,375-380,536-543` |
| Low | Help is replaced by "Welcome Tour" only, with no troubleshooting or help link. | `App.swift:167-169` |
| Low | Custom `raycast*` button styles replace native bezel buttons, so the default-button highlight is lost except where a shortcut is set. | `Theme.swift:228-284` |
| OK | Light and dark tokens adapt correctly. The Settings minimum size (680 × 520) matches IA. ⌘, is wired. Dates use the app language with the Mac's region. Language relaunch is safe. | `Theme.swift:17-48`, `SettingsWindowController.swift:37`, `AppLanguage.swift:70-98` |

## 4. Accessibility

- High: Unnamed custom toggles that keyboard users cannot reach (#6).
- High: Light-mode status contrast (#7).
- Medium: Several controls are tap-only with no button trait or keyboard path: the drop card, the Recent rows (the only way to open the dossier from the main window) and the Settings extension identity. `UserModeView.swift:190-195,595-600`, `SettingsView.swift:487-489`.
- Medium: Nothing is announced to VoiceOver for phase changes, completion, failure or batch progress (no `AccessibilityNotification.Announcement` or `NSAccessibility.post`). `PhaseStepper.swift`, `MainCards.swift`, `ConversionQueueView.swift`.
- Low: Reduce Motion gaps. The setup springs are not gated (`SetupView.swift:39-42`). The `bounceSymbol` and `pulseSymbol` helpers ignore the setting (`MainMotion.swift:10-26`). The legacy button press scale is not gated (`Theme.swift:247,267`). Everything else is gated properly.
- Low: The transformation overlay takes clicks, has no Esc, and is not announced. `TransformationOverlay.swift:56-58`, `AgentModeCoordinator.swift:146-161`.
- Low: Every font is a fixed point size, so the app does not respond to the macOS text-size setting. `Theme.swift:84-93`.
- OK: Status is not shown by colour alone. Rows pair the colour with a distinct glyph (check, triangle, cross) plus a tooltip and label. The menu-bar red dot has a text header in the menu. `UserModeView.swift:584-591,627-633`.

## 5. Localization

- OK: All four tables have the same 333 keys, and placeholders match across languages and modes. `gen-copy.py` enforces both, and there are no raw-literal `Text` or `Button` strings. A 16-string spot check of legacy `String(localized:)` messages found every one in `vi.lproj/Localizable.strings`.
- Medium: The Vietnamese instructions name Safari UI by its English labels (Develop, Extensions, Allow Unsigned Extensions), not by Apple's Vietnamese labels. One string says "Thêm vào Safari" while the real button and every other string say "Add to Safari". `vi Copy.strings:62,253,324-328`.
- Low: `T()` called inside view bodies does not re-render when the mode changes. This affects the setup action titles and pills, the main gear help text, the signing alert and the File-menu command. `SetupView.swift:146,168,175,225-241`, `UserModeView.swift:112-113`, `App.swift:123-146,162,168`, `ChromeImportView.swift:32`.
- Low: There are overflow risks at the 760 pt minimum width. "Chuyển đổi extension khác" in the half-width button is about 205 pt in a ~200 pt slot. The Agent-VI converting pill "Đang tuồn thùng hàng qua biên giới…" (fixedSize) squeezes the extension name. `UserModeView.swift:253-268`, `PhaseStepper.swift:36-42`.
- Low: The EN plural reads "1 need attention", and button capitalization is mixed ("Open extension", "Check again" next to "Convert Another"). `Copy.strings:87,64,115`.
- Low: In Agent mode the status bar hides real problems: "Warehouse locked" stands for "Xcode needs attention" and "Badge %@" for the team. The design rule is never to compromise clarity on errors. `CopyAgent.strings:95-100`.
- Low: The reveal always says "Good morning", whatever the time. `Copy.strings:180`.

## 6. Motion and sound

- OK: No `repeatForever` loops. The menu-bar `TimelineView` runs only while a conversion runs and honours Reduce Motion (`App.swift:369-373`). The queue gear repeats only while busy, the drop glyph bobs twice and stops (`DropGlyph.swift:38-41`), and the banner pulses three times.
- Low: Each `DuckMark` runs a blink task every 6 s for as long as it exists, including in minimized or occluded windows. The spec says to stop when hidden. The cost is small. `DuckMark.swift:214-216,294-303`.
- OK: The sound gate reads `com.apple.systemsound/com.apple.sound.uiaudio.enabled` ("Play user interface sound effects"), which is correct and better than the spec's key. Sounds load lazily off the main thread. `SoundCue.swift:23-49`.
- Low: The error cue replays every time a failed card is re-created (for example when the window reopens), and it also plays on the expected Xcode gate. `MainCards.swift:194-197`.

## 7. Ideas for 2.0 and 2.x (ranked by impact against effort)

1. **Paste or drop a Chrome Web Store link or ID** in the main window. It would reuse `downloadAndConvert` (`App.swift:302-339`). High impact, low effort, and it removes the dependency on the Safari store button.
2. **Show each extension's "On in Safari" state** using `SFSafariExtensionManager.getStateOfSafariExtension`, with a one-click "Turn on in Safari" deep link on Delivered, in the library and in notifications. High impact, low-to-medium effort. It fixes the biggest silent drop-off.
3. **Turn the Recent panel into a library**: search, sort, Safari state, update-available badge, multi-select Re-sign or Remove, keyboard navigation, and Details on Return. High impact, medium effort.
4. **Make extension updates visible**: an "Updates (3) · Update all" control, version diff, a notification after an update, and the login-item side effect stated plainly. High impact, medium effort.
5. **An ad-hoc helper** for people with no Apple ID: guided steps or a Safari Develop-menu check, a reminder after Safari relaunches, and the Vietnamese Safari labels. High impact for that group, medium effort.
6. **A non-blocking batch**: an inline or menu-bar progress view, "Retry failed", a log for each item, and the signing question asked before the batch starts. Medium impact, medium effort.
7. **Completion notifications** when the window is hidden or for store-page installs, with an "Enable in Safari" action. Medium impact, low effort.
8. **"Report a problem"**: a redacted bundle of the log and system info, plus a table that maps raw errors to plain-language causes and fixes. Medium impact, low-to-medium effort.
9. **Per-extension actions in the menu bar** ("Converted Extensions" items become submenus: Enable in Safari, Re-sign, Reveal, Remove). Today they are inert text (`App.swift:428-443`). Low-to-medium impact, low effort.
10. **A "What's new in 2.0" moment** for upgraders that introduces Agent mode and the new Settings. Today `IntroWindow.introducedIn = "1.6.0"`, so no existing user sees anything (`IntroView.swift:147,156-163`). Low-to-medium impact, low effort.

---

## Unresolved questions
1. Is the two-column 760 pt main window an accepted deviation? If so, the mockups need re-rendering before the per-phase screenshot check in implementation.md can be done.
2. Should ⌘Q really quit, with the menu-bar presence becoming the IA's opt-in toggle? This changes the background timers' guarantees (store updates, health scans).
3. Is the ~4.5 s reveal approved over the spec's 600 ms? Should the overlay play only the first time the toggle is switched on?
4. Findings #1 and #2 need a runtime check on a Dev build. I could not compile or launch because the shell kept failing in this session, and the earlier phase reports (`haiku-261106-2155-p1-main.md`) say the same thing about the uncompiled code.
