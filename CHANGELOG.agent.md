# Field Notes

Agent D's mission log, latest job first. Filed with Commander Heron at Pond Station HQ. Marked CLASSIFIED, but you have clearance. 🦆

## 3.0.20 — 2026-12-14

### Added
- **Agent D walks the whole station** (`940f5233`, `ff8ff29e`, `6b024bde`, `f98c9920`, `8e7c27fa`): the agent finally tours every post from one shared stage. He greets the drop pad once, leans in with a glow while a job hangs overhead, and shoulders the crate the moment it lands; a 28 pt double rides the relay beside the loader, past a green check for every finished leg; the delivery lands with confetti and a version stamp; a blown job tips his hat; the batch dock header keeps a station-keeper whose pose tracks the run, with a still 18 pt sentry on the row in play; the welcome briefing opens with a 0.95 s walk-on; the first-run checklist and the setup header each get a guide; and the update check carries a calm 36 pt passenger — one still pose each for found, up to date, and failed. Reduce Motion holds every duck at parade rest with a 150 ms cross-fade, and a hidden window stands the loops down.

## 3.0.19-beta — 2026-12-14

### Fixed
- **The upgrade bay replaces the wire log** (`e20d3ec2`, `f6f31825`): no more scrolling lines while a crate comes in — Agent D takes delivery on stage: the box opens as the goods land, the gear clips on as the crate unpacks, hat and visor drop when the install runs, and the READY stamp lands when the station is back online. Reduce Motion holds the stage still and cross-fades the phases.
- **The certificate's flag announces the App Store detour** (`c2eca23c`): a post without the full Xcode crate gets the word from both the renewal sheet and its banner — Renew the Certificate opens the crate's App Store page, so the detour is announced before you take it.
- **A blown job reports where it stalled and what the crate said** (`8632e2b0`, `e74668d3`): the failure card carries the leg the run stalled on and the crate's exit code, a closed-by-default technical fold keeps the engine's stderr within reach, the log excerpt flies a red error strip with its own copy button, and every stderr line is marked so engine trouble stands out from ordinary chatter.
- **A crate can no longer point its label-art outside its own bay** (`010722f5`): the engine walks icon paths through the one gate that flattens `..` before anything is read, so a stray manifest can't lift a picture from elsewhere on the disk into the shipped app.
- **A script hiding a broken line behind a NUL no longer walks past inspection** (`5642042c`): the post-conversion parse reads the whole source and refuses one carrying a NUL, instead of vouching for the part in front of it.
- **The store front no longer repaints itself in circles while a job runs** (`a60c8aff`): the progress card only re-inks its lettering when the lettering actually changed, so the page's own watchers stop firing on our repaints.
- **A failed dispatch no longer loses the operator's own words** (`ca82ec81`, `8d72fa83`, `1122955e`): the report filed to disk now carries the operator's title, their account and the stats sheet — the same fields the transmission would have carried — from the form and from the failure card alike; the filed path sits on its own selectable line, and VoiceOver hears it read out.
- **The certificate's Renew control heads somewhere on every post** (`f6c8485b`, `5f6b1a43`): a station without the full Xcode gets the App Store page instead of silence, and the control's name says what it's for.
- **"Smuggle It Again" no longer lights up while a job is already on the floor** (`fcbfaead`): the menu item dims the way the same order in the back office and in the dossier always did.
- **The first-shift briefing no longer talks over the import sheet the operator just opened** (`a96d2e77`): it waits for the sheet to close before taking the stage.
- **A store run that stalls no longer keeps the station on shift for days** (`818b8b91`): the run goes over a bounded, cancellable line and the stop button reaches it — a hung request ends in minutes, not a week.
- **A local filing failure no longer pushes the next inspection out a week** (`818b8b91`): it reports under its own name instead of wearing the "store unreachable" badge, and the roster stays honest.

### Changed
- **The station answers to a new callsign** (`com.smithwinter.agentduck`, `b57f1bfc`): the app, the Safari crate beside it and the widget all fly the new id, and every manifest that names them by id flies it too.
- **Fresh crates leave under a new stamp** (`c12abe0a`): a new conversion packs its app as `com.agentduck.<extension>`. Crates already on the shelf keep the stamp they arrived with, and the manifest still files them as ours.
- **The locker follows the station** (`d90cddca`): on the first shift the quartermaster walks every preference filed under the retired callsign into the new one, once — so the board comes up with the operator's settings, not bare defaults. What the operator changes after that stays changed.
- **Safari may log the crate as off after this update**: the callsign changed, so Safari books the extension as newly arrived. Flip it back on in Safari's extension settings; anything the crate was holding may need packing in again.

## 3.0.16 — 2026-12-14

### Fixed
- **A sweep that clears the dock radios back** (`fe3e4554`): when the retry stows every crate still on the tarmac, VoiceOver hears the all-clear instead of the banner slipping away in silence — the success now calls in the same way the miss always did.
- **The origin badge and the health patch pass inspection on their own ground** (`55d82f50`): the App Store badge and the health patch sew their tint onto an opaque patch, so their lettering clears AA on the dark glass instead of reading at 4.35:1.
- **Re-running the job takes its own recall banner down** (`ebb3d52a`): rebuilding the same extension inside the recall window used to leave the countdown placard floating over cargo that no longer needed it. The fresh job now closes the file itself and lowers the placard — nothing left to recall, nothing radioed.
- **A dock going dark no longer brings a closed file back to life** (`ebb3d52a`): cargo parked on an unmounted volume read as gone from the tarmac, so its bin marker was torn up and the returning volume filed the crate as fresh cargo — undoing a retirement the commander ordered. The sweep now uses the same volume check the health rounds always used.
- **A dead dock post no longer marks cargo as missing** (`ebb3d52a`): a leftover empty berth at the docks counted as "dock present", and cargo parked there got reported gone. An empty berth now reads as absent, and the file keeps its honest status.
- **The main window's dossier stops flashing a stale file** (`7fc8ade3`): the dossier was pulled once, at the moment of the click, so one left open across a rebuild kept showing the old name and number. It now reads the live file by id, the way the back office always did.
- **The empty dock stops blinking while the sweep runs** (`7fc8ade3`, `e89a90f5`): the first-job checklist no longer flickers in and out before the native hosts are counted, and the line under an empty dock waits for the count before blaming a filter.
- **An empty dock during a recall window tells the truth** (`7fc8ade3`, `a151d824`): taking the last crate off the dock used to drop the board into first-job talk — or, worse, "Nothing in this group." — while the recall placard was still up. It now says the crate was taken off and can still be taken back.

## 3.0.15 — 2026-12-14

### Fixed
- **Retired cargo goes to the bin, not the shredder** (`c1ff40d5`): "Remove" walks the installed app to the same bin an archived source takes, instead of erasing the folder on the spot — and a move that fails or an install path gone missing is radioed in, not left on the tarmac with the record already out of the books.
- **The recall panel speaks up, and only for cargo that really came back** (`0992c932`): VoiceOver hears the panel arrive, and the undo reports the restore that actually happened, not the manifest the panel was built from.
- **A botched removal keeps its cargo and names the stragglers** (`4d7b6225`, `349edd15`): apps a failed removal leaves installed stay on the dock and on the books, with a banner and a bulletin naming them; the retry pulses when it misses again and calls out what is still stuck.
- **A removal leaves cargo a fresh job just landed alone** (`b57091cb`): rebuilding the same extension inside the recall window puts a new app back on the same spot; the removal now checks whose name is on the crate before binning anything, so the fresh row keeps its cargo instead of reading as gone seconds after the job reported done.
- **The recall stops listing one crate twice** (`69bf4e5f`): hitting recall after the job was rebuilt would put the old file back beside the new one — two rows for one crate. The recall now closes the file quietly when a live record already owns the app, and the panel radios nothing it did not bring back.
- **A filter that matched nothing names its group** (`22d87088`): emptying the dock with an origin chip no longer claims "Nothing needs attention." — both windows now say no cargo sits in that group, and a whitespace query no longer counts as a search.
- **One file per cargo, and a closed file answers for no one** (`4d123714`): recovery keeps a single record per app, and a record filed for a removal no longer lends its name to cargo still on the dock.
- **A report the tarmac contradicts gets tossed** (`d4b24388`): health drops a removal claim the disk argues with — the dossier does not fight the evidence.
- **A filtered list is not an empty dock** (`191e8b46`): Settings stops claiming no cargo ever landed when a search matched nothing — only a genuinely empty history reads as a first job, and a filter that emptied the list names its reason.
- **Five uniform pairs clear inspection on opaque grounds** (`22461c32`): status and tag badges sew their tint onto an opaque patch instead of the glass, the step badge's number wears the word token with its ring, the unselected page dot clears the 3:1 line, and the overlay's scrim deepens so white lettering passes AA at full and 85% strength.

