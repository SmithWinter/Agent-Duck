import XCTest
@testable import Vibeduck

/// Pins the accessibility and motion rules of the list rows and the Settings
/// search block. A palette or snapshot test cannot see a decorative tile, a spoken
/// label or where an animation is attached, so these read the sources.
final class AccessibilitySurfaceTests: XCTestCase {

    // MARK: - The extension tile is decoration

    func testHistoryIconIsHiddenFromVoiceOver() throws {
        let components = try sourceText("Sources/Design/Components.swift")
        let icon = try block(components, from: "struct HistoryIcon", to: "// MARK: - Agent stamp")
        let hidden = try XCTUnwrap(icon.range(of: ".accessibilityHidden(true)"),
                                   "the tile's monogram and image must not be spoken")
        let clip = try XCTUnwrap(icon.range(of: ".clipShape(shape)"),
                                 "the tile must keep its shape")
        XCTAssertLessThan(clip.lowerBound, hidden.lowerBound,
                          "the hidden flag applies to the whole tile, after its shape")
    }

    // MARK: - A slot with no mark says nothing

    func testTheUnmarkedStatusSlotIsSilent() throws {
        let main = try sourceText("Sources/UserModeView.swift")
        XCTAssertFalse(main.contains(".accessibilityLabel(status)"),
                       "an empty alignment slot must not speak a health claim")
        let row = try block(main, from: "private func row(_ rec: ConversionRecord)",
                            to: "/// The monitor's finding wins")
        XCTAssertTrue(row.contains(".accessibilityHidden(true)"),
                      "the empty slot keeps its place and stays silent")
    }

    /// The spoken status of every state still maps through the one copy table.
    func testEveryStatusKeepsItsSpokenCopyKey() {
        XCTAssertEqual(ExtensionHealthCopy.pillKey(.ok), "settings.extensions.status.healthy")
        XCTAssertEqual(ExtensionHealthCopy.pillKey(.adHoc), "settings.extensions.status.adhoc")
        XCTAssertEqual(ExtensionHealthCopy.pillKey(.missingSandbox), "settings.extensions.status.needs_resign")
        XCTAssertEqual(ExtensionHealthCopy.pillKey(.invalidSignature), "settings.extensions.status.needs_resign")
        XCTAssertEqual(ExtensionHealthCopy.pillKey(.unsigned), "settings.extensions.status.needs_resign")
        XCTAssertEqual(ExtensionHealthCopy.pillKey(.notRegistered), "settings.extensions.status.unregistered")
        XCTAssertEqual(ExtensionHealthCopy.pillKey(.disabledInSafari), "settings.extensions.status.disabled")
        // A foreign app the app does not judge carries no mark at all.
        XCTAssertFalse(ExtensionOrigin.showsHealthMark(origin: .appStore, health: .ok))
        XCTAssertFalse(ExtensionOrigin.showsHealthMark(origin: .native, health: .native))
        XCTAssertTrue(ExtensionOrigin.showsHealthMark(origin: .converted, health: .ok))
    }

    // MARK: - The removed pill moves with its row

    func testTheSettingsPillEntersAndLeavesWithItsRow() throws {
        let settings = try sourceText("Sources/SettingsView.swift")
        let trailing = try block(settings, from: "private func extensionTrailing",
                                 to: "/// The subtitle: the version, then the signature")
        XCTAssertTrue(trailing.contains(".transition(pillTransition)"),
                      "both pills need the shared transition")
        XCTAssertEqual(trailing.components(separatedBy: ".transition(pillTransition)").count - 1, 2,
                       "the removed pill and the health pill both use it")
        XCTAssertTrue(trailing.contains("? .opacity"),
                      "Reduce Motion keeps only the fade")
        XCTAssertTrue(trailing.contains(".opacity.combined(with: .scale(scale: 0.92))"),
                      "the pill scales in when motion is allowed")
        // The animation sits on the row's cluster, not inside a branch that a state
        // change tears down before it can run.
        XCTAssertTrue(trailing.contains("value: isRemoved(rec))"))
        XCTAssertTrue(trailing.contains("value: state)"))
        XCTAssertFalse(trailing.contains("kind: .removed)\n                        .animation("),
                       "an animation inside the branch cannot animate the branch itself")
    }

