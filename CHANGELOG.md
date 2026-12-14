# What's New

What changed in each version of Agent Duck, newest first.

## 3.0.20 — 2026-12-14

### Added
- **Agent Duck walks the whole app** (`940f5233`, `ff8ff29e`, `6b024bde`, `f98c9920`, `8e7c27fa`): the mascot now plays every surface from one shared stage. The drop card's duck greets you once, leans in with a glow while a file hovers, and shoulders the crate when it lands; a 28 pt duck escorts the conversion along a track strip above the loader, past a green check for each finished leg; the delivered card lands with a confetti burst and a version stamp; a failed run tips the duck's hat; the batch queue header keeps a station-keeper duck whose pose follows the run, with a still 18 pt duck on the row in play; the welcome tour opens with a 0.95 s walk-on, and the first-run checklist and the setup header each get a guide duck; the update check alert carries a calm 36 pt passenger, a still pose for each result — found, up to date, or failed. Reduce Motion holds every duck still with a 150 ms cross-fade, and a hidden window pauses the loops entirely.

## 3.0.19-beta — 2026-12-14

### Fixed
- **The update window now shows Agent Duck gearing up** (`e20d3ec2`, `f6f31825`): the old terminal panel is gone — while an update downloads, unpacks and installs, Agent Duck receives its new gear on stage: the crate opens as the download lands, the equipment clips on as the package unpacks, the hat and visor settle when the install runs, and a READY stamp lands when it is done. Reduce Motion keeps the stage still and cross-fades the phases.
- **The certificate warning explains the App Store detour** (`c2eca23c`): on a Mac without the full Xcode, the renewal dialog and its banner say that Renew opens the Xcode page on the App Store, so the detour is announced before you take it.
- **A failed conversion says where it stopped and why** (`8632e2b0`, `e74668d3`): the failure card shows the phase the run stopped at and the process exit code, a closed-by-default "Technical details" section keeps the engine's stderr within reach, the log excerpt carries a sticky error header with its own copy button, and every stderr line is marked so engine errors stand apart from ordinary output.
- **An extension can no longer point its icon outside its own folder** (`010722f5`): the engine resolves icon paths through the one gate that flattens `..` before anything is read, so a stray manifest can't copy a picture from elsewhere on the disk into the installed app.
- **A script hiding a syntax error behind a NUL byte no longer passes the check** (`5642042c`): the post-conversion parse check reads the whole source and rejects one containing a NUL, instead of vouching for the part in front of it.
- **The store page no longer repaints in a loop while a conversion runs** (`a60c8aff`): the progress card rewrites its text only when the text actually changed, so the page's own watchers stop firing on our repaints.
- **A failed send no longer throws away what you typed** (`ca82ec81`, `8d72fa83`, `1122955e`): the report saved to disk now carries your title, your description and the stats block — the same fields the upload would have carried — from the form and from the failure card alike, and the saved path sits on its own selectable line that VoiceOver reads out.
- **The certificate's Renew button goes somewhere on every Mac** (`f6c8485b`, `5f6b1a43`): on a Mac without the full Xcode it opens the App Store page instead of doing nothing, and the label names the purpose.
- **"Convert Again" no longer lights up while a conversion is already running** (`fcbfaead`): the menu item dims the way the same action in Settings and in the dossier always did.
- **The first-run briefing no longer covers the import sheet you just opened** (`a96d2e77`): it waits for the sheet to close before taking the stage.
- **A store download that stalls no longer holds the app busy for days** (`818b8b91`): the download runs on a bounded, cancellable session and the stop button reaches it, so a hung request ends in minutes instead of a week.
- **A local write failure no longer postpones the next update check by a week** (`818b8b91`): it reports itself as its own failure instead of masquerading as an unreachable store, and the schedule stays honest.

### Changed
- **The app answers to `com.smithwinter.agentduck`** (`b57f1bfc`): the app, its Safari extension and its widget carry the new identifier, and so does everything that names them by id.
- **New conversions are stamped `com.agentduck.<extension>`** (`c12abe0a`): the app a conversion installs carries the new prefix. Extensions you converted earlier keep the identifier they were installed with, and the list still recognises them as yours.
- **Your settings come over on the first launch** (`d90cddca`): the preferences filed under the previous identifier are copied into the new one once, so the app opens with your settings instead of fresh defaults. A change you make afterwards stays yours.
- **Safari may list the extension as off after this update**: with the identifier changed, Safari treats the app's extension as newly installed. Turn it back on in Safari's extensions settings; content the extension kept may need setting up again.

## 3.0.16 — 2026-12-14

### Fixed
- **A retry that clears the trash warning says so** (`fe3e4554`): when the retry moves every stuck app to the Trash, VoiceOver now confirms it instead of the banner vanishing in silence — the success matches the failure path, which already speaks.
- **The origin chip and the health pill clear AA on their own ground** (`55d82f50`): the App Store chip and the health pill now paint an opaque surface under their tint, so their words clear AA contrast on glass in the dark mode instead of sitting at 4.35:1.
- **Reinstalling an extension closes its own undo window** (`ebb3d52a`): converting the same extension again inside the undo window used to leave the countdown toast floating over a list that no longer needed it. The fresh install now ends the removal itself and takes the panel down — nothing to undo, nothing announced.
- **A volume going away no longer resurrects a removal** (`ebb3d52a`): an app on an unmounted volume was treated as gone from disk, so its trash marker was dropped and the returning volume adopted the app back like a new record — undoing a removal the user had asked for. The prune now uses the same volume guard the health checks use.
- **A dead mount point no longer reads as a missing app** (`ebb3d52a`): a leftover empty `/Volumes` folder counted as "volume present", and a record on it was reported removed. An empty mount point is now treated as absent, so the record keeps its honest state.
- **The main window's dossier stops showing a stale record** (`7fc8ade3`): the sheet looked up its record once, at click time, so a sheet left open across a rebuild kept the old name and version. It now reads the live record by id, the way Settings always did.
- **The empty list stops flashing a sentence while it loads** (`7fc8ade3`, `e89a90f5`): the first-run checklist no longer blinks in and out before the native hosts finish scanning, and the sentence under an empty list waits for the scan before blaming a filter group.
- **An empty list during an undo window says what happened** (`7fc8ade3`, `a151d824`): removing the last extension used to drop the panel into first-run copy — or, worse, "No extension in this group." — while the undo toast was still up. It now says the extension was removed and can still be undone.

## 3.0.15 — 2026-12-14

