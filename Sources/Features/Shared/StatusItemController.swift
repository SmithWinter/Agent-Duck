import AppKit
import Combine
import QuartzCore

/// Owns the menu-bar status item and the menu it opens.
///
/// SwiftUI's `MenuBarExtra` builds its menu lazily and can swallow the click
/// that should open it: the report behind this was "clicking the icon sometimes
/// does nothing", and it came back after 2.0.3. 2.0.2 had only made the icon
/// *visible* over a full-screen app (`.menuBarExtraStyle(.menu)`); the click
/// still ran through SwiftUI, so it could still be dropped.
///
/// An `NSStatusItem` with a menu assigned is presented by AppKit itself, so the
/// click never waits on SwiftUI state, on a window, or on this app being active.
///
/// AppKit presents that menu over a full-screen app only while this app is
/// `.accessory`. A `.regular` app's menu is not presented there at all: the
/// click arrives, `menuNeedsUpdate` and `menuWillOpen` run, and no menu window
/// is ever created — the click looks dead. That is the report behind "the menu
/// does not open over a full-screen app, and switching Space or clicking the
/// Dock makes it work again". `ActivationPolicy` keeps the app `.accessory`
/// whenever the user is not in it, which is what makes the click land.
///
/// The menu is presented by AppKit, not by this app, and that is deliberate. A
/// button action would present it from this app's own code, and a click on a
/// status item that carries an action activates the app — which switches to the
/// Space its window is on, pulling the user away from whatever they were looking
/// at. AppKit's presentation does not activate the app.
///
/// The menu is rebuilt on every open, so the status line, the health item and
/// the deliveries are never stale.
@MainActor
final class StatusItemController: NSObject, NSMenuDelegate {
    static let shared = StatusItemController()

    private var statusItem: NSStatusItem?
    private var cancellables = Set<AnyCancellable>()

    /// Installs the status item. Idempotent: a second call does nothing, so the
    /// icon is never doubled.
    func install() {
        guard statusItem == nil else { return }

        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.image = MenuBarIconState.shared.image
        item.button?.imagePosition = .imageOnly
        // A layer, so the update badge's arrival can bounce the button once.
        item.button?.wantsLayer = true
        // The sink below fires once with the current look on subscription; seed
        // the badge tracker with it so an update that was already available at
        // launch does not bounce the button during install.
        lastBadge = MenuBarIconState.shared.look.badge
        // Assigning the menu is what makes AppKit present it on click. Without
        // it the button needs an action, and the click path runs through this
        // app again.
        item.menu = makeMenu()
        item.menu?.delegate = self
        statusItem = item

        // The mark breathes while a conversion runs, so the image is re-set on
        // every look change. `look` republishes only when the drawing changes.
        MenuBarIconState.shared.$look
            .sink { [weak self] look in
                self?.apply(look)
                self?.bounceIfUpdateAppeared(look)
            }
            .store(in: &cancellables)
    }

    /// The look last put on the button, so a new one can tell a state change from
    /// the working pulse's own dim phase.
    private var lastLook: MenuBarMark.Look?

    /// Which fade owns the button. A look that arrives mid-fade bumps this, so the
    /// older fade's completion leaves the button alone and the newer one wins.
    private var fadeGeneration = 0

    /// The opacity the button dips to while the mark is swapped. Low enough to read
    /// as a cross-fade, high enough that the icon never blinks out.
    private static let dipOpacity: CGFloat = 0.25
    private static let fadeOutDuration: TimeInterval = 0.08
    private static let fadeInDuration: TimeInterval = 0.12

    /// Puts a look on the status button. A change of state — the mode, or a badge
    /// arriving or leaving — cross-fades; the pulse's dim phase swaps straight,
    /// because it is the same mark breathing, not a new one.
    private func apply(_ look: MenuBarMark.Look) {
        let previous = lastLook
        lastLook = look
        guard let button = statusItem?.button else { return }
        let image = MenuBarMark.image(for: look)
        let isStateChange = previous.map { $0.mode != look.mode || $0.badge != look.badge } ?? false
        guard isStateChange,
              !TestHost.isRunning,
              !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else {
            // A direct swap must also invalidate an in-flight cross-fade, or the
            // fade's completion would overwrite this newer image at its trough.
            fadeGeneration += 1
            button.image = image
            return
        }
        crossfade(to: image, on: button)
    }

    /// Fades the button through, swapping the mark at the dimmest point. Opacity
    /// only and one shot, which is the shape Reduce Motion would keep anyway.
    private func crossfade(to image: NSImage, on button: NSButton) {
        fadeGeneration += 1
        let generation = fadeGeneration
        NSAnimationContext.runAnimationGroup { context in
            context.duration = Self.fadeOutDuration
            context.timingFunction = CAMediaTimingFunction(name: .easeIn)
            button.animator().alphaValue = Self.dipOpacity
        } completionHandler: { [weak self, weak button] in
            // AppKit runs this on the main thread, where the status item lives.
            MainActor.assumeIsolated {
                guard let self, let button, generation == self.fadeGeneration else { return }
                button.image = image
                NSAnimationContext.runAnimationGroup { context in
                    context.duration = Self.fadeInDuration
                    context.timingFunction = CAMediaTimingFunction(name: .easeOut)
                    button.animator().alphaValue = 1
                }
            }
        }
    }

