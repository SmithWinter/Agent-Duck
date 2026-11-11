import AppKit
import Combine

/// Owns the menu-bar status item and the menu it opens.
///
/// SwiftUI's `MenuBarExtra` builds its menu lazily and can swallow the click
/// that should open it: the report behind this was "clicking the icon sometimes
/// does nothing", and it came back after 2.0.3. 2.0.2 had only made the icon
/// *visible* over a full-screen app (`.menuBarExtraStyle(.menu)`); the click
/// still ran through SwiftUI, so it could still be dropped.
///
/// An `NSStatusItem` keeps the click out of SwiftUI, so it never waits on view
/// state. The menu is then presented here rather than by AppKit: assigning
/// `item.menu` hands the click to AppKit's own presentation path, and that path
/// is the one the reports blame. The click arrives, `menuNeedsUpdate` and
/// `menuWillOpen` run, and no menu appears — over another app's full-screen
/// Space, and, per the report behind this, whenever the app is `.regular` with a
/// window open.
///
/// Presenting the menu here also fixes a failure that does reproduce: with the
/// app inactive, presenting the menu from inside the button's own mouse-up let
/// that event — and the app activation it causes — reach the freshly opened menu
/// and close it again. The menu flashed and vanished. `showMenu` presents one
/// turn of the run loop later, which leaves nothing to dismiss it.
///
/// Owning the click also makes it observable. With `item.menu` assigned, the
/// status bar window tracks the click itself, so a local event monitor never
/// sees it — which is why a report of "the menu does not open" could not say
/// whether the click had arrived at all. The button's action is the one place it
/// is visible, and it records itself there.
///
/// The menu is rebuilt on every open, so the status line, the health item and
/// the deliveries are never stale.
@MainActor
final class StatusItemController: NSObject, NSMenuDelegate {
    static let shared = StatusItemController()

    private var statusItem: NSStatusItem?
    private var menu: NSMenu?
    private var menuClosedAt: Date?
    private var cancellables = Set<AnyCancellable>()

    /// Installs the status item. Idempotent: a second call does nothing, so the
    /// icon is never doubled.
    func install() {
        guard statusItem == nil else { return }

        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.image = MenuBarIconState.shared.image
        item.button?.imagePosition = .imageOnly
        // No `item.menu`: assigning one hands the click to AppKit's presentation
        // path, which is the path the reports blame, and it also hides the click
        // from this app — the status bar window tracks it itself, so no local
        // event monitor sees it and a report cannot say whether the click
        // arrived. The button's action presents the menu instead — see
        // `showMenu`.
        item.button?.target = self
        item.button?.action = #selector(showMenu)
        item.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
        statusItem = item

        let menu = makeMenu()
        menu.delegate = self
        self.menu = menu

        // The mark breathes while a conversion runs, so the image is re-set on
        // every look change. `look` republishes only when the drawing changes.
        MenuBarIconState.shared.$look
            .sink { [weak self] look in
                self?.statusItem?.button?.image = MenuBarMark.image(for: look)
            }
            .store(in: &cancellables)
    }

    /// Removes the status item. Safe when not installed.
    func uninstall() {
        cancellables.removeAll()
        menu = nil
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

    // MARK: - Presenting the menu

    /// Presents the menu under the status item, and records that the click
    /// arrived.
    ///
    /// The button's action, not AppKit's own presentation: see the note on this
    /// class. It is also the only place a click on the status item is visible to
    /// this app, so the diagnostics buffer gets its entry here.
    @objc private func showMenu() {
        guard let button = statusItem?.button, let menu else { return }
        MenuBarDiagnostics.shared.record("status item clicked")
        // A click on the icon while the menu is open dismisses it, and the
        // mouse-up then fires this action again. Without this, the menu would
        // close and immediately reopen, and the icon could never dismiss it.
        if let closedAt = menuClosedAt, Date().timeIntervalSince(closedAt) < 0.3 {
            menuClosedAt = nil
            return
        }
        // Deferred by one turn of the run loop. The action fires on mouse-up,
        // and presenting the menu inside that same event lets the mouse-up —
        // and the app activation it causes — reach the freshly opened menu and
        // close it again. The menu then flashes and disappears, which is the
        // report behind this. Presenting after the event has been dispatched
        // leaves nothing to dismiss it.
        DispatchQueue.main.async { [weak self] in
            guard let self, self.statusItem?.button === button else { return }
            self.menuNeedsUpdate(menu)
            menu.popUp(positioning: nil,
                       at: NSPoint(x: 0, y: button.bounds.height + 4),
                       in: button)
        }
    }

    // MARK: - NSMenuDelegate

    /// Remembers when the menu closed, so the click that closed it does not
    /// reopen it. See `showMenu`.
    func menuDidClose(_ menu: NSMenu) {
        menuClosedAt = Date()
    }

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
