import XCTest
@testable import Vibeduck

/// Covers the menu the status item opens. The click itself is AppKit's, so what
/// a test can hold is the menu it is handed: the items, their order, and the
/// shortcuts. Nothing here installs a status item, so a test run never puts an
/// icon in the menu bar.
@MainActor
final class StatusItemMenuTests: XCTestCase {
    private var menu: NSMenu!

    override func setUp() {
        super.setUp()
        menu = StatusItemController.shared.makeMenu()
    }

    override func tearDown() {
        menu = nil
        super.tearDown()
    }

    private func item(_ title: String) -> NSMenuItem? {
        menu.items.first { $0.title == title }
    }

    /// The first item is the state line, and it is a label: it must not be
    /// clickable, or the menu would close on a click that means nothing.
    func testTheFirstItemIsTheDisabledStatusLine() {
        let first = menu.items.first

        XCTAssertNotNil(first)
        XCTAssertFalse(first?.isEnabled ?? true)
        XCTAssertNil(first?.action)
    }

    func testTheMenuCarriesEveryAction() {
        XCTAssertNotNil(item(T("menubar.menu.open_app")))
        XCTAssertNotNil(item(T("menubar.menu.convert_action")))
        XCTAssertNotNil(item(T("menubar.menu.import_action")))
        XCTAssertNotNil(item(T("menubar.menu.recent")))
        XCTAssertNotNil(item(T("menubar.menu.settings")))
        XCTAssertNotNil(item(T("menubar.menu.briefing")))
        XCTAssertNotNil(item(T("menubar.menu.check_updates")))
        XCTAssertNotNil(item(T("menubar.menu.quit")))
    }

    /// Quit is last, so a long history in the submenu never pushes it off the
    /// bottom of the screen.
    func testQuitIsTheLastItemAndCarriesCommandQ() {
        let last = menu.items.last

        XCTAssertEqual(last?.title, T("menubar.menu.quit"))
        XCTAssertEqual(last?.keyEquivalent, "q")
        XCTAssertEqual(last?.keyEquivalentModifierMask, [.command])
    }

    func testSettingsCarriesCommandComma() {
        XCTAssertEqual(item(T("menubar.menu.settings"))?.keyEquivalent, ",")
    }

    /// The converted extensions live in one submenu — the recent list, where a
    /// row opens its dossier — so the list can be long without the menu itself
    /// growing, and there is no second list repeating the same records.
    func testTheRecentItemHasASubmenu() {
        XCTAssertNotNil(item(T("menubar.menu.recent"))?.submenu)
    }

    /// A release waiting to install is named in the menu, so the teal dot on the
    /// status mark is answered where the user then looks. Without one, the entry
    /// keeps its plain label and takes no glyph.
    func testTheUpdateEntryNamesAWaitingRelease() {
        let idle = StatusItemController.updateEntry(baseTitle: "Check for Updates…",
                                                    readyTitle: "Check for Updates — New Version Ready",
                                                    updateAvailable: false)
        XCTAssertEqual(idle.title, "Check for Updates…")
        XCTAssertNil(idle.symbolName)

        let ready = StatusItemController.updateEntry(baseTitle: "Check for Updates…",
                                                     readyTitle: "Check for Updates — New Version Ready",
                                                     updateAvailable: true)
        XCTAssertEqual(ready.title, "Check for Updates — New Version Ready")
        XCTAssertEqual(ready.symbolName, "arrow.down.circle.fill")
    }

    /// Every action points at this controller. A nil target would send the
    /// action up the responder chain, where nothing handles it. A submenu parent
    /// is the exception: AppKit gives it `submenuAction:` and no target.
    func testEveryEnabledItemTargetsTheController() {
        for item in menu.items where item.isEnabled && item.action != nil && item.submenu == nil {
            XCTAssertTrue(item.target === StatusItemController.shared, item.title)
        }
    }

    /// Rebuilding on open is what keeps the status line and the deliveries
    /// current. The menu object stays the same; only its items change.
    func testRebuildingReplacesTheItemsInPlace() {
        let before = menu.items.count

        StatusItemController.shared.menuNeedsUpdate(menu)

        XCTAssertEqual(menu.items.count, before)
        XCTAssertEqual(menu.items.last?.title, T("menubar.menu.quit"))
    }
}
