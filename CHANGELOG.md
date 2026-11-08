# Field Notes

What Agent D has been up to, latest job first.

## 2.0.0 — 2026-11-06

**Two faces, one duck.** Vibeduck got a full makeover, and I learned to keep a low profile.

### What's new
- **A new look, top to bottom.** The main window, Settings, setup, menus and every sheet were redesigned around one clean layout that works in light and dark. The drop zone, the six-step progress, the delivered and failed states all move now, and the icons come alive where macOS allows it.
- **Standard mode, by default.** Plain, clear words and a plain duck. It's Vibeduck as a polished Mac utility.
- **Agent mode, when you want me.** Flip the switch in Settings → General: I run in, check nobody's watching, put on my fedora, and the whole app turns into the smuggling run from Chromium City to the Safari Zone. Flip it back and I take the hat off and run. The Dock and menu bar icons follow along.
- **Sounds.** A short fanfare when I suit up, a stamp when a crate is delivered, a chime in Standard mode. They only play if "Play user interface sound effects" is on in macOS.
- **Settings in four tabs.** General, Extensions, Advanced and About replace the long stack of cards. Each extension has its own detail sheet with its signature, sandbox and Safari status.
- **English or Tiếng Việt.** Two clear choices; the first launch picks the one your Mac uses.
- **Open Safari Settings from the delivered screen.** The card now has a button that takes you straight to the extension, and a pill that says whether the build is signed with your team or ad-hoc.
- **A guide for Macs without an Apple account.** Numbered steps for turning on unsigned extensions in Safari's Develop menu, with an Open Safari button. It's reachable from the delivered card and from setup.
- **Batches ask once.** A batch asks the signing question a single time, before it starts. Failed items get a Retry Failed button, and each one's log is a click away.
- **Clearer errors.** Failures say what went wrong in plain words. Show Details has the full log when you need it.
- **Easier with a keyboard and VoiceOver.** Every Settings switch has a name and answers to Space. Phase changes, completion and batch progress are announced, and status text is easier to read in light mode.
- **Convert straight from the Web Store.** Paste a Chrome Web Store link with ⌘V, drop it on the window, or choose File → Convert from Web Store Link…, and I'll fetch the extension and convert it for you.
- **What's New, once.** Upgrading from 1.x? The first time you open 2.0, I'll walk you through what changed. Help → What's New in Vibeduck brings it back whenever you want.

### What changed
- **Needs macOS 13.5 or later.** The bundled Node 26 runtime needs macOS 13.5, so Macs on macOS 13.0 to 13.4 aren't offered 2.0.
- The bundled app icon is the plain duck. You'll see the fedora when Agent mode is on.
- Leftover code from earlier versions is gone, and Vibeduck Dev builds now live apart from the real app for testing.
- **Conversions reach Delivered.** A conversion that finishes now lands on the delivered screen, whether the window was hidden or in front.
- **Your files stay yours.** Vibeduck only deletes what it archived itself. Removing a history entry moves its archived source to the Trash, and nothing outside the app's archive is deleted.
- **Reconverting keeps its source.** Reconverting an extension no longer deletes the copy it was built from.
- **Every 1.x extension comes across.** After you upgrade, all the extensions you converted before are listed in your history.
- **Web links ask first.** A `vibeduck://` link from a web page asks before it installs or removes anything. The Add to Safari button on the store page still installs without asking.
- **The engine is pinned.** Vibeduck uses one tested engine, 1.18.0, and no longer fetches whatever is newest. Engine updates arrive with app updates.
- **Cancel and Quit stop everything.** They stop every build tool a conversion started. ⌘Q quits Vibeduck, and closing the last window still leaves it in the menu bar.
- **Settings carry-over is capped at 5 MB.** Larger settings are skipped, and the log says so. Settings copies that older builds archived are removed.
- **Node is on the current LTS.** The bundled Node is 26.13.0, and each download is checked against Node's published SHA-256 sums.

## 1.6.3 — 2026-11-06

**New safe house.** I moved my downloads out of a cramped Gist and into a proper public warehouse.