### Fixed
- **Removing a converted app moves it to the Trash** (`c1ff40d5`): "Remove" hands the installed app to the same Trash path an archived source takes, instead of deleting the folder outright — and a failed move or a missing install path is reported instead of leaving the app on disk with the record already gone.
- **The undo panel announces itself, and the undo speaks only what really came back** (`0992c932`): VoiceOver reads the removal panel when it appears, and the undo result names the restore that actually happened, not the snapshot the panel was built with.
- **A failed removal keeps its apps on disk and offers a retry that reports the stragglers** (`4d7b6225`, `349edd15`): apps a failed removal leaves installed stay on disk and on the list, with a banner and a notification naming them; the retry pulses when it fails again and speaks the apps still stuck.
- **A removal never trashes a freshly reinstalled app** (`b57091cb`): converting the same extension again inside the undo window puts a new app back at the same path; the removal's commit now leaves a path a living record owns alone, so the new row keeps its app instead of reading as removed seconds after the conversion reported success.
- **Undo no longer lists one app twice** (`69bf4e5f`): undoing a removal after the extension was converted again would bring the old record back beside the new one — two rows for one app. The undo now ends the removal quietly when a living record already owns the app, and the panel announces nothing it did not restore.
- **A filter that matched nothing names the group** (`22d87088`): emptying the list with an origin chip no longer claims "Nothing needs attention." — both windows now say no extension is in that group, and a whitespace query no longer counts as a search.
- **Recovery keeps one record per app** (`4d123714`): a record for a removal no longer adopts an app that is still installed, and two records for the same app no longer overwrite each other.
- **A removal finding the disk contradicts is dropped** (`d4b24388`): health no longer reports an extension as removed when the disk contradicts the record — the finding goes instead of arguing with the machine.
- **A filtered list is not an empty list** (`191e8b46`): Settings no longer says nothing was ever converted when a search or a filter matched nothing — only a history that is truly empty reads as the first-run message, and a filter that emptied the list names the reason.
- **Five component pairs clear AA contrast on opaque grounds** (`22461c32`): status and tag pills paint an opaque surface under their accent tint instead of tinting the glass beneath, the step badge's number uses the word token with its ring, the unselected page dot clears the 3:1 threshold, and the transformation overlay's scrim deepens so white words clear AA at full and 85% strength.

### Added
- **The welcome window is a four-page tour** (`be65fa8c`, `4c62f123`, `73293d87`): the intro walks the why and the how in four pages, the mark stays centered with the page in the tour stage, and the usage guide window explains itself the same way.
- **A first-run checklist on the empty panel** (`55f341b1`): the empty main panel carries a checklist that walks the first conversion instead of bare copy.
- **Extensions deleted by hand are detected and reported** (`6acc408d`): health notices an extension removed outside the app and reports it, instead of reading from a list the disk no longer supports.
- **A removed record offers converting again and removing** (`d66fdf5e`): when the app is gone from disk, the detail sheet offers the pair its note always promised — rebuild from the archived source or drop the record — and the row menu offers the rebuild in place of re-signing and revealing.

## 3.0.14-beta — 2026-12-09

### Fixed
- **The converted app carries its own name everywhere** (`fe65d37`, `f850000`): the welcome page now says the extension's name in every line — including the lines the page's own script rewrites once Safari answers — and the menu bar and window title follow, so a converted app stops introducing itself as "HostTemplate".
- **Setup calls a template with two appexes broken before the first conversion** (`9fee255`): the readiness check now demands exactly one appex, the same guard the engine applies, instead of reporting ready and letting the first run die with ENGINE_MISSING.
- **The welcome page wears the extension's own icon** (`0119126`): the page shows Icon.png, and the template route fills it with the extension's icon the way the xcodebuild route always did — the assembled app no longer answers the door in the packager's placeholder.
- **A bad icon no longer fails the conversion** (`9d2cbf2`): when the icon cannot be built, the app is assembled with the system's generic icon and the run carries a warning naming the file and the tool's own error line, instead of failing with BUILD_FAILED and advice about Xcode settings — which a bad icon has nothing to do with.
- **An install proves its registration before it reports success** (`166db38`): `pluginkit -a` only queues an add, so exit 0 proved nothing and a conversion could report success while Safari had no record of the appex. The install now reads the appex back from the daemon until it lists the installed copy — rehanding the add once mid-window — and fails with INSTALL_FAILED naming the appex if the window passes without proof.
- **The Fix button proves a fresh record before it reports success** (`49d805f`, `23fe2c1`): a fix refreshes Launch Services first, adds every appex, then counts only a record whose UUID it did not see before the add — a re-sign swaps the bundle in place, so the stale record still answering the read-back no longer vouches for the new signature. A failure names the extension.
- **Parallel runs keep their own evidence** (`f0afdfa`): a batch with parallel jobs used to start several conversions in the same second and overwrite each other's CONVERSION_REPORT.json — the file a row pointed at could describe a different extension. Each run's report folder now carries a short id beside the timestamp.
- **A manifest that parses says what is actually wrong** (`4d9cb57`): "manifest.json has no version" instead of "manifest.json is not valid JSON" for a file that reads fine but is missing or mistyping a field.
- **A damaged host template is called a damaged install** (`5b33119`): a template that lost its Info.plist or its appex reports the reinstall fix, not the xcodebuild route's "retry" — its detail always said "reinstall the app", and the code now agrees.
- **A module using `import.meta` is no longer called broken** (`bffed46`): the parse check used to reject such files wholesale; SFDC Police 1.1.20's salesforce-urls module is the case that stopped blocking conversions.
- **The progress copy names the phases the template route actually runs** (`948e83b`): no quoting a phase title that no longer exists.
- **A Vietnamese hint no longer names another converter** (`9e2d7a6`): the string is gone from the localization tables.
- **A menu-bar "Check for Updates" with every window closed now completes** (`54fe1e5`): the checking scene floats as a small panel instead of running modally, so the check itself starts the moment the scene appears — it used to wait for the scene to be answered first, and answering cancelled a check that had never begun, leaving the spinner with nothing behind it. Cancel (click or Esc) still stops the check, once, and the check's own result — found, up to date, or failed — takes the panel down.

### Changed
- **A conversion no longer waits on Xcode** (`9f2abaa`, `3d7efce`): the default packaging is the prebuilt host template — a run assembles without xcodebuild and signs ad-hoc when no certificate is present, and `--packaging xcode` keeps the old route as the fallback. The Xcode card keeps its one remaining job, minting an Apple Development certificate, opened from the signing alert's "Open Xcode" button; a successful mint clears the card instead of resuming a conversion that was never waiting on it.
- **Setup checks the parts a conversion actually needs** (`24fb5c3`, `5c60f3c`): the checklist is convert readiness first — the engine binary, the host template's layout and version stamp, a valid codesign — then disk access when a Chromium browser is installed, the store button, and paid signing as the one optional step last. A broken install names the component that is wrong, with a reinstall link and "Later" always available, instead of surfacing at the first conversion.

## 3.0.13-beta — 2026-12-09

### Fixed
- **The "Checking for Updates…" alert no longer outlives the check on the menu-bar path** (`3f29723`): with no window open (another app frontmost), the alert is claimed before it is presented and taken down by the check's own result, instead of stranding on screen behind the result alert — and a stray click on a finished check can no longer cancel it.
- **Skipping or deferring an update clears the menu's "new version ready" mark** (`08b050c`): a skipped release is never offered again, so the dot and the update entry stop promising it until some later check finds nothing.
- **The status pills pass WCAG AA in Light mode on every macOS** (`d5ea581`, `1591703`, `ea822db`): the settings cards paint the solid ground the pills' contrast is pinned to, and the dossier header sits on a properly inset card — not glass that renders darker than the tests measure.
- **The disabled primary button reads as disabled, not as a blank pill** (`6fb6560`): the whole-button 40% fade (near-black on teal, ~1.3:1) is replaced by a neutral surface and an ash label.
- **Words on a teal tint read in the darker pair** (`b5ef114`, `3200594`): the selected origin chip, the agent-mode row and the setup's open step use `primaryText`, the pair the palette keeps for exactly that ground.
- **The feedback form and the dossier scroll their middle and keep their buttons reachable** (`381c016`, `3372309`): one scroll region each — the stats and full-report previews are clipped, not nested scrollers that swallow the wheel.
- **The terminal log's last lines always scroll into view** (`3d12001`): the cursor stays mounted after the run ends, so the final reveal has an anchor; the update-log sheet sits on the flat canvas like every other sheet (`0705021`), and the panel's edge is legible in Light mode (`7aadcb3`).
- **A delivered card pins its seal and title and lets only the tail scroll** (`9562eb7`): two scrollers never nest, and the confetti overlay never takes a click.
- **Reduce Motion keeps its cross-fades** (`bcd1b28`, `bfdfd44`): the menu-bar cross-fade and the setup welcome's 150 ms fade stay under Reduce Motion, dropping only scale and travel; every animation now reads one motion owner (`a16afd7`).