    /// The badge the previous look carried, so a bounce plays only when the
    /// update dot actually appears, not on every look change.
    private var lastBadge = MenuBarMark.Badge.none

    /// One bounce of the status button when an update becomes available. A
    /// transform-only keyframe, skipped under Reduce Motion and in tests.
    private func bounceIfUpdateAppeared(_ look: MenuBarMark.Look) {
        let previous = lastBadge
        lastBadge = look.badge
        guard look.badge == .update, previous != .update else { return }
        guard !TestHost.isRunning,
              !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion,
              let layer = statusItem?.button?.layer else { return }
        let anim = CAKeyframeAnimation(keyPath: "transform.scale")
        anim.values = [1, 1.35, 0.92, 1]
        anim.keyTimes = [0, 0.35, 0.7, 1]
        anim.duration = 0.5
        anim.isRemovedOnCompletion = true
        layer.add(anim, forKey: "updateBounce")
    }

    /// Removes the status item. Safe when not installed.
    func uninstall() {
        cancellables.removeAll()
        if let statusItem {
            NSStatusBar.system.removeStatusItem(statusItem)
            self.statusItem = nil
        }
    }

    /// Whether the status item is on screen.
    var isInstalled: Bool { statusItem != nil }

    /// The status item's window frame in screen coordinates, or nil when the
    /// item is not installed. Exact, unlike the level-based guess in
    /// `MenuBarDiagnostics`, because this object owns the item.
    var statusItemFrame: CGRect? {
        statusItem?.button?.window?.frame
    }

    // MARK: - The menu