    func testTheListMarkKeepsOneIdentityAcrossStates() throws {
        let main = try sourceText("Sources/UserModeView.swift")
        let row = try block(main, from: "private func row(_ rec: ConversionRecord)",
                            to: "/// The monitor's finding wins")
        XCTAssertTrue(row.contains("if showsMark {"),
                      "removed and faulty share one mark view, so the symbol replaces in place")
        XCTAssertTrue(row.contains(".transition(.opacity)"))
        XCTAssertTrue(row.contains("value: isRemoved)"))
        XCTAssertTrue(row.contains("value: state)"))
    }

    func testTheDetailHeaderAnimatesAHealthChange() throws {
        let sheet = try sourceText("Sources/Features/ExtensionDetail/ExtensionDetailSheet.swift")
        let header = try block(sheet, from: "private var header: some View",
                               to: "/// The extension ID, then the version")
        XCTAssertTrue(header.contains("value: inspection?.health)"),
                      "a re-sign changes the pill under an inspection that already exists")
    }

    // MARK: - A native row lifts like a record row

    func testANativeRowHoversLikeARecordRow() throws {
        let main = try sourceText("Sources/UserModeView.swift")
        XCTAssertTrue(main.contains("case native(String)"),
                      "one hover state covers both kinds of row")
        let native = try block(main, from: "private func nativeRow(_ entry: NativeExtensionEntry)",
                               to: "/// The native row's subtitle")
        XCTAssertTrue(native.contains("hovered == .native(entry.id) ? Theme.Colors.surfaceElevated : .clear"))
        XCTAssertTrue(native.contains(".contentShape(shape)"))
        XCTAssertTrue(native.contains(".onHover {"))
        XCTAssertTrue(native.contains("reduced: nil"),
                      "Reduce Motion makes the lift instant, the same as a record row")
    }

    // MARK: - The search field gets its own row

    func testTheSettingsSearchSitsOnItsOwnRow() throws {
        let settings = try sourceText("Sources/SettingsView.swift")
        let block = try self.block(settings,
                                   from: "if !history.records.isEmpty || !vm.nativeExtensions.isEmpty {",
                                   to: "// Progress lines under the row")
        XCTAssertTrue(block.contains("VStack(alignment: .leading, spacing: Theme.Space.sm) {"),
                      "the field and the filters stack instead of sharing one row")
        XCTAssertTrue(block.contains("OriginFilterBar(selection: $originFilter, counts: originCounts)\n                        Spacer(minLength: 0)"),
                      "the chips take the left of the second row, with the toggle to their right")
        XCTAssertTrue(block.contains(".controlSize(.small)\n                            .fixedSize()"),
                      "the toggle keeps its width so its label is never cut")
        // The old single-row shape put the field and the five chips in one HStack.
        XCTAssertFalse(block.contains("TextField(t(\"search.extensions.placeholder\"), text: $query)\n                        .textFieldStyle(.glassSearch)\n                        .accessibilityLabel(t(\"search.extensions.placeholder\"))\n                    Toggle("),
                       "the search field must not share a row with the filter controls")
    }

    // MARK: - Convert Again tracks the gate it will hit

    /// The recent list's Convert Again refuses to run while a conversion, a batch
    /// or a re-sign is in flight, and the menu item used to stay enabled anyway:
    /// the click was a silent no-op. Settings and the dossier already disable the
    /// same action for the same reason.
    func testConvertAgainIsDisabledWheneverANewFlowCannotStart() throws {
        let main = try sourceText("Sources/UserModeView.swift")
        let row = try block(main, from: "private func row(_ rec: ConversionRecord)",
                            to: "/// The monitor's finding wins")
        let menu = try block(row, from: "// Converts the original source again,",
                             to: "Divider()")

        XCTAssertTrue(menu.contains("main.recent.reconvert"))
        XCTAssertTrue(menu.contains("fileExists(atPath: rec.sourcePath)"),
                      "the source still has to be on disk")
        XCTAssertTrue(menu.contains("canStartNewFlow"),
                      "the item must be disabled for the same reasons `reconvert` refuses")
    }

    // MARK: - Helpers

    private func sourceText(_ relativePath: String) throws -> String {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent(relativePath)
        return try String(contentsOf: url, encoding: .utf8)
    }

    private func block(_ text: String, from start: String, to end: String) throws -> String {
        let lower = try XCTUnwrap(text.range(of: start), "missing marker: \(start)")
        let upper = try XCTUnwrap(text.range(of: end, range: lower.upperBound..<text.endIndex),
                                  "missing marker: \(end)")
        return String(text[lower.lowerBound..<upper.lowerBound])
    }
}