### Changed
- **One conversions list in the menu bar** (`1636aae`): the duplicated deliveries submenu is gone, the update entry is marked when a release is waiting, and a check no longer forces the main window open. Search fields wear the same glass capsule (`aa811d4`), settings rows got dividers and a labelled version row (`0eb1988`), and destructive buttons stretch to their caller's row (`80c90b9`).

## 3.0.12-beta — 2026-12-07

### Fixed
- **"Install and Relaunch" now reliably quits the app for the update** (`5d61fc7`, `0c20ba6`, `13ef780`): when the quit is declined, it is re-sent a bounded number of times (3, five seconds apart) and the update log says the install lands when the app quits, instead of the restart button going silent. The update's wait-for-idle and the quit guard now read the same busy flag (pending/running batches included), so Sparkle's quit no longer meets a surprise confirmation dialog mid-install.
- **A wedged bulk re-sign / fix-all can no longer block quitting or updating until restart** (`0c20ba6`): the busy claim is now released on every exit path (`defer`), not only the happy one.
- **App Store and native rows no longer show Safari's "Bản gốc" compass mark** (`f061207`, `fa05741`, `aea90b5`): foreign rows carry no mark unless something is actually broken, the native origin chip is text-only, and the dossier's Re-sign is decided by origin the moment the sheet opens — a foreign app gets the refusal note immediately instead of a button that fails on the developer's signature.
- **Settings extension rows keep one layout at any window width** (`85622a6`): pills stay right-aligned and long names truncate, instead of some rows wrapping their pills under the name. The Settings window now defaults to 820 pt with a 720 pt minimum.
- **A fresh conversion is now registered with PlugInKit on install** (`876dd56`): the engine previously ran only `lsregister`, which does not reliably add the appex to the database Safari reads, so a converted extension could sit with a red "Not registered in Safari" pill until Fix. The engine now runs `pluginkit -a` on every appex before `lsregister`, and a registration PlugInKit refuses fails the install instead of reporting success.

### Added
- **Setup can create the signing certificate itself** (`a9a2f9c`): on a Mac where Xcode has an Apple ID but no "Apple Development" certificate in the keychain yet — the state that used to convert ad-hoc and show "Not signed with an Apple account" — the Apple Account step's button now builds a throwaway probe project with automatic signing, which makes Xcode mint the certificate. The probe is written to a temp folder and deleted after the run; success is decided by the keychain, not the build's exit code, and a failure shows the build output next to the manual Xcode steps.

## 3.0.11-beta — 2026-12-07

### Fixed
- **Origin pills now line up in every list.** In Settings, record rows and native rows used different trailing layouts, so in a mixed group (e.g. App Store) the pills sat at different x positions. Both row kinds now share one trailing cluster — origin label, status pill, menu — so pills align; only rows with a problem (status pill shown) sit slightly left, which reads as a signal.
- The native-row tap target actually opens the Extensions pane (the deep link now resolves on current macOS).

### Added
- **Tap a native or App Store row to open System Settings → Extensions**, where that extension can be enabled or disabled — no more dead rows in the list.
- **The origin filter is now a row of count chips on wide windows** (counts follow your search; "All" shows the total), falling back to the menu on narrow windows.

### Changed
- **Smoother list motion.** Rows cascade in with a small capped stagger, the status mark swaps symbols with a replace transition and lands with a one-shot stamp, and native rows are fully clickable with their subtitle still spoken. Reduce Motion keeps plain fades throughout.

## 3.0.10-beta — 2026-12-07

### Fixed
- **Extensions imported from Chrome convert on any Mac.** Chrome-imported extensions arrive as unpacked folders, and the engine used to read only archive files, so on a machine using the Chrome import path every conversion failed with "cannot read the archive". The engine now accepts a folder as input and copies it safely: symlinks refused, the 20,000-entry / 500 MB limits enforced while the tree is walked (nothing is written before they pass), and every entry re-checked at read time so a swapped symlink, a FIFO, or a file that grew can no longer slip through.
- **An unreadable folder inside an import now says so.** It used to be mistaken for an empty folder and reported as "unsupported input"; it is now reported as unreadable/corrupt with the exact path.
- **Failure cards and the run log show the engine's own reason.** The engine's specific detail (which file, which limit) now reaches both the failure card and the copyable log, instead of every failure reading as one generic sentence.
- **The unreadable-input card no longer says "archive"** — the wording is input-neutral now that folders are first-class input.
- The retry path can no longer append a contract-only flag to an engine session that never spoke the contract.

## 3.0.9-beta — 2026-12-05

### Added
- **Batch celebration.** When every queued extension comes out done, the batch panel's header stamps in and a one-shot confetti burst plays over it — the same language the single-run delivered card already speaks. It fires once per batch and is skipped under Reduce Motion.
- **Spoken fix-all results name the failures.** The re-sign shortcut's intent now returns a dialog naming each failed extension with its error, instead of reporting only the fixed count.

### Fixed
- **Origin pills in the recent list are right-aligned again** — the pill no longer drifts left on rows with long extension names.
- **The update log panel's Cancel button works again.** Presenting the panel used to drop the download's cancellation closure, leaving a live-looking button wired to nothing; the cancellation now belongs to the download and ends with it (extraction, install, panel close, or session end).
- **The terminal log panel fits its content** instead of leaving dead margins around it.
- **A fully delivered batch no longer loses its closing title.** The celebration signal now lives on the queue and is handed to exactly one panel, so the burst actually plays and the header stamp is never left hidden.
- **The Vietnamese fix-all count renders in Vietnamese.** The table entry is keyed the way Swift looks it up (`%lld`, not `%d`), pinned by a parity test.
- CI: the engine script phase now runs under a scrubbed environment, fixing duplicate-output failures that previously showed only inside the xcresult; CI also compiles the engine package as its own visible step and uploads the test xcresult on failure.

### Changed
- Dead macOS 13/14 `#available` branches removed now that the deployment floor is macOS 15.0.

## 3.0.8-beta — 2026-12-05

### Added
- **Terminal-style update log.** The app-update install scene now renders as a terminal panel — one line per phase, a live "Downloaded N%" line, and a "waiting for background work…" line when the relaunch is postponed, so a deferred restart no longer looks like a dead button. Extension update runs stream the same way: phase markers plus engine output in a log sheet (the Log button in Settings while a check runs). Lines reveal a few at a time with a blinking cursor; Reduce Motion shows everything at once.