### Added
- **The welcome briefing is a four-page walk-through** (`be65fa8c`, `4c62f123`, `73293d87`): the why and the how in four pages, the mark holding center stage with the page in the tour, and the field manual explaining itself the same way.
- **A first-run checklist on the empty board** (`55f341b1`): the empty panel carries a checklist that walks the first job instead of bare copy.
- **Cargo removed behind the station's back is noticed** (`6acc408d`): health spots an extension deleted by hand and reports it, instead of reading from a manifest the tarmac no longer supports.
- **A closed file offers the rebuild its note always promised** (`d66fdf5e`): with the app gone from the tarmac, the dossier offers the pair — rebuild from the archived source or drop the record — and the row menu offers the rebuild where the old actions used to sit.

## 3.0.14-beta — 2026-12-09

### Fixed
- **Converted cargo wears its own name on every badge** (`fe65d37`, `f850000`): the welcome page's every line — including the ones the page's own script rewrites once Safari answers — and the menu bar and window title all carry the extension's name; the template's codename stays in the drawer.
- **A template packing two appexes gets flagged at the door** (`9fee255`): setup demands exactly one, same as the engine's own guard, instead of waving the job through and watching it fall on the first run.
- **The welcome page wears the extension's own portrait** (`0119126`): Icon.png is filled with the extension's icon the way the old route always did — the packager's placeholder no longer answers the door.
- **A portrait that won't build no longer sinks the job** (`9d2cbf2`): the app assembles wearing the system's generic portrait and the run carries a warning naming the file and the tool's own error line — instead of BUILD_FAILED and advice about Xcode settings that has nothing to do with it.
- **An install waits for PlugInKit to file the entry before it radios success** (`166db38`): `pluginkit -a` only hands over the paperwork — exit 0 proved nothing, and cargo could be marked delivered while Safari held no record. The install now reads the appex back from the daemon's ledger until the installed copy is listed, rehanding the paperwork once mid-window, and reports the miss by name if the window closes without proof.
- **The Fix button checks for a fresh entry before signing off** (`49d805f`, `23fe2c1`): a fix refreshes Launch Services first, files every appex, then counts only a record whose UUID it hadn't seen before the add — a re-sign swaps the bundle in place, so the stale entry answering the read-back no longer vouches for the new signature. A miss is reported by name.
- **Parallel jobs keep their own evidence** (`f0afdfa`): jobs leaving the station in the same second used to overwrite each other's reports — the file a row pointed at could describe someone else's cargo. Each job's dossier folder now carries a short id beside the timestamp.
- **A manifest that parses says what's actually off** (`4d9cb57`): "manifest.json has no version" — not "not valid JSON" for a file that reads fine but is missing a field.
- **A damaged template is called what it is: a damaged install** (`5b33119`): a template missing its Info.plist or its appex reports the reinstall fix, not the old route's "try again".
- **A module carrying `import.meta` is off the suspect list** (`bffed46`): the parse check used to reject the whole file; SFDC Police's salesforce-urls module stops blocking jobs.
- **The progress wire names the phases the job really runs** (`948e83b`): no quoting a phase title that no longer exists.
- **One Vietnamese hint stopped naming the other outfit** (`9e2d7a6`): dropped from the localization tables.
- **The menu-bar stakeout can finally radio in** (`54fe1e5`): with every window closed, the checking scene floats as a small panel that takes no prisoner — the check starts the instant the scene is up. Before, the scene stood at attention holding the check behind its own alert, and the only way out was calling off a job that had never begun. Cancel (click or Esc) still calls it off once; the check's own report — new cargo, all clear, or a dead radio — takes the panel down itself.

### Changed
- **A job no longer waits on the old tooling** (`9f2abaa`, `3d7efce`): the default assembly reads the prebuilt host template straight off the shelf — no xcodebuild, no waiting on the old tooling; with no signing stamp in the keychain the cargo still ships ad-hoc. `--packaging xcode` keeps the old route in the back pocket, and the Xcode card keeps its one remaining job: minting an Apple Development stamp, reached from the signing alert's "Open Xcode" button.
- **Setup inspects the gear a job actually needs** (`24fb5c3`, `5c60f3c`): the checklist walks convert readiness first — the engine binary, the host template's layout and stamp, a valid codesign — then disk access, the store button, and paid signing as the one optional leg last. A broken install points at the part that's wrong, with a reinstall link and "Later" always open, instead of ambushing the first job.

## 3.0.13-beta — 2026-12-09

### Fixed
- **The "Checking for Updates…" alert no longer outlives the stakeout on the menu-bar route** (`3f29723`): with no window in the field (another app frontmost), the alert is claimed before it is presented and taken down by the check's own report — instead of standing stranded behind the result card. A stray click on a finished check can no longer blow it off either.
- **Skipping or deferring a delivery clears the menu's "cargo waiting" dot** (`08b050c`): a skipped release is never offered again, so the dot and the update entry stop promising what HQ already let go.
- **Status pills pass WCAG AA in Light mode on every Mac on the beat** (`d5ea581`, `1591703`, `ea822db`): the Settings shelves paint the solid ground the pills' contrast is pinned to, and the dossier header sits on a properly inset card — no more glass rendering darker than the tests measure.
- **A disabled primary button reads as off-duty, not as a blank pill** (`6fb6560`): the whole-button 40% fade (near-black on teal, ~1.3:1) is replaced by a neutral surface and an ash label.
- **Words on a teal tint read in the darker pair** (`b5ef114`, `3200594`): the selected origin chip, the agent-mode row and the setup's open step use `primaryText`, the pair the palette keeps for exactly that ground.
- **The feedback form and the dossier scroll their middle and keep their buttons within reach** (`381c016`, `3372309`): one scroll region each — the stats and full-report previews are clipped, not nested scrollers that swallow the wheel.
- **The terminal log's last lines always roll into view** (`3d12001`): the cursor stays mounted after the run signs off, so the final reveal has an anchor; the update-log sheet sits on the flat canvas like every other sheet (`0705021`), and the panel's edge is legible in Light mode (`7aadcb3`).
- **A delivered card pins its seal and title and lets only the tail scroll** (`9562eb7`): two scrollers never nest, and the confetti overlay never takes a click meant for the button.
- **Reduce Motion keeps its cross-fades** (`bcd1b28`, `bfdfd44`): the menu-bar cross-fade and the setup welcome's 150 ms fade stay on under Reduce Motion, dropping only scale and travel; every animation now reads one motion owner (`a16afd7`).

### Changed
- **One conversions list on the menu-bar beat** (`1636aae`): the duplicated deliveries submenu is gone, the update entry is marked when a release is waiting, and a check no longer forces the main window open. Search fields wear the same glass capsule (`aa811d4`), Settings rows got dividers and a labelled version row (`0eb1988`), and destructive buttons stretch to their caller's row (`80c90b9`).

## 3.0.12-beta — 2026-12-07

### Fixed
- **"Relaunch" on an update now actually closes the shop** (`5d61fc7`, `0c20ba6`, `13ef780`): a declined quit is re-sent a bounded three times, five seconds apart, before the delivery log says the install lands on quit — instead of the button going dead. The update's wait-for-idle and the quit guard now read the same busy ledger (parked/pending batches included), so Sparkle's quit no longer meets a surprise dialog mid-install.
- **A wedged bulk re-sign can no longer hold the doors locked** (`0c20ba6`): the busy flag is released on every exit path (`defer`), not just the happy one.
- **Store-bought and native goods no longer wear the "original" compass** (`f061207`, `fa05741`, `aea90b5`): foreign rows show no mark unless something is actually broken, and the dossier's re-sign call is made by origin at once — foreign stock gets the refusal note immediately, not a button that fails on someone else's signature.
- **Settings shelves keep one shape at any width** (`85622a6`): pills stay pinned right and long names truncate, instead of some rows wrapping their tags underneath. Window default 820 pt, minimum 720 pt.
- **Fresh cargo is now entered in PlugInKit's ledger at install** (`876dd56`): the engine only ran `lsregister` before, which does not reliably file the appex in the database Safari reads, so a fresh conversion could sit with a red "Not registered in Safari" tag until Fix. The engine now files every appex with `pluginkit -a` before `lsregister`, and a refused filing fails the install instead of reporting success.