### What changed
- Downloads and updates now come from [Vibeduck-releases](https://github.com/SmithWinter/Vibeduck-releases), a public repo with every version I've shipped. You don't need to do anything: this update quietly points me at the new address, and the old one keeps working for anyone who hasn't caught up yet.

## 1.6.2 — 2026-11-06

**Loose ends.** A few things I should have caught before leaving the safe house.

### Fixed
- **Updating doesn't need your help anymore.** When you click Install Update, the old me quits properly and the new me starts, instead of hiding in the menu bar until you quit by hand. Any conversion still running in the background is stopped too.
- **The Mission Briefing actually opens.** Its window was coming up too small to see.
- **Setup speaks Vietnamese.** The first-run checklist was still in English under a Vietnamese title. It's translated now, and it sounds like me.

### What's new
- **A proper menu bar menu.** Click my icon in the menu bar for your deliveries, Smuggle into Safari, Raid Chromium City, Settings, the Mission Briefing, Check for Updates, and Quit (⌘Q).

## 1.6.1 — 2026-11-06

**New hat, same duck.** I got tired of looking like a bath toy, so I bought a fedora.

### What's new
- **A proper disguise.** The logo now has me in a spy hat. You'll see it in the Dock, the menu bar, the Safari extension and the installer.
- **Things move now.** You can watch the crate travel from Chromium City to the Safari Zone while I work. It gets a stamp when it arrives, and the screen gives a little shake when a run doesn't make it. If Reduce Motion is on, I keep still.
- **The installer is a mission file.** Open the DMG and you get a map with a TOP SECRET stamp and a dashed route from the pick-up to the safe house. Drag me across the line into Applications.
- **One file for everything.** Updates arrive as the same DMG you'd download by hand, so no more installer package and no admin password. If you're still on Viaduct OpenGUI 1.4.0, Sparkle shows you the update with a link to download it yourself.
- **Release notes in your language.** The update window shows these notes in Vietnamese when the app runs in Vietnamese.
- **I talk like a person now.** The app, the briefing, the notifications and these notes were rewritten so they sound less like a manual and more like me. I go by Agent D for short.

## 1.6.0 — 2026-11-06

**I moved to the Safari Zone.** I learned Vietnamese, I keep an eye on what I've delivered, and I'll warn you before your papers run out.

### What's new
- **Tiếng Việt.** Every screen, menu and notification comes in Vietnamese. Switch between System, English and Tiếng Việt in Settings → General. The Add to Safari button follows Safari's language.
- **I check on my deliveries.** I look over your converted extensions when the app opens, after every job or re-sign, and every 6 hours. If an extension lost its sandbox entitlement, got signed ad-hoc, has a broken signature, or Safari forgot about it, you'll get a notification and a red dot on the menu bar icon. **Fix all** in Settings → Extensions sorts them all out.
- **A heads-up before your papers expire.** I'll tell you 30 days before your Apple Development certificate runs out, and again if it does, with the steps to renew it in Xcode. When the new one shows up, I offer to re-sign everything.
- **Mission Briefing.** A short tour of what I can do. It opens once after an update, and any time from Help → Mission Briefing or Settings → About.

### What changed
- The main screen works like a smuggling run now: drop the goods, hit Smuggle into Safari, and find them later under Recent deliveries. Importing from your browsers is called **Raid Chromium City**.
- The drop zone shows a crate instead of a puzzle piece.
- About shows who I am, Agent Duck, and no longer links to the repository.
- I threw out the leftover screens from the old paid plan. Nobody could reach them anyway.
- Releases go out with one command, `scripts/release.sh`. It makes sure the update downloads without a login before anything goes live.

## 1.5.1 — 2026-11-06

**Touching up the disguise.**

### Fixed
- The Dock icon looks like the logo now: my own teal on dark charcoal, no glassy tint washing me out.
- Settings → About shows the real version instead of a stuck "1.0.0".
- Update checks always go to the official feed, even if an old address was left lying around in the settings.

### What's new
- What's New in Settings → About, so you can read these notes in the app.
- **Reinstall Safari Extension** in Settings → Extensions. Use it if the Add to Safari button goes missing. It registers my Safari extension again and opens Safari's settings so you can switch it on.

## 1.5.0 — 2026-11-06 (my first job as Vibeduck)

**New name, new face.** Viaduct OpenGUI went undercover as **Vibeduck**, and picked up everything Viaduct-CLI learned up to 1.18.

### What changed
- New name everywhere: the app, its Safari extension, the menus, the windows and the installer.
- New face: a duck with an arch-shaped door, on the app icon, the menu bar, the Safari extension and the installer.
- New bundle id `com.smithwinter.vibeduck` and URL scheme `vibeduck://`.
- The first time you open me, I bring your settings, conversion history and converter engine over from Viaduct OpenGUI, then put the old app in the Trash.
- Removing an extension goes through the engine's `--uninstall`, which also cleans up the login item older engines left behind for native-messaging host apps.

### What's new
- **Re-sign** in Settings → Extensions, for one extension or all of them. I sign with your Apple Development certificate, and only fall back to ad-hoc when the Mac doesn't have one. The sandbox entitlement stays, so Safari keeps loading them.
- A warning on extensions Safari won't load because their signature lost the sandbox entitlement.
- **Advanced conversion** settings:
  - Debug builds (`--debug`), with a View debug log button for them.
  - A side-panel query override (`--panel-query`).
  - A page script for every page of an extension (`--page-script`).
  - A shortcut to the `~/.viaduct/page-scripts` folder.
- The Safari extension has icons from 16 to 128 px.

### Fixed
- `scripts/re-sign.sh` keeps each extension's entitlements, and puts the Safari set back when they're missing. It used to strip them, and Safari stopped loading whatever it re-signed.

### Coming from 1.4.0
- Sparkle installs 1.5.0 as an installer package, because the bundle id changed. macOS asks for your password once.
- Safari treats my extension as new. Switch it on once in Safari → Settings → Extensions.

## 1.4.0 — 2026-10-27 (back when I was Viaduct OpenGUI)

- A free native GUI for Viaduct-CLI.
- No paywall, no 7-day limit.
- Import extensions from Chromium browsers.
- Bring extension settings over to Safari.
- Automatic updates through Sparkle, with a GitHub Gist appcast.
- A DMG installer with a background that stays sharp on Retina.