### Fixed
- **App Store and third-party extension rows no longer show the green "healthy" tick** — next to their origin pill the tick read as "this app converted it". Problems on foreign apps still show a mark, and VoiceOver still reads the row's status.
- Update-log repairs: the percent line rendered a literal `{0}`; a postponed relaunch that gave up no longer leaves the panel claiming it will relaunch; the cancel button ends with the download; closing the floated log panel no longer leaves the install scene without UI; the log's reveal animation stops once it has caught up.

## 3.0.7-beta — 2026-12-04

### Changed
- **Requires macOS 15 or newer.** The deployment target moved from 14.5 to 15.0 across the app, the Safari extension and the widget; the appcast item carries `minimumSystemVersion` so older Macs are not offered the update. macOS 14 is dropped; Intel Macs stay supported (they run 15–26 natively, no Rosetta), and every supported Mac can still install the Xcode 16 minimum of the conversion pipeline (needs macOS 14.5+).

### Added
- **Notification Center widget** showing the last conversion: extension name, status, relative time and total converted.
- **Dock progress and badge count** while a batch is queued or running.
- **New App Intents** — open Settings, re-sign extensions needing attention, convert from a Chrome Web Store link, show conversion history — plus a "Recent conversions" menu in the menu bar.
- **Settings export/import** and a collapsible kept/dropped key diff on the delivered card after a settings carry-over.

### Fixed
- **Fix All repairs flagged extensions through the proper path** (register in Safari instead of ad-hoc codesign) and claims its busy state synchronously, so shortcut-triggered batch starts no longer fail with a spurious "busy".
- **Downloads are refused before the disk fills**: a declared Content-Length over the cap is rejected before the first byte, streamed bytes are counted, and 60 s/300 s timeouts apply.
- **The menu-bar icon cross-fades on state changes**, and an interrupted fade no longer leaves it dimmed at 25 % opacity.
- Motion polish across lists and sheets: row transitions, numeric count rolls, hover lift, origin-pill cross-fade, animated Settings sidebar accent, a shake on failed batch rows, and a full Reduce Motion sweep so every animation site collapses to a fade.

## 3.0.6-beta — 2026-12-01

### Fixed
- **Opening the app from the menu bar or the Dock now brings its window to the front.** Choosing "Open Agent Duck" (or double-clicking the Dock icon) while another app was active could leave the window behind it: the activation policy no longer drops back to menu-bar mode in the middle of bringing a window up, and a relaunch while the app is hidden still restores it.

## 3.0.5-beta — 2026-12-01

### Added
- **Origin group headers in both extension lists.** Extensions now render as labeled sections — Agent Duck's own, converted, from the App Store, native — and each header folds its group away when tapped (the chevron rotates; keyboard and VoiceOver reach the fold too).
- **Liquid Glass on the remaining surfaces.** The phase stepper, batch queue cards, Chrome import list and setup cards float on the same Liquid Glass as the drop card and the settings cards (real `glassEffect` on macOS 26, a tuned material below it).
- **A motion pass across the main window.** The drop zone breathes while a drag hovers and its glyph pulses, with the idle/hover titles crossfading; the phase tick bounces in and the percentage counts up; the glass toggle's knob pulses on each flip; a soft reveal cue plays when a drop is accepted; the empty recent list drifts twice and rests; the menu-bar icon bounces once when an update appears; sheets land with a single stamp-in; the window opens with a fade and a settle. All one-shot and transform-only, so nothing animates at idle, and Reduce Motion keeps only fades.

### Fixed
- VoiceOver no longer reads both drop-zone titles during the crossfade, and the menu-bar button no longer bounces at launch when an update was already available.

## 3.0.4-beta — 2026-11-30

### Added
- **Four-way origin labels on every extension row.** Rows now tell apart Agent Duck's own extension, one this app converted, one from the Mac App Store (MAS receipt), and someone else's native extension. A picker next to the search field narrows either list by group, and groups sort own → converted → App Store → native.
- **The extension lists animate.** Rows slide in when the search, filter or origin picker changes them, count badges roll numerically, and hover states ease in — all through the motion tokens, so Reduce Motion keeps only fades.
- **The app's own update alerts.** Sparkle's stock update windows are replaced by alerts whose copy Agent Duck controls; the "up to date" alert now names only the running version instead of quoting the feed's newest next to it. The beta feed is still used only while the Beta Channel toggle is on.

### Changed
- **Requires macOS 14.5 and Xcode 16 or newer.** The deployment target moved to 14.5 to match the Xcode 16 floor; the appcast item carries `minimumSystemVersion` so older Macs are not offered the update.
- The recent-extensions panel is wider (300 → 360 pt, window min width 800).

## 3.0.2 — 2026-11-28