### Added
- **Setup can mint the signing stamp itself** (`a9a2f9c`): on a Mac where Xcode holds an Apple ID but the keychain has no "Apple Development" stamp yet — the state that used to ship ad-hoc and wear "Not signed with an Apple account" — the Apple Account step's button now builds a throwaway probe project with automatic signing, which makes Xcode mint the stamp. The probe lives in a temp folder and is deleted after the run; the keychain decides success, not the build's exit code, and a failure shows the build output beside the manual Xcode steps.

## 3.0.11-beta — 2026-12-07

### Fixed
- **Origin pills line up in every list** (`ad26364`, `6613ff0`, `67430ae`): record and native rows now share one trailing cluster (label, status pill, menu slot) in both the main list and Settings, so pills in a mixed App Store group no longer drift. Only rows with a problem sit slightly left — a signal, not an accident.
- **The native-row tap opens the right pane** (`4f6d172`): the deep link now resolves to `com.apple.ExtensionsPreferences`, pinned by an exact-URL test.

### Added
- **Native/App Store rows are tappable** (`ad26364`, `022c903`): they open System Settings → Extensions to enable or disable the extension — fully clickable (`contentShape`), subtitle still spoken via `accessibilityValue`, localized help (`settings.extensions.native.open_help`).
- **Origin filter as count chips on wide windows** (`ad26364`): `OriginFilterBar` shows per-group counts that follow the search query; narrow windows keep the menu picker.

### Changed
- **Smoother list motion** (`ad26364`, `8cbc0ae`): rows cascade in with a capped 10-beat stagger (`Theme.Motion.entranceDelay`/`rowEntrance`), the status mark swaps symbols with a real `symbolEffect(.replace)` transition and lands with a one-shot `StampIn`. Reduce Motion keeps plain fades, no delay.

## 3.0.10-beta — 2026-12-07

### Fixed
- **Chrome-imported extensions convert on any Mac** (`857a64f`, `a4ff821`, `fdbb51a`): browser imports arrive as unpacked folders, which the engine used to refuse with "cannot read the archive". Folder input is now first-class: symlinks refused, 20,000-entry / 500 MB limits enforced during the walk with nothing written before they pass, and every entry re-checked at read time (swapped symlink, FIFO, grown file all refused).
- **Unreadable folders report as unreadable** (`a15d492`): a folder the app cannot list was mistaken for an empty one and misreported as unsupported input; it now fails as corrupt with the exact path.
- **Failure cards and the run log carry the engine's own detail** (`857a64f`, test `18be674`): which file, which limit — no more single generic sentence for every failure.
- **The unreadable-input card is input-neutral** (`fdbb51a`): no more "archive" wording for folder input.
- **The forced rerun can't hit a contract run** (`a15d492`, test `bb6a87b`): the `--force` retry is guarded on the session actually having spoken the JSONL contract.

## 3.0.9-beta — 2026-12-05

### Added
- **Batch celebration** (`0a9e79c`): when a queued batch lands fully delivered, the panel header stamps in with a one-shot confetti burst — the same language as the single-run delivered card. One per batch, skipped under Reduce Motion, token-keyed so a late unmount clears only its own burst.
- **The re-sign intent reports per-extension failures** (`0a9e79c`): the dialog names each failed extension with its error instead of only the fixed count (`ResignShortcut.Outcome` + pure summary, tested).

### Fixed
- **Origin pills right-aligned again in the recent list** (`f6ffee6`) — the pill column no longer drifts left on long names.
- **Update-log Cancel is armed again** (`34e1e5a`): `presentLogPanel`'s teardown used to nil the download's Sparkle cancellation, leaving the button inert; the cancellation now belongs to the download and is dropped only where the download or session ends. The panel also fits its content (`bef16f4`).
- **A fully delivered batch keeps its closing title and actually celebrates** (`bd51ae8`): the panel is only instantiated after the batch ends, so the old `onChange` never fired — and `StampIn`'s `opacity(0)` hid the title too. The queue now records the pending celebration and hands it to exactly one panel.
- **The Vietnamese fix-count clause renders** (`809164e`): `String(localized:)` looks an `Int` up as `%lld`; the vi entry keyed `%d` was dead. Pinned by a parity test.
- **CI engine phase runs under `env -i`** (`7c6f00a`): inherited xcodebuild env made SwiftPM emit duplicate-output errors visible only in the xcresult. CI also compiles the engine as its own step and uploads the test xcresult on failure (`978e0a5`, `24050a3`, `93a19c4`, `2b40ab3`, `d32c019`).

### Changed
- **Dead macOS 13/14 branches removed** (`2137986`) — nine `#available` else-branches collapsed now that the floor is 15.0; README no longer hard-codes drifting test counts.

## 3.0.8-beta — 2026-12-05

### Added
- **Delivery log kiểu terminal** (`e6514b2`, `9158976`): cảnh cài bản mới của app giờ chạy như terminal — mỗi pha một dòng `$`, dòng `Đã tải N%` nhích từng phần, và khi việc mở lại bị hoãn vì đang có công việc nền thì log nói thẳng `$ Đang đợi công việc nền…` thay vì im lặng như nút chết. Lần cập nhật extension cũng stream vào cùng một sheet log (nút Log ở Settings). Các dòng hiện từng cụm 4 dòng với con trỏ block nhấp nháy; Reduce Motion thì trải phẳng cả log ra ngay.

### Fixed
- **Row extension của App Store / bên thứ ba không còn tick xanh** (`078dcfb`): cạnh pill origin, tick xanh đọc như "chính app này đã convert". App ngoài có vấn đề vẫn hiện cảnh báo; VoiceOver vẫn đọc trạng thái qua một nhãn ẩn.
- Batch sửa của executor (`04d89f3`, `9e604e8`) + vòng PM (`3f5a907`): dòng phần trăm bị `{0}` nguyên văn (giờ là `%@%%`), hoãn mở lại quá 30 phút không còn để panel bảo sai, nút cancel chỉ sống trong pha download, đóng panel nổi không còn làm mất UI của cảnh cài, task reveal tự dừng khi đã bắt kịp log.

## 3.0.7-beta — 2026-12-04

### Changed
- **Minimum macOS 15.0** (`project.yml` deploymentTarget + `LSMinimumSystemVersion` của app/extension/widget, plist regen bằng xcodegen) — quyết định sản phẩm 2026-12-04; từ 15.0 mọi máy chạy được app (kể cả Intel 15–26) đều thoả sàn Xcode 16 của R-05 (cần 14.5+). CI runner `macos-14` → `macos-15` và thêm step chọn Xcode 26 trên image (`3fc7e1d`) vì default Xcode 16.4 không compile được symbol SDK 26 (`Glass`/`.glassEffect`).

### Added
- Widget Notification Center (F-04: `Widget/`, `Sources/Core/WidgetSnapshot.swift`, target mới trong `project.yml`) — `18ac7b0`.
- Dock progress/badge khi batch chạy, App Intents mới + menu "Recent conversions" (`b61b81d`); export/import settings + carry-over diff trên thẻ delivered (`f4e48fe`, `7836a8d`).

### Fixed
- F-01: Fix All đi đúng đường register + claim busy đồng bộ (`e88fa01`, `d3fdb2f`, `654a18a`); F-02: từ chối download vượt cap sớm + timeout (`2b31f96`).
- Menu-bar cross-fade khi đổi state và khôi phục opacity khi fade bị ngắt (`18a2a04`, `11ec994`, `23ae296` + `Tests/MenuBarFadeStateTests.swift`).
- Wave 4: fade content swap ở sheet/banner (`1dfda7e`), accent line sidebar động (`27b1da7`), sweep Reduce Motion 113 site fix 5 chỗ (`269eb01`), shake cho hàng batch fail (`eea8def`).

## 3.0.6-beta — 2026-12-01

### Fixed
- **Window on-top khi mở từ ngoài app** (`Sources/Features/Shared/ActivationPolicy.swift` — `beginPresentation()`/`present(_:)`/`needsHold(for:isActive:)`, `Sources/SettingsWindowController.swift` — `MainWindow.show`, `Sources/App.swift` — `applicationShouldHandleReopen`) — presentation hold giữ `.regular` cho tới khi activation landed (deadline 3s nếu không), để policy không bị hạ về `.accessory` giữa chừng; `activate` dời khỏi pass của status-menu action; reopen trả `true` khi app đang hidden để hệ thống vẫn unhide. Test: `Tests/ActivationPolicyTests.swift`, `Tests/MainWindowTests.swift`.