    /// The menu for the current state. Public so a test can read it without
    /// putting an icon in the menu bar.
    func makeMenu() -> NSMenu {
        let menu = NSMenu()
        // Every item's enabled state is decided here, not guessed from whether
        // it has an action.
        menu.autoenablesItems = false

        let vm = ConverterViewModel.shared
        let health = ExtensionHealthMonitor.shared

        let status = NSMenuItem(title: statusLine(vm: vm, health: health), action: nil, keyEquivalent: "")
        status.isEnabled = false
        menu.addItem(status)

        if !health.issues.isEmpty {
            let count = health.issues.count
            let item = action("\(ExtensionHealthMonitor.headline(count: count))…",
                              #selector(openHealthSettings))
            menu.addItem(item)
        }
        menu.addItem(.separator())

        menu.addItem(action(T("menubar.menu.open_app"), #selector(openMainWindow)))
        let convert = action(T("menubar.menu.convert_action"), #selector(convert), key: "o")
        convert.isEnabled = vm.canPickInput
        menu.addItem(convert)
        let importer = action(T("menubar.menu.import_action"), #selector(importFromBrowsers),
                              key: "i", modifiers: [.command, .shift])
        importer.isEnabled = ChromeImport.hasBrowsers
        menu.addItem(importer)
        menu.addItem(.separator())

        menu.addItem(recentItem(history: vm.history, vm: vm))
        menu.addItem(deliveriesItem(history: vm.history))
        menu.addItem(.separator())

        menu.addItem(action(T("menubar.menu.settings"), #selector(openSettings), key: ","))
        menu.addItem(action(T("menubar.menu.briefing"), #selector(openBriefing)))
        let updates = action(T("menubar.menu.check_updates"), #selector(checkForUpdates))
        // Reading `Updater.shared` starts Sparkle, which a test run must not do.
        updates.isEnabled = TestHost.isRunning ? false : Updater.shared.canOfferUpdateCheck
        menu.addItem(updates)
        menu.addItem(.separator())

        menu.addItem(action(T("menubar.menu.quit"), #selector(quit), key: "q"))
        return menu
    }

    /// How many conversions the Recent Conversions submenu lists. The window's
    /// panel is where the full history lives; this is a shortcut to the last few.
    static let recentCount = 5

    /// The last few conversions as one-click actions: a row opens its dossier, and
    /// the records whose original file is still on disk get a second entry that
    /// converts that file again.
    private func recentItem(history: ConversionHistory, vm: ConverterViewModel) -> NSMenuItem {
        let item = NSMenuItem(title: T("menubar.menu.recent"), action: nil, keyEquivalent: "")
        let submenu = NSMenu()
        submenu.autoenablesItems = false
        let recent = Array(history.records.prefix(Self.recentCount))

        if recent.isEmpty {
            let empty = NSMenuItem(title: T("menubar.deliveries.empty"), action: nil, keyEquivalent: "")
            empty.isEnabled = false
            submenu.addItem(empty)
        } else {
            for record in recent {
                let title = record.lastUpdateFailed == true
                    ? T("menubar.deliveries.update_failed", record.name)
                    : record.name
                let row = action(title, #selector(openDetail(_:)))
                row.representedObject = record.id
                submenu.addItem(row)
            }
            // Only a record whose source is still on disk can be converted again,
            // so the submenu lists just those instead of greying the rest out.
            let again = recent.filter { FileManager.default.fileExists(atPath: $0.sourcePath) }
            if !again.isEmpty {
                submenu.addItem(.separator())
                let againItem = NSMenuItem(title: T("menubar.recent.convert_again"),
                                           action: nil, keyEquivalent: "")
                let againMenu = NSMenu()
                againMenu.autoenablesItems = false
                for record in again {
                    let row = action(record.name, #selector(convertAgain(_:)))
                    row.representedObject = record.id
                    row.isEnabled = vm.canStartNewFlow
                    againMenu.addItem(row)
                }
                againItem.submenu = againMenu
                submenu.addItem(againItem)
            }
        }
        item.submenu = submenu
        return item
    }

    /// The converted extensions, newest first, capped at eight with a count for
    /// the rest. A submenu rather than inline items, so a long history never
    /// pushes Quit off the bottom of the screen.
    private func deliveriesItem(history: ConversionHistory) -> NSMenuItem {
        let item = NSMenuItem(title: T("menubar.menu.deliveries"), action: nil, keyEquivalent: "")
        let submenu = NSMenu()
        submenu.autoenablesItems = false

        if history.records.isEmpty {
            let empty = NSMenuItem(title: T("menubar.deliveries.empty"), action: nil, keyEquivalent: "")
            empty.isEnabled = false
            submenu.addItem(empty)
        } else {
            for record in history.records.prefix(8) {
                let title = record.lastUpdateFailed == true
                    ? T("menubar.deliveries.update_failed", record.name)
                    : record.name
                // A plain label: the submenu lists what is installed, and the
                // detail sheet is where an extension is acted on.
                let row = NSMenuItem(title: title, action: nil, keyEquivalent: "")
                row.isEnabled = false
                submenu.addItem(row)
            }
            if history.records.count > 8 {
                let more = NSMenuItem(title: T("menubar.deliveries.more", history.records.count - 8),
                                      action: nil, keyEquivalent: "")
                more.isEnabled = false
                submenu.addItem(more)
            }
        }
        item.submenu = submenu
        return item
    }

    /// The header line: the state the app is in, in capitals.
    private func statusLine(vm: ConverterViewModel, health: ExtensionHealthMonitor) -> String {
        if !health.issues.isEmpty { return T("menubar.status.needs_attention").uppercased() }
        if vm.isRunning { return T("menubar.status.converting").uppercased() }
        return T("menubar.status.idle").uppercased()
    }

    private func action(_ title: String, _ selector: Selector,
                        key: String = "", modifiers: NSEvent.ModifierFlags = [.command]) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: selector, keyEquivalent: key)
        item.target = self
        if !key.isEmpty { item.keyEquivalentModifierMask = modifiers }
        return item
    }

    // MARK: - NSMenuDelegate

    /// Rebuilds the menu each time it opens, so nothing in it is a snapshot from
    /// launch. The status item keeps the same menu object; only its items change.
    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        for item in makeMenu().items {
            menu.addItem(item)
        }
    }

    // MARK: - Actions

    @objc private func openMainWindow() {
        MainWindow.show()
    }

    @objc private func convert() {
        MainWindow.show()
        // Off the menu's own run-loop pass, so the window is up before the modal
        // open panel appears over it.
        DispatchQueue.main.async { ConverterViewModel.shared.pickInput(allowBatch: true) }
    }

    @objc private func importFromBrowsers() {
        ChromeImport.present(openWindow: MainWindow.openAction)
    }

    @objc private func openHealthSettings() {
        HealthNotifications.openSettings(.extensions)
    }

    @objc private func openSettings() {
        SettingsWindowController.show(vm: ConverterViewModel.shared)
    }

    /// Opens one record's dossier in the window's recent panel. The panel owns the
    /// sheet, so the request carries the id, not the record.
    @objc private func openDetail(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? ConversionRecord.ID else { return }
        DetailSheetRequest.shared.request(id)
    }

    /// Converts a record's original source again, when it is still where it was.
    @objc private func convertAgain(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? ConversionRecord.ID,
              let record = ConverterViewModel.shared.history.records.first(where: { $0.id == id })
        else { return }
        MainWindow.show()
        // Off the menu's own run-loop pass, so the window is up before the run
        // reports into it.
        DispatchQueue.main.async { ConverterViewModel.shared.reconvert(record) }
    }

    @objc private func openBriefing() {
        IntroWindow.show()
    }

    @objc private func checkForUpdates() {
        NSApp.activate(ignoringOtherApps: true)
        Updater.shared.checkForUpdates()
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }
}