### Added
- **Refresh button on the extension list.** Both the main window's recent-extensions panel and the Settings extension list have a refresh button that re-scans the install folders: it forgets extensions deleted in Finder, adopts converted apps a reinstall dropped from the history, and re-classifies the native hosts.
- **Native vs converted labels.** Every extension row now carries a small label telling a native Safari extension (Safari's own) apart from one this app converted, and the native hosts found on disk also appear as their own labelled group under the list.

### Fixed
- **"Fix all" can no longer freeze mid-flow.** A stopped run is now force-finished after its grace period even when the child process is wedged where SIGKILL cannot reach it, and each record in a bulk run — or a single re-sign — gets a 15-minute ceiling: one that outlives it is reported as failed and the run moves on instead of stalling the rest.
- **Refresh no longer hitches the UI.** The install-folder scans behind refresh and launch now run off the main thread.
- The engine no longer signals a process id that was already reaped when forwarding a stop signal, so a recycled pid can no longer be signalled by mistake.
- Safari's extension-switch list is now read once per health check instead of once per extension, removing repeated permission-gated reads on multi-extension apps.
- A failed install (for example a full disk mid-copy) now leaves the previously installed extension untouched: the engine copies to a staging folder and swaps it in atomically.

## 3.0.1 — 2026-11-27

### Added
- **Native Safari extensions are told apart from converted ones.** Scans, the health view and re-sign now recognise an extension that is already a native Safari app extension: it gets a status pill with the reason it cannot be re-signed, and the re-sign sweep skips it instead of failing mid-run.

### Removed
- **Command palette (⌘K).** Every command in it already lived in the menu bar, the main window or Settings, so the palette was more surface than value.

### Fixed
- A dropped batch that the queue refuses no longer clears the card on screen: the previous result stays until a batch is actually accepted.
- The page-script caption in Settings → Advanced still shows the folder the app really reads, but on installs upgraded from an older build it now describes the legacy page-scripts folder generically instead of printing its old path.
- The Welcome and What's New windows are capped to the screen's visible frame, so their buttons stay reachable on short displays, and the Welcome card itself now scrolls, so its Continue button stays reachable even on very short windows.
- On a finished batch's panel, Return no longer triggers "Open Safari" (which also dismissed the results), and the panel's buttons stack vertically when the window is too narrow for one row.
- A conversion that wedges can no longer hold the engine slot for the life of the app: user conversions now run under the same 20-minute deadline as the auto-updater's rebuild.
- A history file that can't be read and can't be moved aside is now left untouched and opened read-only for that launch, instead of being replaced by an empty history.
- The primary button style now dims when disabled, so "Restart Now" no longer looks clickable while a conversion is running.
- Child-process output captured by the engine supervisor is now capped (head and tail kept), so a chatty helper can no longer grow memory without bound.
- The glass toggle in Settings now announces "On"/"Off" to VoiceOver in the active language instead of a hardcoded English word.
- The extension checkbox in Chrome import and the page-script folder field in Settings → Advanced now have accessibility labels.
- Quitting the app now asks for confirmation while a store download is in flight, and cancels it on quit.
- `scripts/test.sh` passes the test-host bundle id itself when Agent Duck is installed, so the documented test command is green on a normal dev machine.
- `scripts/re-sign.sh` no longer abandons the rest of the sweep when it refuses one native Safari extension; it skips that app and exits non-zero at the end if any were skipped.
- For updaters straight from 2.0.19: the hardening fixes that shipped inside the 3.0.0 build without their own changelog entry (per-tool timeouts on the re-sign path, a bounded signing probe, the double-click race on Re-sign all / Fix all) are listed here so they are visible.
- An extension that Safari has on could still be flagged "Not turned on in Safari" for hours: the PlugInKit listing was read once and a transient empty answer stuck until the next scan. An empty listing is now re-checked before it counts, and a not-registered finding is confirmed by a second scan before it is shown.
- Registration is now matched by the extension's own install path, not by bundle id alone, so an app that was moved or re-signed to a new location is no longer misreported as not turned on; and the pill distinguishes "Not registered in Safari" from "Turned off in Safari" when Safari's own extension settings are readable — an unknown state is never reported as a problem.
- A persistent "not registered" finding no longer makes the health monitor rescan every few seconds for the rest of the session: a finding already on screen is confirmed once and then left alone.
- Engine tools now run in their own process group and the engine forwards SIGTERM/SIGINT to them, so Cancel, the 20-minute run deadline and quitting the app actually stop `xcodebuild`/`codesign` instead of leaving them running into a workspace whose cleanup never runs.
- A tool killed by its timeout now keeps the output captured before the deadline in the log, instead of returning empty streams.
- Child processes no longer inherit the engine's file descriptors (close-on-exec by default), and a `waitpid` interrupted by a signal no longer reports the tool as having succeeded.
- Engine warnings (for example web-accessible resources that will 404) now land in the run log, capped at 20 lines plus a summary so a sloppy manifest cannot flood it.
- `scripts/test.sh` now also checks that every `String(localized:)` literal has a Vietnamese entry, so a new message can no longer ship untranslated.
- Removed dead code left over from the engine swap: the report-verdict parser with no caller and a test-only log slicer.

### Changed
- The primary and secondary button styles are now aliases of the single Raycast button family, removing the duplicated style code.
- Removed two unused animation tokens (`durationFast`, `durationDeliberate`).

## 3.0.0 — 2026-11-26

A main window that takes a whole batch at once, and a command palette on ⌘K.

### Added
- **Drop several extensions at once.** The main window accepts a batch of `.crx` or `.zip` files, or unpacked folders, shows one card per extension, and converts them one after another.
- **Command palette on ⌘K.** Converting, converting from a store link, re-signing all, fixing all, exporting diagnostics and stats, reporting a problem, checking for updates and jumping to any Settings page all live in one box. Type to filter the list, press Return to run the highlighted command.
- **A results panel for a finished batch.** Once the batch ends, the panel lists what each extension got and offers Retry Failed, Open Safari and Close.

### Changed
- **The batch runs inline instead of in a modal sheet.** The queue is a panel inside the main window; while it runs, each card shows its queue position, the live phase and a percent loader for the extension being converted.
- Builds on 2.0.19.

## 2.0.19 — 2026-11-25

### Fixed
- Every tool call on the re-sign path (ditto, xattr, codesign, security, pluginkit, lsregister, and the signing-account lookups) now runs with a timeout, so a hung tool fails that step instead of freezing the run with the loader never moving.
- A stopped step now names the tool in the failure alert instead of a bare "didn't finish within N seconds".
- "Re-sign all" / "Fix all" claim the run before spawning its task, so a double-click can no longer start two codesign passes over the same bundle, and show a percent loader tracking the whole run instead of only a "1/8…" text line.
- The shared percent loader clamps its input to 0…1, so an out-of-range or NaN value can't overflow the bar or crash the label.
- A dossier for an extension that isn't the one re-signing no longer shows a loader pinned at 0%.
- The engine now grants the built appex only the entitlements the extension itself declares, forcing on just the sandbox key — an extension declaring only the sandbox is no longer signed with network and file access it never asked for.

### Changed
- Builds on 2.0.18 (appex signed with the sandbox entitlement, percent loader on the re-sign sheet).
## 2.0.18 — 2026-11-25

### Fixed
- Engine signs each extension appex with its sandbox entitlement (`--entitlements`), so a converted extension keeps `com.apple.security.app-sandbox` after conversion — the root cause of Safari reporting the extension as losing its sandbox permission until the app was fully quit and relaunched.
- Re-signing an extension from the detail sheet now shows a percent loader while the app is copied, signed, verified, swapped and registered.

### Changed
- Builds on 2.0.17: store installs always show the app window, external tool calls in the engine have timeouts with a watchdog, and the converting card shows a percent loader.
## 2.0.17 — 2026-11-25

A store-page conversion no longer hides a running app, a hung signing process can no longer freeze a conversion forever, and the converting card now shows a percentage.

### Fixed
- **A store-page install no longer hides the app while it is running.** The window now always comes forward on `vibeduck://install`, because a conversion can raise a question (signing identity, official version) that only the app window can answer — a hidden app leaves the store page polling a run the user cannot see.
- **A hung tool process fails the run instead of hanging it.** The engine now caps the subprocesses that can stall on a locked keychain or an unreachable timestamp server (`codesign`, `security find-identity`, `plutil`, `codesign --verify`, `lsregister`/`ditto`) and kills them after the timeout (SIGTERM, then SIGKILL). The app signature also drops the deprecated `--deep` — the `.appex` is signed on its own, so the second full pass only made signing slower.
- **The converting card shows a percent loader.** A slim progress bar with the percentage spelled out now sits under the step list, driven by the phase progress; a failed run freezes at the step it stopped on.

## 2.0.16 — 2026-11-25

A store-page install no longer converts in the dark, and the engine's result counts now match its own events.

### Fixed
- **A store-page install turns the app on when the app is off.** A headless `vibeduck://install` used to hide the app unconditionally; with the window closed (menu-bar only) but the store extension still running, the conversion ran invisibly and any question it raised (signing, official version) could never be answered — the store page polled forever. Now an install hides the app only while a window is visible; when the app is off, the main window is brought forward so the conversion runs visibly.
- **The engine's `result` counts equal the events of the session.** Packaging-stage issues (such as the signing-fallback warning) are now recorded in the report ledger as well as emitted, so `counts.issues` in the result event matches what the run actually reported.

## 2.0.15 — 2026-11-25

A stale team id no longer kills a conversion: the engine falls back and tells you.

### Fixed
- **The engine treats `--team <id>` as a preference, not a requirement.** If no signing identity in your keychain matches the id — Xcode's account cache can outlive the certificate it remembers — the run no longer exits 1 with `SIGNING_NO_IDENTITY`. It falls back exactly like `auto` (first Apple Development identity, ad-hoc if there is none), emits a warning issue naming the team it could not use, and still finishes with exit 0. `SIGNING_NO_IDENTITY` remains only for builds that fail on signing inside `xcodebuild` itself.

## 2.0.14 — 2026-11-25

You can now choose how conversions sign: automatically with the best team, with one specific team, or ad-hoc.

### Added
- **A Signing picker in Settings.** Automatic (the default) signs with the best team in your keychain — paid membership first, personal team after — and falls back to ad-hoc on a Mac with no signing identity. You can also pick one named team, or Ad-hoc explicitly; picking Ad-hoc skips the ad-hoc warning, since that is exactly what you chose.
- **`--team adhoc` on the engine.** Forces an ad-hoc signature even on a Mac that holds signing identities. `--team auto` and named team ids behave as before.

## 2.0.13 — 2026-11-25

The official release of the 2.0.12-beta line: a native Swift converter engine, and signing that picks its team from the keychain only.

### Changed
- **The engine is native Swift.** Conversion runs in `vibeduck-engine`, a compiled binary at `Contents/Resources/engine/`, started as a subprocess — not in Node. A crash inside it cannot take the app down, and cancelling kills its whole process group. The bundled Node runtime is gone, so the .app is much smaller and the `allow-jit` entitlement is removed too.
- **Progress arrives as structured events.** The engine reports phases, findings, transforms and artifacts as JSON lines on a versioned contract, instead of prose the app has to parse.

### Fixed
- **The signing team came from Xcode's cache, not the keychain.** The app could hand the engine a cached team id whose certificate was never installed, and every conversion then died with "no signing identity for team". Only teams that hold a signing identity in the keychain are offered now — paid membership first, personal team after — and ad-hoc signing is strictly the last resort when no identity exists at all.

## 2.0.12-beta — 2026-11-24

The converter engine is now a native Swift binary built into the app. The bundled Node runtime no longer ships inside Agent Duck.

### Changed
- **The engine is native Swift.** Conversion runs in `vibeduck-engine`, a compiled binary at `Contents/Resources/engine/`, started as a subprocess — not in Node. A crash inside it cannot take the app down, and cancelling kills its whole process group.
- **The app is much smaller.** The bundled Node 26 runtime (hundreds of MB) is gone; the .app carries only the compiled engine, and the `allow-jit` entitlement Node needed is removed too.
- **Progress arrives as structured events.** The engine reports phases, findings, transforms and artifacts as JSON lines on a versioned contract, instead of prose the app has to parse.

### Fixed (hotfix, 2026-11-25)
- **The signing team came from Xcode's cache, not the keychain.** The app could hand the engine a cached team id whose certificate was never installed, and every conversion then died with "no signing identity for team". Only teams that hold a signing identity in the keychain are offered now — paid membership first, personal team after — and ad-hoc signing is strictly the last resort when no identity exists at all.
## 2.0.11-beta — 2026-11-19

A hardening release. Two copies of the app can no longer run the engine at once, the app runs with the hardened runtime, and the engine no longer searches a folder anyone can write to. One real leak is fixed: a converted extension's saved settings could end up in an export.

### Fixed
- **Saved settings could leak into an export.** The check that decides "this copy holds the user's settings, keep it out of the export" read each file as UTF-8. When an extension's background script was not UTF-8, the read failed and the check answered no, so the export carried `chrome.storage` — tokens, passwords, sessions — in plain text. It reads the bytes now.
- **Two copies of the app could run the engine at once.** Each copy believed it was the only owner, so both wrote the history file and both installed over the same app. The second copy now says Agent Duck is already running in another window.
- **A zip bomb could fill the disk.** Extraction is stopped by a size watchdog while it runs, instead of being checked after it finishes.
- **Re-signing could leave a half-signed app.** It works on a copy now and swaps it in only once the signature verifies, and it keeps the extension's own entitlements instead of replacing them.
- **A broken signature went unnoticed.** The health check asks the system to validate the seal, and reads the sandbox value from the entitlement itself instead of searching the XML for a word.
- **A store click could swallow a pending question.**
- **Some text was hard to read.** The dark-mode pill tint sat at 4.42:1 against its background; it clears 4.5:1 now.

### Changed
- **The app runs with the hardened runtime.** That blocks a library being injected into the app, which matters because it runs Node with your own rights. Notarization is still not done.
- **The engine no longer searches `/opt/homebrew/bin`.** That folder is writable by you and by any app, and the engine uses the search path to find the tools that sign your extension.
- **The feedback sheet shows exactly what it sends**, and the report no longer carries your Mac's name or your file paths.

### Note
- **The first launch after updating may ask for browser-data access again.** The change in how the app is signed can reset that permission once.

## 2.0.10-beta — 2026-11-11

The menu bar menu now opens over another app's full-screen window, and clicking the icon no longer pulls you away from it.

### Fixed
- **The menu opens over a full-screen app.** With Agent Duck's window open and another app in full screen, clicking the icon did nothing: the click arrived, the menu was prepared, and no menu appeared. It now opens where you are. Switching Space or clicking the Dock icon used to be the only way to make it work.
- **Clicking the icon no longer switches Space.** The click used to activate the app, which pulled you to the Space its window was on. It no longer does.

### Changed
- **The app is a background app whenever you are not in it.** The Dock icon and the Cmd-Tab entry are there while you are using Agent Duck, and gone the moment you switch away. That is what lets the menu open over another app's full screen.

### Note
- **2.0.9-beta was withdrawn.** It changed how the menu is presented, and the menu stopped opening over a full-screen app. This release goes back to the presentation 2.0.8-beta used and fixes the cause instead.

## 2.0.8-beta — 2026-11-11

A report now goes to the developer's form endpoint in one press, with the lines of the log that explain the failure.

### Changed
- **Reports go in one press.** Pressing Send posts the report to the developer's form endpoint. No mail app opens, nothing is posted publicly, and the app runs no server of its own: a report goes to that endpoint, and only when you press the button.
- **The log arrives as its key lines.** It used to be cut to fit inside a link, which dropped the tail of the run and sometimes the oldest conversions with it. A long run is now cut to its first lines, every line that carries an error, and its last lines, and the header says how many lines were left out.

### Fixed
- **A send that fails keeps the report.** The report is written to `~/Library/Application Support/Vibeduck/Reports` and the form says where, instead of closing on nothing.

## 2.0.7-beta — 2026-11-11

A failed conversion now offers to report itself, and the report carries the log that explains it.

### New
- **Report a problem from the failure card.** When a conversion fails, the card has a Report a Problem button under Try Again. It opens the same form as Help → Report a Problem…, with what failed already written in.
- **The report carries the log.** The last 200 lines of the run go into the issue body, so the engine's own output arrives with the report instead of a round trip asking for it. Every absolute path in it becomes `<path>` first — the account name and your folder names stay on your Mac. The flags and the team id survive, because those are what the log is read for.

### Changed
- **A bad file and a broken engine are counted apart.** The stats used to record both as one failure. They are now `invalidInput` and `engineLaunchFailed`, so a run that never started stops looking like a run that broke.
- **A failure with no reason is recorded as `unknown`.** It used to be filed as a success, which made the conversion rate read better than it was.
- **The stats file is version 2.** Stats written by 2.0.6-beta start over: a schema-1 file reads as empty, because the outcome names changed.

## 2.0.6-beta — 2026-11-10

Every conversion now records what it did, and a problem report carries that record with it.

### New
- **Conversion stats.** Each conversion records what happened: which extension (by its public Chrome id), whether it worked, what failed, and how long it took. Nothing identifies your Mac or you — no paths, no extension names, no account — and the day is the finest time it keeps.
- **Report a problem with the record attached.** Help → Report a Problem… opens a form in the app: write what happened, see the conversions that go with it, and submit. Pressing Send posts it to the developer's form endpoint — the app sends nothing on its own, and nothing leaves your Mac until you press it. Help → Export Conversion Stats… writes the whole file if you would rather keep it yourself. Settings → General has the same button.

### Changed
- **The app file is called Agent Duck.** The bundle, the download and the disk image now carry the name you read everywhere else, so Finder and the menu bar tooltip stop saying Vibeduck. Nothing underneath moved: same bundle identifier, same settings, same files.

## 2.0.5-beta — 2026-11-10

A beta channel you can switch on, a menu bar menu that opens over a full-screen app, and the app now calls itself Agent Duck.

### New
- **Beta channel.** Settings → General has a switch that points updates at a separate beta feed. Turn it on to get builds before they are released; turn it off and only official releases come through. A beta you already installed is not downgraded — the next official release replaces it.

### Changed
- **The app is called Agent Duck.** Everywhere you read it — window title, menu bar, Dock, dialogs, the Safari extension and the diagnostics report. Nothing underneath moved: same bundle identifier, same settings, same files.
- **One button after a conversion.** The finished card used to offer both Open Safari Settings and Open App. It now offers only Open Safari Settings, the one that finishes the job.
- **New conversions get a Vibeduck bundle identifier.** They are named `com.vibeduck.<extension>` instead of the old identifier. Extensions you converted earlier keep the identifier they were installed with.

### Fixed
- **The menu bar menu opens over a full-screen app.** macOS will not present a regular app's status menu on another app's full-screen Space: the click arrives, the menu is built, and no menu window ever appears. The app now stays in accessory mode whenever it has no window on screen, which macOS does present there. The Dock icon and the Cmd-Tab entry come back as soon as a window is open.
- **A reinstall no longer picks up Safari's own extensions.** Rebuilding the list from disk used to adopt extensions that were never converted — Apple's own, or ones installed from the App Store. It now reads only the ones this app built.

## 2.0.4 — 2026-11-10

The menu bar icon opens its menu on any desktop, even over a full-screen app; a reinstall finds the extensions you already converted; and the app calls itself Vibe Duck.

### New
- **Show only what needs attention.** The recent list has a filter that hides everything that is fine, so a long list collapses to the ones with a problem.
- **Fifteen seconds to take it back.** The undo window after a removal went from five seconds to fifteen. Remove a second extension while the first is still undoable and the notice names the one you are about to lose.
- **A reinstall finds your extensions again.** Deleting the app and installing it again used to leave the list empty while Safari still had every extension. The app now reads the converted extensions back from `~/Applications` at launch and rebuilds the list.

### Changed
- **Search sits under the counts.** The search field moved out of the header onto its own row beneath the stable and needs-attention chips, so the header is one line again and the field has room to be typed in.
- **The app is called Vibe Duck.** Two words, everywhere you read it — window title, menu bar, Dock, dialogs and the diagnostics report. Nothing underneath moved: same bundle identifier, same settings, same files.
- **The download says which version it is.** The disk image is now named `Vibeduck-2.0.4.dmg` instead of `Vibeduck.dmg`, so a folder of downloads says which build each one is.

### Fixed
- **The menu bar icon opens on every desktop.** Clicking it did nothing on some desktops, and over a full-screen app. The menu is now opened by macOS itself instead of by the app's own view code, so the click no longer depends on which desktop you are on or what is running there.

## 2.0.3 — 2026-11-10

Finding an extension, taking back a removal, and reporting a problem all got easier, and setup now says what Xcode costs before you download it.

### New
- **Search and filter your extensions.** A search field above each list finds an extension by name, and a filter narrows the list to the ones that need attention.
- **Take back a removal.** Removing an extension now leaves a five-second window with an Undo button, so a misclick no longer means reinstalling by hand.
- **Export a diagnostics report.** Help → Export Diagnostics… writes one file with the app version, the converter's state, your Xcode status and any health problems, ready to attach when you report a bug.
- **Choose the official version once.** Converting a file now asks, once per extension, whether you want the official App Store version or the converted one, instead of converting without asking.

### Changed
- **Setup tells you the price first.** The first screen now says Xcode is about 4 GB and 30–60 minutes, and points you at the steps you can finish while it downloads.
- **The install window is back to the mission map.** The plain charcoal backdrop from 2.0.2 was meant for a later release, so the map, the TOP SECRET stamp and the dashed route to Applications return.

### Fixed
- **The menu bar icon works when the window is minimized.** Clicking the duck did nothing if the main window was sitting in the Dock. It now brings the window back.

## 2.0.2 — 2026-11-09

Fixes for full-screen mode and icon styling, plus a restyled install window.

### Changed
- **A calmer install window.** The window you drag Vibeduck into Applications from now matches the app's Standard style — a plain charcoal backdrop with one clear arrow to Applications — instead of the 1.x mission-map look.

### Fixed
- **Menu bar menu works in full-screen apps.** Clicking the Vibeduck icon in the menu bar now opens reliably even when another app is taking up the full screen.
- **Fedora tilted forward.** Agent D's fedora now dips down in front like a classic secret agent hat, on both the menu bar and inside the app.

## 2.0.1 — 2026-11-09

A quick fix for a problem that made Vibeduck slow down your Mac.

### Changed
- **The converter now ships inside the app.** The first conversion starts straight away with nothing to download, and it works offline.

### Fixed
- **Vibeduck no longer gets stuck using your whole processor.** While it was converting an extension, the little duck in the menu bar could keep redrawing itself without stopping. That used all of one processor core, made memory use climb by gigabytes, and left the conversion stuck. The duck now gently blinks while Vibeduck works, and nothing else slows down.
- **The duck's hat in Agent mode now sits the right way.** The fedora tilts up on the side the duck is facing, in the app, the Dock and the menu bar.

## 2.0.0 — 2026-11-08

A fresh new look, a simpler default style, and converting straight from a Chrome Web Store link. Needs macOS 13.5 or later.

### New
- **Two styles: Standard and Agent.** Standard is the new default: clear words and a plain duck. Prefer some fun? Turn on Agent Mode in Settings → General and the app becomes a playful spy story, with a duck in a fedora. The Dock and menu bar icons change to match.
- **Convert from a Chrome Web Store link.** Paste a link with ⌘V, drop it on the window, or choose File → Convert from Web Store Link…. Vibeduck downloads the extension and converts it for you.
- **A What's New screen for people coming from 1.x.** It shows once, the first time you open 2.0. You can see it again any time from Help → What's New in Vibeduck.
- **Open Safari Settings from the finished screen.** One button takes you straight to your new extension so you can switch it on. A small label also tells you whether it was signed with your free Apple account.
- **Help for Macs without an Apple account.** Step-by-step instructions show how to let Safari run extensions that aren't signed, with a button that opens Safari. Find it on the finished screen and in setup.
- **Sounds.** A short tune and a stamp in Agent mode, a soft chime in Standard mode. They only play if "Play user interface sound effects" is on in your Mac's settings.

### Improved
- **A cleaner design everywhere.** The main window, Settings, setup, menus and pop-up windows were redesigned to look good in both light and dark mode. Progress, success and failure screens now have gentle animations.
- **Settings in four tabs.** General, Extensions, Advanced and About replace one long page. Click any extension to see its details and whether Safari is happy with it.
- **Pick English or Tiếng Việt.** On first launch, Vibeduck uses your Mac's language.
- **Converting several at once is smoother.** Vibeduck asks about signing once, before it starts. Anything that failed gets a Retry Failed button, and each item's details are one click away.
- **Clearer error messages.** Problems are explained in plain words. Click Show Details if you want the full report.
- **Better for keyboard and VoiceOver users.** Every switch in Settings has a name and works with the Space bar. VoiceOver announces progress and when a conversion is done, and status text is easier to read in light mode.
- **Safer links from websites.** If a web page asks Vibeduck to install or remove something, Vibeduck asks you first. The Add to Safari button on the Chrome Web Store still works in one click.
- **More reliable conversions.** Vibeduck now uses one tested version of the converter (1.18.0) instead of grabbing the newest. Converter updates arrive with app updates. Its built-in helper is updated too, and every download of it is checked to make sure it's genuine.
- **Tidier behind the scenes.** The app icon is now the plain duck (the fedora appears in Agent mode). Very large extension settings (over 5 MB) are skipped when moving them to Safari, and the log says so. Old leftover files and code are cleaned up, and test copies of Vibeduck no longer get mixed up with the real app.

### Fixed
- Finished conversions always show the success screen, even if the window was hidden.
- **Your files are safe.** Vibeduck only deletes copies it saved itself. Removing an item from your history moves its saved copy to the Trash, and nothing else is touched.
- Converting an extension again no longer deletes the original file it came from.
- All the extensions you converted with 1.x now show up in your history after upgrading.
- Cancel and Quit now fully stop a conversion in progress. ⌘Q quits Vibeduck, while closing the last window keeps it in the menu bar.

## 1.6.3 — 2026-11-06

Downloads and updates have a new home.

### Improved
- Vibeduck now downloads and updates from [Vibeduck-releases](https://github.com/SmithWinter/Vibeduck-releases), a public page with every version. You don't need to do anything. The old address keeps working for anyone who hasn't updated yet.

## 1.6.2 — 2026-11-06

Small fixes and a handy menu bar menu.

### New
- **A full menu bar menu.** Click the Vibeduck icon in the menu bar to see your recent extensions, start a conversion, import from your browsers, open Settings or the welcome tour, check for updates, or quit (⌘Q).

### Fixed
- **Updates install on their own.** After you click Install Update, Vibeduck closes and reopens by itself, instead of staying in the menu bar until you quit it. Any conversion still running is stopped first.
- The welcome tour now opens at a normal size. It was too small to see.
- The first-run setup checklist is now in Vietnamese when the app is in Vietnamese.

## 1.6.1 — 2026-11-06

A new look, animations, and simpler updates.

### New
- **A new logo.** The duck now wears a spy hat, in the Dock, the menu bar, the Safari extension and the installer.
- **Animations.** Watch your extension travel into Safari while it converts. It gets a stamp when it arrives, and the screen gives a small shake if something fails. If Reduce Motion is on in your Mac's settings, everything stays still.
- **A nicer installer.** Opening the download shows a little map. Drag Vibeduck along the route into Applications.
- **Release notes in your language.** The update window shows these notes in Vietnamese when the app is in Vietnamese.

### Improved
- **Simpler updates.** Updates now use the same file you would download yourself, so you no longer need to type your Mac's password. If you still have Viaduct OpenGUI 1.4.0, you'll see a link to download the update yourself.
- **Friendlier words.** The app, the welcome tour, notifications and these notes were rewritten to sound more like a person and less like a manual.

## 1.6.0 — 2026-11-06

Vietnamese, automatic health checks, and reminders before your Apple account's signing permission runs out.

### New
- **Vietnamese.** Every screen, menu and notification is available in Vietnamese. Choose System, English or Tiếng Việt in Settings → General. The Add to Safari button follows Safari's language.
- **Automatic health checks.** Vibeduck checks your converted extensions when it opens, after each conversion, and every 6 hours. If one is set up wrong or Safari stops seeing it, you get a notification and a red dot on the menu bar icon. **Fix all** in Settings → Extensions repairs them in one click.
- **Reminders before signing runs out.** Your free Apple account lets you sign extensions for a limited time. Vibeduck reminds you 30 days before that ends, and again when it does, with steps to renew it in Xcode. Once renewed, it offers to sign everything again.
- **A welcome tour.** A short tour of what Vibeduck can do. It opens once after an update, and any time from Help or Settings → About.

### Improved
- The main screen is simpler: drop an extension, click the big button, and find it later under recent conversions. Importing from your other browsers has its own button.
- The drop area shows a box instead of a puzzle piece.
- Settings → About has a new look, and old screens left over from a paid plan are gone.
- New versions are checked to make sure they download without problems before they're released.

## 1.5.1 — 2026-11-06

Small fixes, plus release notes inside the app.

### New
- Read these release notes in Settings → About.
- **Reinstall Safari Extension** in Settings → Extensions. Use it if the Add to Safari button disappears. It sets the button up again and opens Safari's settings so you can switch it on.

### Fixed
- The Dock icon now matches the logo colors.
- Settings → About shows the correct version instead of "1.0.0".
- Update checks always go to the official address.

## 1.5.0 — 2026-11-06

Viaduct OpenGUI is now called Vibeduck, with a new look, new tools and the latest converter (1.18).

### New
- **New name and icon.** Vibeduck has a new name and a duck icon everywhere: the app, its Safari extension, menus, windows and installer.
- **Your stuff moves over.** The first time you open Vibeduck, it brings your settings, history and converter over from Viaduct OpenGUI, then moves the old app to the Trash.
- **Sign again.** In Settings → Extensions, sign one or all extensions again with your free Apple account, so Safari keeps loading them. If your Mac has no Apple account set up, Vibeduck uses a basic signature instead.
- A warning when Safari won't load an extension because of a signing problem.
- **Advanced options for developers:** test builds with a log viewer, a side panel option, and custom scripts that run on web pages.
- The Safari extension now has sharp icons at every size.

### Improved
- Removing an extension now cleans up everything it left behind, including background items older versions added at login.

### Fixed
- Signing extensions again no longer breaks them in Safari.

### Coming from 1.4.0
- Because the app changed its name, this update installs with a regular installer. Your Mac asks for your password once.
- Safari sees Vibeduck's extension as new. Switch it on once in Safari → Settings → Extensions.

## 1.4.0 — 2026-10-27

The first release, as Viaduct OpenGUI.

### New
- A free Mac app for turning Chrome extensions into Safari extensions.
- No paywall and no 7-day limit.
- Import extensions from Chrome and similar browsers.
- Bring your extension settings over to Safari.
- Automatic updates.
- An installer that looks sharp on Retina screens.