## 3.0.5-beta — 2026-12-01

### Added
- **Origin sections + foldable headers** (`Sources/Features/Shared/ExtensionListFilter.swift` `OriginSection`/`sections`/`groupedByOrigin`, `OriginLabel.swift` `ExtensionOrigin.sectionKey`, copy keys `settings.extensions.section.*`) — both extension lists (`Sources/UserModeView.swift` `RecentConversions`, `Sources/SettingsView.swift`) render one labeled section per origin (own → converted → App Store → native); each header is a Button that folds the group (`collapsedOrigins: Set<ExtensionOrigin>`, chevron rotates, VoiceOver-safe). Tests: `Tests/ExtensionListFilterTests.swift`.
- **Liquid Glass extended** (`Sources/Theme.swift` `View.liquidGlass`) — phase stepper container + icon tile (`PhaseStepper.swift`), queue cards (`WorkspaceGrid.swift`, `ConversionQueueView.swift` `RaycastCard(glass:)`), Chrome import list (`ChromeImportView.swift`), setup cards (`SetupView.swift`); small chips and hover rows stay flat on purpose.
- **Motion pass** (`Sources/Features/Animation/Motion.swift` `Drift`/`SheetEntrance`, `MainMotion.swift` symbol helpers) — drop-zone hover pulse + glyph pulse + title crossfade (`UserModeView.swift`, `MainCards.swift`, `DropGlyph.swift`), phase tick `bounceSymbol` + `PercentLoader` numeric count-up (`PhaseStepper.swift`, `Components.swift`), toggle knob `Pulse` (`Theme.swift` `SwitchFace`), `.reveal` cue on accepted drop, empty-state `Drift`, status-item `CAKeyframeAnimation` bounce on update badge (`StatusItemController.swift`), sheet `SheetEntrance` (`ExtensionDetailSheet`, `UninstallConfirmSheet`, `CertificateExpiryDialog`, `StoreButtonPromptSheet`), window open fade + 97% settle (`SettingsWindowController.swift` `MainWindow.animateOpen`, skipped for visible windows / Reduce Motion / test host). All one-shot phase-driven, transform/opacity only.

### Fixed
- Crossfading drop titles are `accessibilityHidden` in the hidden direction (VoiceOver no longer reads both); `StatusItemController.lastBadge` is seeded at install so an already-available update does not bounce the icon at launch.

## 3.0.4-beta — 2026-11-30

### Added
- **Four-way origin classification** (`Sources/Features/Shared/ExtensionRecovery.swift` `ExtensionOrigin.classify(bundleID:hasMASReceipt:ownBundleID:)` — own id → converted prefixes → MAS receipt → native; `Found.origin`, `NativeExtensionEntry.origin`, `ConversionRecord.installedOrigin` with per-path cache cleared on scan and on install-over) — rows render via `OriginLabel.swift` (own = green `app.badge`, App Store = blue `bag`), lists sort by `origin.sortRank` then recency, and `ExtensionListFilter.OriginFilter` + `OriginFilterPicker` narrow both lists by group. Tests in `Tests/ExtensionRecoveryTests.swift` / `ExtensionListFilterTests.swift`.
- **List motion** — row insert/remove transitions, `contentTransition(.numericText)` on count badges, hover springs; all routed through `Theme.Motion.pick(_:reduceMotion:)` (`Sources/SettingsView.swift`, `Sources/UserModeView.swift`).
- **Own Sparkle user driver** (`Sources/UpdaterUserDriver.swift`, wired in `Sources/Updater.swift` via `SPUUpdater(hostBundle:applicationBundle:userDriver:delegate:)`) — NSAlert-based update UI with app-owned copy (`updates.*` keys in `copy-sheets.json`); the not-found alert names only the running version. Beta feed still gated on the toggle by `feedURLString(for:)` (`Tests/UpdateChannelTests.swift`).

### Changed
- Deployment target macOS 14.5 (`project.yml`, regenerated plists/pbxproj) alongside the Xcode 16 floor; appcast carries `sparkle:minimumSystemVersion` from the built app.

## 3.0.2 — 2026-11-28

### Added
- **Refresh button + origin labels on the extension list** (`Sources/SettingsView.swift`, `Sources/UserModeView.swift`, `Sources/Features/Shared/OriginLabel.swift`, `Sources/Features/Shared/ExtensionRecovery.swift` scanNative/readHost, `Sources/ConverterViewModel+Lifecycle.swift` refreshExtensions/refreshNativeExtensions, `NativeExtensionEntry`) — the refresh button re-scans the install folders (prune + recovery + native scan + health rescan, all off the main actor); every row carries an OriginLabel (converted = teal arrows, native = mute safari); native hosts render as their own labelled, action-less group, narrowed by the same search/attention filter as the converted rows (`ExtensionListFilter.native`). Copy keys in `Resources/Localization/copy/copy-settings.json` (478 keys, gen-copy --check green).

### Fixed
- **Fix-all / re-sign hang** (`Sources/Core/ProcessSupervisor.swift`, `Sources/Features/Health/BulkActions.swift`) — a stopped run is force-finished at timeout + forceFinishDelay even when the child is parked where SIGKILL cannot reach it (pipes abandoned, exit assumed, completion delivered; WNOHANG reap so the supervisor queue never blocks; a still-live child is reaped by a dedicated zombie-reaper thread; runSync's wait is bounded and force-kills on expiry). Each record in resignAll/fixAll and each single re-sign is wrapped in `withDeadline(recordDeadline = 15*60)`, which resolves through a one-shot continuation gate (a task group would still wait for the non-cancellable child); a record past the ceiling is settled via `abandon` (row spinner cleared, bar moved past its slice, failure reported) so `resignBusy` can never stay true for good. Pinned in `Tests/ProcessSupervisorTests.swift` and `Tests/BulkActionsTests.swift`.
- **Off-main refresh scans** (`Sources/ConversionHistory.swift` pruneDeletedAsync, `Sources/ConverterViewModel+Lifecycle.swift`) — `ExtensionRecovery.scan` runs in `Task.detached`, prune takes the pre-scanned `found` set; no folder walk on the main actor. Pinned in `Tests/HistoryStoreTests.swift`.
- **Cheap origin check in row bodies** (`Sources/Features/Shared/ExtensionRecovery.swift` installedOrigin) — one Info.plist read via `isNative(appAt:)`, no PlugIns walk.
- **Reaped pid never signalled** (`Engine/Sources/EngineCore/Subprocess.swift`) — PidRegistry stores (pid, FinishFlag); forwardingTargets splits live pids (full group signal) from reaped ones (group-only behind `kill(-pid, 0)`). Pinned in `Engine/Tests/EngineCLITests/SubprocessTests.swift`.
- **Safari WebExtensions plist read once per health check** (`Sources/Features/Resign/ExtensionResigner.swift` readSafariWebExtensionsPlist + disabledAppex(in:plistData:)) — the read sits behind the App Data TCC service. Pinned in `Tests/ExtensionResignerTests.swift`.
- **Atomic install swap** (`Engine/Sources/EngineCore/Packaging.swift` installSwap + InstallFileOps seam) — copy to a staging folder beside the destination, then replaceItemAt/moveItem; failure removes staging and leaves the previous install untouched. Pinned in `Engine/Tests/EngineCLITests/PackagingTests.swift`.

### Tests
- `bash scripts/test.sh` — all green: 851 app tests, 0 failures, plus xcodegen gate, appcast writer, release dry run, re-sign refusal sweep, copy tables (478 keys), localization literals (348 vi keys), batch-test picker.
- `cd Engine && swift test` — 298 tests, 0 failures, 3 skipped.

### Docs
- `docs/user-guide/cai-dat-va-che-do.md` updated for the refresh button and the native/converted labels; pre-publish executor + QC pass reports in `plans/reports/prepublish-executor-20261128.md` and `plans/reports/prepublish-qc-20261128.md` (verdict SHIP).

## 3.0.1 — 2026-11-26

### Added
- **Native-vs-converted classification** (`Sources/Features/Shared/ExtensionRecovery.swift`, `Sources/Features/Health/`, `Sources/Features/Resign/ExtensionResigner.swift`) — a native Safari extension is detected and told apart from a converted one in scans, health and re-sign; it carries a status pill with its re-sign reason (copy keys in `Resources/Localization/copy/copy-settings.json`), and `scripts/re-sign.sh` refuses native bundles outright. Pinned in `Tests/ExtensionRecoveryTests.swift`, `Tests/ExtensionResignerTests.swift`, `Tests/BulkActionsTests.swift`, `Tests/ExtensionHealthMonitorTests.swift`.

### Removed
- **`Sources/Features/CommandPalette/` and `Sources/Core/CommandRegistry.swift`** — the ⌘K Mission Console is decommissioned; every command already had a post in the menu bar, the main window or Settings.

### Fixed
- **`BatchConvert.accept`** (`Sources/Features/BatchConvert/BatchConvert.swift`) resets the view model only after `ConversionQueue.start` returns true, so a refused batch no longer wipes a Delivered card into an empty window. Pinned by two tests in `Tests/ConversionQueueFlowTests.swift`.
- **`AdvancedSettingsPage.pageScriptsFolderCaption`** still renders the resolved folder through the subtitle's `%@` placeholder, but when that folder is the pre-rename one it switches to the generic `subtitle_legacy` copy instead of printing the old path. Pinned in `Tests/PageScriptsDirectoryTests.swift`.
- **`IntroWindowChrome.clampedSize`** (`Sources/Features/Intro/IntroView.swift`) caps the Welcome and What's New windows to `NSScreen.visibleFrame`, keeping their buttons on screen on short displays. Covered by `Tests/IntroWindowChromeTests.swift`.
- **Welcome card scroll** (`Sources/Features/Intro/IntroView.swift`) — the `IntroItemCard` sits in a `ScrollView` inside a `maxHeight: .infinity` frame (same pattern as `WhatsNewView`), so the CTA stays reachable on very short windows.
- **`ConversionQueueView` footer**: the horizontal `ViewThatFits` candidate holds no `Spacer`, so a narrow window really stacks the buttons instead of truncating labels; the Open Safari button lost `.defaultAction`, so Return no longer opens Safari and dismisses the finished batch's results.
- **`ConversionPipeline.userRunTimeout`** (`Sources/Conversion/ConversionPipeline.swift`) — user conversions now go through `TimedConversionEngine` with a 20-minute deadline, matching `ExtensionUpdater.rebuildTimeout`, so a wedged engine releases the `CLILease` slot instead of holding it until quit. Pinned by `testUserConversionRunsUnderADeadline` in `Tests/ConversionPipelineTests.swift`.
- **`HistoryStore.open`** (`Sources/Core/HistoryStore.swift`) — when `moveAside` fails too, the launch opens read-only and writes nothing, instead of settling an empty history over the unreadable file. `moveAside` now returns `Bool` and takes the `now` stamp. Pinned by `testUnreadableHistoryThatCannotBeMovedAsideIsLeftUntouched` in `Tests/HistoryStoreTests.swift`.
- **`RaycastPrimaryButtonStyle`** (`Sources/Theme.swift`) — reads `\.isEnabled` and dims to 0.4 like the tertiary style, so a disabled primary (e.g. "Restart Now" mid-conversion) no longer looks live.
- **`ProcessSupervisor` capture cap** (`Sources/Core/ProcessSupervisor.swift`) — captured child output is capped at 256 KiB keeping head and tail (`appendCapped`). Pinned by `testCapturedOutputIsCappedKeepingHeadAndTail` in `Tests/ProcessSupervisorTests.swift`.
- **Quit guard + store download** (`Sources/App.swift`) — `applicationShouldTerminate` also checks `WebStoreDownloadState.shared.isDownloading`, and quit calls `WebStoreDownloadState.shared.cancel()` right after `ExtensionUpdater.cancelAllRunningUpdates()`.
- **Glass toggle VoiceOver value** (`Sources/Theme.swift`) — `.accessibilityValue` now reads the localized "On"/"Off" keys instead of a hardcoded English string.
- **Accessibility labels** — the Chrome-import extension toggle (`Sources/Features/ChromeImport/ChromeImportView.swift`) carries the extension name; the page-script folder field (`Sources/Features/Settings/AdvancedSettingsPage.swift`) carries its title.
- **`scripts/test.sh`** — passes `PRODUCT_BUNDLE_IDENTIFIER=com.smithwinter.vibeduck.testhost` itself when `/Applications/Agent Duck.app` exists, so the documented gate is green on a dev machine with the app installed.
- **`scripts/re-sign.sh`** — a refused or failed bundle now returns 1 instead of `exit 1`; the sweep continues with the next app and the script exits non-zero at the end counting skipped apps. Pinned by `scripts/test-resign-refusal.sh`.
- **`ExtensionResigner.isRegistered`** (`Sources/Features/Resign/ExtensionResigner.swift:343`) — an empty `pluginkit -m -i` listing now only counts as unregistered on a clean exit and after a 2 s retry (`isUnregisteredListing` at `:332`, pinned by `testUnregisteredListingRequiresACleanEmptyAnswer` in `Tests/ExtensionResignerTests.swift`); tool failures still fail open. **`ExtensionHealthMonitor.scan(confirming:)`** (`Sources/Features/Health/ExtensionHealthMonitor.swift:90`) — a first-pass `notRegistered` finding is held back and confirmed by a second scan 5 s later before it reaches `issues`, so a PlugInKit rescan window can no longer raise a false "not turned on in Safari" pill that sticks for up to six hours. Investigated in `plans/reports/investigation-not-turned-on-pill-20261126.md`.

### Changed
- **`Sources/Design/Components.swift`** — `PrimaryButtonStyle` / `SecondaryButtonStyle` are now typealiases of `RaycastPrimaryButtonStyle` / `RaycastTertiaryButtonStyle`; the two duplicated button-style structs are deleted.
- Removed unused `Theme.Motion.durationFast` / `durationDeliberate` (`Sources/Design/Tokens.swift`).

### Tests
- `testSecondRunWhileOneIsActiveThrowsAlreadyRunning` (`Tests/BundledEngineTests.swift`) pins the `alreadyRunning` path of the bundled engine.
- `testOffPoolCancelDropsTheAnswerButLetsTheWorkFinish` (`Tests/ProcessSupervisorTests.swift`) pins off-pool cancellation semantics: cancel after attach drops the answer via `CancellationError` while the work still runs to completion.

### Docs
- The hardening fixes that shipped inside 3.0.0 without their own entry (per-tool timeouts on the re-sign path, bounded signing probe, the resign-all/fix-all double-click race) are now written down in the user-facing changelogs for 2.0.19 updaters.

## 3.0.0 — 2026-11-26

Biggest refit of the drop zone since 2.0: the window takes a whole convoy, and ⌘K opens the Mission Console.

### Added
- **`WorkspaceGrid`** (`Sources/Features/Main/WorkspaceGrid.swift`) draws one `QueueCard` per extension while a batch runs; `ConversionQueue.workspaceGridVisible(isRunning:itemCount:)` hands the column to the grid while the batch runs and back to the panel once it ends.
- **`CommandRegistry`** (`Sources/Core/CommandRegistry.swift`) lists convert, store link, resign all, fix all, diagnostics, stats, report a problem and check updates in one place; `Sources/Features/CommandPalette/` binds ⌘K, filters on the localized title and deep-links a Settings page through `SettingsNavigation` + `SettingsWindowController`.
- **`BulkActions`** (`Sources/Features/Health/BulkActions.swift`) owns resign-all and fix-all for both the Settings page and the palette, so a double-click cannot start two passes.

### Changed
- **The batch sheet is gone.** The queue renders inline in the main window (`ConversionQueueView`), the finished batch keeps its row panel, and `Sources/App.swift` no longer presents a sheet.
- Builds on 2.0.19.

### Tests
- `Tests/CommandPaletteTests.swift`, `Tests/ConversionQueuePanelTests.swift`, `Tests/WorkspaceGridTests.swift` are new; app 782 pass, engine 279 pass (3 pre-existing skips).

## 2.0.19 — 2026-11-25

### Fixed
- ExtensionResigner wraps ProcessError.timedOut/launchFailed as ResignError.commandFailed so alerts name the tool (0ca587e).
- SigningAccount.shellOutput (defaults/security) gained timeouts; reached from developmentIdentity() before the first progress step (4bc09d0).
- PercentLoader clamps progress to 0...1 (7508c9c); new Tests/PercentLoaderTests.swift.
- resignAll/fixAll set bulkStatus synchronously before spawning the task, closing the double-click race on one bundle (88e21e3); new Tests/BulkResignRangeTests.swift.
- Packaging.appexEntitlements merges so the packager file wins per key and only app-sandbox is forced on — no more blanket network/files grants (4f54176); new engine test fails on pre-fix code.
- ExtensionDetailSheet/UserModeView: non-resigning dossier shows no 0% bar (f817569).

### Tests
- App 751 pass (+12), engine 279 pass (+2, 3 pre-existing skips).
## 2.0.18 — 2026-11-25

### Fixed
- Engine signs each appex with `--entitlements` (packager file merged so sandbox is always true, else a synthesized minimal Safari set), fixing empty appex entitlements that made Safari report the extension as sandbox-less after conversion.
- `ExtensionResigner.resign`/`resignBlocking` gained a `progress` callback (0.15 copy/xattr, 0.15–0.5 appex signs, 0.7 app sign, 0.8 verify/sandbox check, 0.9 swap, 1.0 register); `ExtensionDetailSheet` shows the shared `PercentLoader` while busy; `PhaseStepper` reuses the same component.

### Changed
- Version bump only; builds on 2.0.17 (store install always shows window, engine subprocess watchdog timeouts, converting-card loader).
## 2.0.17 — 2026-11-25

A store-page job no longer hides a waking duck, a stuck tool can no longer freeze the run forever, and the converting card now shows a percentage.

### Fixed
- **A store-page install no longer hides the duck while it is awake.** The window always comes forward on `vibeduck://install`, because a job can raise a question (signing identity, official version) that only the window can answer — a hidden duck leaves the page polling a run nobody can see.
- **A hung tool fails the run instead of hanging it.** The engine now caps the subprocesses that can stall on a locked keychain or an unreachable timestamp server (`codesign`, `security find-identity`, `plutil`, `codesign --verify`, `lsregister`/`ditto`) and kills them after the timeout (SIGTERM, then SIGKILL). The app signature also drops the deprecated `--deep` — the `.appex` is signed on its own, so the second full pass only made signing slower.
- **The converting card shows a percent loader.** A slim progress bar with the percentage spelled out sits under the step list, driven by the phase progress; a failed run freezes at the step it stopped on.

## 2.0.16 — 2026-11-25

A store-page job no longer runs in the dark, and the engine's tally now matches its own report.

### Fixed
- **A store-page install wakes the duck when it is asleep.** A headless `vibeduck://install` used to hide the app outright; with the window closed (menu-bar only) and the store extension still swimming, the job ran invisibly and any question it raised could never be answered — the page polled forever. Now the app hides only while a window is up; asleep, the window is raised so the job runs in the open.
- **The engine's `result` counts equal the session's events.** Packaging-stage issues (the signing-fallback warning) now land in the report ledger as well as the event stream, so `counts.issues` matches what the run actually said.

## 2.0.15 — 2026-11-25

A team id the keychain no longer recognizes used to drown the whole job. Now the duck swims on with whatever identity it has, and files a warning.

### Fixed
- **`--team <id>` is a wish, not a demand.** No keychain identity matching the id (Xcode's account cache outliving its certificate) no longer means exit 1 and `SIGNING_NO_IDENTITY`: the engine falls back like `auto` — first Apple Development identity, ad-hoc when none — emits a signing warning naming the ignored team, and still finishes exit 0. `SIGNING_NO_IDENTITY` now comes only from an `xcodebuild` build that itself fails on signing.

## 2.0.14 — 2026-11-25

The duck now lets you pick how conversions sign: automatically with the best team, one named team, or ad-hoc.

### Added
- **A Signing picker in Settings.** Automatic (the default) signs with the best team in the keychain — paid membership first, personal team after — and falls back to ad-hoc on a Mac with no signing identity. You can also name one team, or choose Ad-hoc explicitly; choosing Ad-hoc skips the ad-hoc warning, because that is exactly what you asked for.
- **`--team adhoc` on the engine.** Forces an ad-hoc signature even on a Mac that holds identities. `--team auto` and named team ids behave as before.

## 2.0.13 — 2026-11-25

The official stamp on the 2.0.12-beta line: a compiled Swift converter engine, and signing that reads the team from the keychain only.

### Changed
- **The engine is compiled Swift, not Node.** Conversions run in `vibeduck-engine`, a binary inside the app, started as its own process. If it trips, the duck keeps swimming; a cancel drowns its whole process group. The bundled Node pond is drained, so the .app is far lighter and the `allow-jit` key is returned to the keyring.
- **Progress reports arrive as structured events.** Phases, findings, transforms and artifacts come over a versioned JSON line contract, not as prose someone has to read.

### Fixed
- **The signing team was read from Xcode's cache, not the keychain.** The duck could hand the engine a cached team id with no certificate installed, and every conversion drowned with "no signing identity for team". Only teams holding a signing identity in the keychain are offered now — paid membership first, personal team after — and ad-hoc signing is strictly the last resort when no identity exists at all.

## 2.0.12-beta — 2026-11-24

**Mission Native Engine.** The duck no longer carries a whole Node pond inside its belly — the converter is a compiled Swift engine, hatched into the app itself.

### Changed
- **The engine is compiled Swift, not Node.** Conversions run in `vibeduck-engine`, a binary inside the app, started as its own process. If it trips, the duck keeps swimming; a cancel drowns its whole process group.
- **The duck is much lighter.** The bundled Node runtime (hundreds of MB) is gone from the .app, and the `allow-jit` key Node needed is returned to the keyring.
- **Progress reports arrive as structured events.** Phases, findings, transforms and artifacts come over a versioned JSON line contract, not as prose someone has to read.

### Fixed (hotfix, 2026-11-25)
- **The signing team was read from Xcode's cache, not the keychain.** The duck could hand the engine a cached team id with no certificate installed, and every conversion drowned with "no signing identity for team". Only teams holding a signing identity in the keychain are offered now — paid membership first, personal team after — and ad-hoc signing is strictly the last resort when no identity exists at all.
## 2.0.11-beta — 2026-11-19

**Mission Sealed Hatch.** The duck flies with armour now, two ducks can no longer work the same hatch at once, and a crate that lied about its size can no longer fill the pond. One real leak is plugged: a crate's saved settings could ride out in an export.

### Fixed
- **Saved settings could ride out in an export.** The check that decides "this crate carries the crew's settings, leave it behind" read every file as UTF-8. When a background script was not UTF-8, the read failed and the check said no, so the export carried `chrome.storage` — tokens, passwords, sessions — in plain text. It reads the bytes now.
- **Two ducks could work the same hatch.** Each believed it was the only one on duty, so both wrote the ledger and both installed over the same app. The second one now reports that Agent Duck is already running in another window.
- **A crate that lied about its size could fill the pond.** Unpacking is stopped by a watchdog that measures while it runs, instead of a check after the fact.
- **Re-signing could leave a crate half-stamped.** It works on a copy now and swaps it in only once the stamp verifies, and it keeps the crate's own entitlements instead of replacing them.
- **A broken stamp went unnoticed.** The inspection asks the system to validate the seal, and reads the sandbox value from the entitlement itself instead of hunting for a word in the XML.
- **A knock on the store could swallow a question already on the table.**
- **Some markings were hard to read.** The dark-mode pill sat at 4.42:1 against its background; it clears 4.5:1 now.

### Changed
- **The duck flies with armour.** The hardened runtime blocks a library being injected into the app, which matters because it runs Node with your own rights. The commander's seal — notarization — is still not on the papers.
- **The duck no longer searches `/opt/homebrew/bin`.** That depot is open to you and to any app, and the duck uses the search path to find the tools that stamp your crate.
- **The report form shows exactly what it files**, and the report no longer carries your Mac's name or your file paths.

### Note
- **The first launch after updating may ask for browser-data clearance again.** The change in how the duck is stamped can reset that once.

## 2.0.10-beta — 2026-11-11

**Mission Hatch Anywhere.** The hatch opens over another bird's full-screen nest now, and a knock no longer drags you out of it.

### Fixed
- **The hatch opens over a full-screen app.** With the duck's window open and another app in full screen, a knock did nothing: the knock landed, the hatch was readied, and no hatch appeared. It opens where you are now. Switching Space or clicking the Dock used to be the only way to make it work.
- **A knock no longer switches Space.** The knock used to activate the duck, which pulled you to the Space its window was on. It no longer does.

### Changed
- **The duck flies dark whenever you are not aboard.** The Dock icon and the Cmd-Tab entry are there while you are using Agent Duck, and gone the moment you switch away. That is what lets the hatch open over another app's full screen.

### Note
- **2.0.9-beta was recalled.** It changed how the hatch is opened, and the hatch stopped opening over a full-screen app. This release goes back to the opening 2.0.8-beta used and fixes the cause instead.

## 2.0.8-beta — 2026-11-11

**Mission Dead Drop.** A report now reaches the commander's form endpoint in one press, with the lines of the flight recorder that explain the failure.

### Changed
- **Reports go in one press.** Pressing the button posts the report to the commander's form endpoint. No mail app opens, nothing is posted publicly, and the app runs no relay of its own: a report goes to that endpoint, and only when you press the button.
- **The recorder arrives as its key lines.** It used to be cut to fit inside a link, which dropped the tail of the run and sometimes the oldest runs with it. A long run is now cut to its first lines, every line that carries an error, and its last lines, and the header says how many lines were left out.

### Fixed
- **A send that fails keeps the report.** The report is written to `~/Library/Application Support/Vibeduck/Reports` and the form says where, instead of closing on nothing.

## 2.0.7-beta — 2026-11-11

**Mission Black Box.** A failed run now offers to file itself, and the report carries the flight recorder.

### What's new
- **File from the wreckage.** When a run fails, the card carries a File a Report button under Try Again. It opens the same form as Help → File a Report…, with what broke already written in.
- **The report carries the log.** The last 200 lines of the run go into the issue body, so the engine's own output arrives with the report instead of a round trip asking for it. Every absolute path in it becomes `<path>` first — the account name and your folder names stay on your Mac. The flags and the team id survive, because those are what the log is read for.

### Changed
- **A bad crate and a dead engine are counted apart.** The ledger used to file both as one failure. They are now `invalidInput` and `engineLaunchFailed`, so a run that never left the pad stops looking like one that crashed in the air.
- **A failure with no reason is filed as `unknown`.** It used to be filed as a success, which made the hit rate read better than it was.
- **The ledger is version 2.** Stats written by 2.0.6-beta start over: a schema-1 file reads as empty, because the outcome names changed.

## 2.0.6-beta — 2026-11-10

**Mission Ledger.** Every run now files what it did, and a report carries the record with it.

### What's new
- **The ledger.** Each run files what happened: which extension (by its public Chrome id), whether it held, what broke, and how long it took. Nothing names your Mac or you — no paths, no extension names, no account — and the day is the finest time it keeps.
- **File a report with the record attached.** Help → File a Report… opens a form in the app: write what happened, see the runs that go with it, and submit. Pressing Send posts it to the commander's form endpoint — the app sends nothing on its own, and nothing leaves your Mac until you press it. Help → Export the Ledger… writes the whole file if you would rather keep it yourself. Settings → General carries the same button.

### Changed
- **The crate is stamped Agent Duck.** The bundle, the download and the disk image carry the name you read everywhere else, so Finder and the menu bar tooltip stop saying Vibeduck. Nothing underneath moved: same bundle identifier, same settings, same files.

## 2.0.5-beta — 2026-11-10

**Mission Two Channels.** A second supply line, a menu that opens on occupied ground, and a new cover name.

### What's new
- **Beta supply line.** General settings has a switch that reroutes updates to a separate beta feed. Flip it and crates arrive before the public drop; flip it back and only official shipments come through. A beta already in the safe house is not recalled — the next official drop replaces it.

### What changed
- **The cover name is Agent Duck.** Everywhere it is read — window title, menu bar, Dock, dialogs, the Safari extension and the black-box report. Nothing underneath moved: same bundle, same settings, same files.
- **One button at debrief.** The finished card used to offer both Open Safari Settings and Open App. Now it offers only Open Safari Settings, the one that closes the job.
- **New crates carry a Vibeduck bundle id.** Fresh conversions are stamped `com.vibeduck.<extension>` instead of the old identifier. Crates already on the shelf keep the stamp they arrived with.

### Fixed
- **The menu opens on occupied ground.** macOS refuses to present a regular app's status menu on another app's full-screen Space: the click lands, the menu is built, and no menu window ever appears. The app now stays in accessory mode whenever it has no window up, which macOS does present there. Dock icon and Cmd-Tab slot return the moment a window opens.
- **A rebuild no longer sweeps in Safari's own extensions.** Walking the shelves used to log crates that were never converted — Apple's own, or ones from the App Store. Now it reads only the ones this outfit built.

## 2.0.4 — 2026-11-10

**Mission Long Fuse.** Three things were still costing an agent time: scrolling a whole manifest to find the one crate flying a flag, losing a crate to a twitchy trigger finger before the recall button could be reached, and coming back from a long absence to find the ledger blank while the crates were still stacked in the safe house. All three are handled. The disguise also got its proper name back.

### What's new
- **Flag filter.** The manifest of recent crates now has a switch that hides everything that is fine, so a long list collapses to the ones flying a flag.
- **Fifteen-second recall.** The recall button after a drop now waits fifteen seconds instead of five. Drop a second crate while the first is still recoverable and the notice names the one you are about to lose.
- **The ledger rebuilds itself.** Burn the safe house down and move back in, and the ledger used to come up blank while every crate was still on the shelf. Now I walk the shelves at the start of every shift and write down what I find.

### What changed
- **The search field moved down a row.** It sits under the stable and needs-attention counts now, so the header is one line and the field has room to be typed in.
- **The disguise is filed as Vibe Duck.** Two words, everywhere a human reads it — window title, menu bar, Dock, dialogs, the black box report. The paperwork underneath is untouched: same bundle, same settings, same paths.
- **The drop package is stamped.** The disk image now carries the version in its name, so a shelf of them says which drop each one is.

### Fixed
- **The drop menu opens on every desktop.** It used to ignore a click on some desktops, and over a full-screen app. The menu is opened by the system now instead of by my own front-of-house, so the click no longer depends on which desktop I am standing on or who is filling the screen.

## 2.0.3 — 2026-11-10

**Mission Short Fuse.** Three things used to cost an agent time: hunting a crate by eye, losing one to a twitchy trigger finger, and having nothing to hand Commander Heron when the gear jammed. All three are handled. The safe house also got its old wallpaper back.

### What's new
- **Crate radar.** Every manifest now carries a search field, plus a filter that shows only the crates flying a flag.
- **Five-second recall.** Drop a crate by mistake and a recall button waits five seconds before the drop sticks.
- **Black box.** Help → Export Diagnostics… writes one file — app version, converter state, Xcode status, anything ailing — ready to hand over with a report.
- **One question, one answer.** Converting a file now asks once per crate whether you want the official store version or the converted one, instead of converting on the quiet.

### What changed
- **The price is on the door.** Setup now states Xcode's real cost — about 4 GB, 30–60 minutes — and points at the steps you can clear while it lands.
- **The safe house wallpaper is back.** The plain charcoal from 2.0.2 was meant for a later drop, so the map, the TOP SECRET stamp and the dashed route to Applications return.

### Fixed
- **The drop menu answers a minimized window.** Clicking the duck did nothing while the main window sat in the Dock. It comes back now.

## 2.0.2 — 2026-11-09

**Mission Wide Brim.** Undercover work doesn't stop when another window takes over the whole screen, an agent always keeps their hat brim tipped over their eyes, and the safe house itself lost its loud wallpaper.

### Changed
- **The safe house got redecorated.** The first-run window sheds the old mission-map props for a clean dossier-style backdrop — one dashed arrow to the Applications safe house, the case number along the top, and a whispered nod that Agent mode is still in Settings.

### Fixed
- **Unstoppable menu-bar drop.** The drop menu now opens even when another app occupies full-screen space. No screen boundary stops Agent D.
- **The Agent P brim.** Tilted the fedora forward so the front brim dips over the brow across the menu bar and in-app gear. Looking sharp for the next mission.

## 2.0.1 — 2026-11-09

**Mission Still Feathers.** This time the trouble wasn't Baron Tollgate. It was me. While I was on a run, my menu-bar disguise kept twitching nonstop, burning a whole engine and piling up gigabytes of junk until the crates stopped moving. Commander Heron was not amused.

### Changed
- **The gear is in the fedora now.** Agent D carries the converter inside the app, so the first job starts with no trip to the depot, even offline.

### Fixed
- **The menu-bar duck keeps its cool.** I now blink calmly while I work, once in a while, and the run finishes on time. Your Mac gets its processor and memory back.
- **Fedora on straight.** I'd been wearing it backwards. Now it tips up toward where I'm looking, like a proper agent.

## 2.0.0 — 2026-11-08

**Operation Plain Feathers.** Baron Tollgate bolted a toll booth across the Web Store road. Commander Heron's orders: look ordinary, keep the crates moving. I drove right around it. Needs macOS 13.5 or later.

### What's new
- **Standard mode, my cover.** By default I'm a plain duck who uses plain words. Nobody suspects a thing.
- **Agent mode, my real job.** Flip the Agent Mode switch in Settings → General. I tip the fedora and get to work: the app becomes the smuggling run from Chromium City to the Safari Operation Base. The Dock and menu bar icons change with me.
- **Web Store pick-ups.** Paste a Chrome Web Store link with ⌘V, drop it on the window, or use File → Fetch from the Web Store…. I fetch the crate and convert it. So much for the toll booth.
- **A one-time debrief for 1.x agents.** The first time you open 2.0, a What's New screen walks you through the changes. Help → What's New in Vibeduck plays it again.
- **Straight to Safari Settings.** The delivered screen has a button that goes right to the extension, plus a label saying whether the papers were stamped with your free Apple account.
- **A field guide for Macs without an Apple account.** Numbered steps to let Safari run unstamped crates, with an Open Safari button. It's on the delivered screen and in setup.
- **Sound effects.** A short fanfare and a stamp in Agent mode, a chime in Standard mode. They only play if "Play user interface sound effects" is on in macOS.

### What changed
- **New gear, top to bottom.** The main window, Settings, setup, menus and sheets were redesigned for light and dark. Progress, delivered and failed screens are animated now.
- **Settings in four tabs:** General, Extensions, Gadgets, Cover Story. Every extension gets its own dossier, showing whether Safari is happy with it.
- **English or Tiếng Việt.** On first launch I pick your Mac's language.
- **Batches get briefed once.** I ask the signing question a single time, before the run. Failed crates get a **Retry the Failed Crates** button, and each crate's log is a click away.
- **Error reports in plain words.** Show Details has the full log.
- **Ready for keyboard and VoiceOver.** Every Settings switch has a name and works with Space. Progress and completion are read out, and status text is easier to read in light mode.
- **Strangers at the door get asked first.** If a web page asks me to install or remove something, I check with you. The Add to Safari button on the Web Store still works in one click.
- **One trusted converter.** I carry the tested converter 1.18.0 instead of whatever's newest, and converter updates arrive with app updates. My built-in helper got an upgrade too, and every download of it is checked for tampering.
- **Housekeeping.** The app icon is the plain duck; the fedora shows up in Agent mode. Settings over 5 MB stay behind when crates move to Safari, and the log says so. Old leftovers are gone, and test copies of Vibeduck no longer mix with the real me.

### Fixed
- Every finished run lands on the delivered screen, even with the window hidden.
- **Your files stay yours.** I only shred copies I archived myself. Removing a history entry sends its copy to the Trash, and nothing else gets touched.
- Reconverting no longer destroys the original crate.
- Every extension you delivered with 1.x shows up in your history after the upgrade.
- Cancel and Quit stop the whole run. ⌘Q quits; closing the last window leaves me on watch in the menu bar.

## 1.6.3 — 2026-11-06

**Mission New Warehouse.** Baron Tollgate staked out my old drop point. Commander Heron signed off on a move.

### What changed
- Downloads and updates now come from [Vibeduck-releases](https://github.com/SmithWinter/Vibeduck-releases), a public warehouse with every version I've shipped. You don't need to do a thing. The old address keeps working for agents who haven't caught up yet.

## 1.6.2 — 2026-11-06

**Mission Loose Ends.** The Baron jammed the exit so I couldn't slip out for updates. I picked the lock.

### What's new
- **A proper menu bar menu.** Click my icon for Delivered Extensions, Smuggle into Safari, Raid Chromium City, Settings, Mission Briefing, Check for Updates and Quit Vibeduck (⌘Q).

### Fixed
- **Updates install themselves.** After Install Update, the old me leaves and the new me walks in, instead of hiding in the menu bar until you quit by hand. Any run still going is stopped first.
- The Mission Briefing opens at a normal size. It was too small to see.
- The setup checklist speaks Vietnamese when the app does.

## 1.6.1 — 2026-11-06

**Mission Fedora.** The Baron told everyone I was a bath toy. I bought a hat.

### What's new
- **A proper disguise.** The logo has me in a spy hat: Dock, menu bar, Safari extension and installer.
- **Things move.** Watch the crate travel from Chromium City to the Safari Operation Base. It gets a stamp on arrival, and the screen gives a little shake if a run fails. With Reduce Motion on, I keep still.
- **The installer is a mission map.** TOP SECRET stamp, dashed route, and you drag me along it into Applications.
- **Notes in your language.** The update window shows these notes in Vietnamese when the app runs in Vietnamese.

### What changed
- **One file for everything.** Updates are the same file you'd download by hand, so no more admin password. Still on Viaduct OpenGUI 1.4.0? You get a link to download it yourself.
- **I talk like a person now.** The app, the briefing, notifications and these notes were rewritten in my voice. Agent D for short.

## 1.6.0 — 2026-11-06

**Mission Watchtower.** The Baron planned to let your papers quietly expire. I set up a lookout.

### What's new
- **Tiếng Việt.** Every screen, menu and notification. Pick System, English or Tiếng Việt in Settings → General. The Add to Safari button follows Safari's language.
- **I check on my deliveries.** When the app opens, after every job, and every 6 hours. If a crate is set up wrong or Safari forgets it, you get a notification and a red dot on my menu bar icon. **Fix All** in Settings → Extensions sorts everything out.
- **A heads-up before your papers expire.** Your free Apple account only stamps papers for so long. I warn you 30 days ahead and again when they run out, with renewal steps in Xcode, then offer to re-stamp everything.
- **Mission Briefing.** A short tour of my skills. It opens once after an update, and any time from Help or Settings → Cover Story.

### What changed
- The main screen is a smuggling run: drop the goods, hit Smuggle into Safari, find them later under Recent Deliveries. Importing from your browsers is **Raid Chromium City**.
- The drop zone shows a crate instead of a puzzle piece.
- Cover Story has a new look, and the leftover screens from an old paid plan are gone.
- Every release is checked to download cleanly before it goes out.

## 1.5.1 — 2026-11-06

**Mission Touch-Up.** Someone smeared my portrait in the Dock. I have my suspicions.

### What's new
- Read these notes in Settings → Cover Story.
- **Reinstall My Safari Extension** in Settings → Extensions. If the Add to Safari button goes missing, this puts it back and opens Safari's settings so you can switch it on.

### Fixed
- The Dock icon matches the logo colours again.
- Settings → Cover Story shows the real version instead of "1.0.0".
- Update checks always report to the official address.

## 1.5.0 — 2026-11-06 (my first job as Vibeduck)

**Mission New Identity.** Viaduct OpenGUI went undercover as Vibeduck, carrying the latest converter (1.18). The Baron never saw the new face coming.

### What's new
- **New name, new face.** Vibeduck and its duck icon everywhere: the app, its Safari extension, menus, windows and installer.
- **I bring your things.** First time you open me, I move your settings, history and converter over from Viaduct OpenGUI, then put the old app in the Trash.
- **Re-stamping.** In Settings → Extensions, re-sign one crate or all of them with your free Apple account so Safari keeps loading them. No Apple account on the Mac? I use a basic stamp instead.
- A warning when Safari turns a crate away because of a stamping problem.
- **Gadgets for technical agents:** test builds with a log viewer, a side panel option, and custom scripts that run on web pages.
- The Safari extension has sharp icons at every size.

### What changed
- Removing an extension cleans up everything it left behind, including background items older versions added at login.

### Fixed
- Re-stamping crates no longer breaks them in Safari.

### Coming from 1.4.0
- Because I changed my name, this update installs with a regular installer. Your Mac asks for your password once.
- Safari sees my extension as new. Switch it on once in Safari → Settings → Extensions.

## 1.4.0 — 2026-10-27 (back when I was Viaduct OpenGUI)

**Origin story.** Baron Tollgate ran the only road: pay up, or your crates self-destruct in 7 days. I opened a free one.

### What's new
- A free Mac app that turns Chrome extensions into Safari extensions.
- No paywall, no 7-day limit.
- Import extensions from Chrome and similar browsers.
- Extension settings come along to Safari.
- Automatic updates.
- An installer that looks sharp on Retina screens.
