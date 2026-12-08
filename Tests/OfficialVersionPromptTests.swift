import XCTest
@testable import Vibeduck

/// The official-version question must never stay set when no sheet shows it: a set
/// question blocks every pick, drop and store install until relaunch. These tests drive
/// the drop decision directly. The host app's own main window may show a question, so a
/// test never waits on the sheet to appear or stay away.
@MainActor
final class OfficialVersionPromptTests: XCTestCase {
    /// A Chrome id with a row in the official-version table.
    private let officialId = "aeblfdkhhhdcdjpifhhbdiojplfjncoa"
    /// Another row, so a second ask can be told apart.
    private let adBlock = "gighmmpiobklfepjocnamgkkbiglidom"
    /// A syntactically valid Chrome id with no row.
    private let unknownId = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"

    private var seamRoot: URL?
    private var seamSuite: String?

    override func tearDown() {
        OfficialVersionPrompt.shared.question = nil
        if let seamSuite {
            UserDefaults.standard.removePersistentDomain(forName: seamSuite)
        }
        if let seamRoot {
            try? FileManager.default.removeItem(at: seamRoot)
        }
    }

    func testQuestionNeverShownIsDroppedWithoutConverting() throws {
        var converted = false
        OfficialVersionPrompt.shared.checkBeforeStoreInstall(chromeId: officialId) { converted = true }
        let question = try XCTUnwrap(OfficialVersionPrompt.shared.question)

        XCTAssertTrue(OfficialVersionPrompt.shared.dropIfUnshown(question.id))

        XCTAssertNil(OfficialVersionPrompt.shared.question, "an unshown question kept the window blocked")
        XCTAssertFalse(converted, "an install converted without its question being answered")
    }

    func testQuestionThatIsShownIsKept() throws {
        OfficialVersionPrompt.shared.checkBeforeStoreInstall(chromeId: officialId) {}
        let question = try XCTUnwrap(OfficialVersionPrompt.shared.question)
        OfficialVersionPrompt.shared.questionPresented(question.id)

        XCTAssertFalse(OfficialVersionPrompt.shared.dropIfUnshown(question.id))
        XCTAssertEqual(OfficialVersionPrompt.shared.question?.id, question.id,
                       "a question that was shown was dropped anyway")
    }

    func testAnOlderQuestionCannotDropTheCurrentOne() throws {
        OfficialVersionPrompt.shared.checkBeforeStoreInstall(chromeId: officialId) {}
        let current = try XCTUnwrap(OfficialVersionPrompt.shared.question)

        XCTAssertFalse(OfficialVersionPrompt.shared.dropIfUnshown(UUID()))
        XCTAssertEqual(OfficialVersionPrompt.shared.question?.id, current.id)
    }

    func testInstallWithNoOfficialVersionConvertsAtOnce() {
        var converted = false
        OfficialVersionPrompt.shared.checkBeforeStoreInstall(chromeId: "abcdefghijklmnopabcdefghijklmnop") {
            converted = true
        }
        XCTAssertTrue(converted)
        XCTAssertNil(OfficialVersionPrompt.shared.question)
    }

    // MARK: - The local Convert button's gate

    /// A fresh instance per local test: the asked-set is per session, and the
    /// shared singleton's asked-set is the real app's, not a fixture.
    private func localAsk(prompt: OfficialVersionPrompt, chromeId: String?,
                           file: StaticString = #filePath, line: UInt = #line) -> (asked: Bool, converted: Bool) {
        var converted = false
        prompt.checkBeforeLocalConvert(chromeId: chromeId) { converted = true }
        let asked = prompt.question != nil
        if asked {
            XCTAssertFalse(converted, "a question means the conversion is still waiting", file: file, line: line)
        } else {
            XCTAssertTrue(converted, "without a question the conversion runs at once", file: file, line: line)
        }
        return (asked, converted)
    }

    func testLocalUnknownChromeIdConvertsStraightAway() {
        let prompt = OfficialVersionPrompt()
        let result = localAsk(prompt: prompt, chromeId: unknownId)
        XCTAssertFalse(result.asked)
        XCTAssertTrue(result.converted)
        XCTAssertNil(prompt.question)
    }

    func testLocalNilChromeIdConvertsStraightAway() {
        let prompt = OfficialVersionPrompt()
        let result = localAsk(prompt: prompt, chromeId: nil)
        XCTAssertFalse(result.asked)
        XCTAssertTrue(result.converted)
        XCTAssertNil(prompt.question)
    }

    func testLocalKnownChromeIdAsksBeforeConverting() {
        let prompt = OfficialVersionPrompt()
        let first = localAsk(prompt: prompt, chromeId: officialId)
        XCTAssertTrue(first.asked)
        XCTAssertFalse(first.converted)
        // Answering "convert anyway" is what carries the flow forward.
        prompt.question?.convert()
        // The sheet's close drops the question; the conversion already ran.
        prompt.question = nil
    }

    func testLocalAnsweredExtensionConvertsWithoutAskingAgain() {
        let prompt = OfficialVersionPrompt()
        _ = localAsk(prompt: prompt, chromeId: officialId)
        prompt.question?.convert()
        prompt.question = nil
        let second = localAsk(prompt: prompt, chromeId: officialId)
        XCTAssertFalse(second.asked)
        XCTAssertTrue(second.converted)
    }

    func testLocalAnotherExtensionStillAsks() {
        let prompt = OfficialVersionPrompt()
        _ = localAsk(prompt: prompt, chromeId: officialId)
        prompt.question?.convert()
        prompt.question = nil
        let second = localAsk(prompt: prompt, chromeId: adBlock)
        XCTAssertTrue(second.asked)
        XCTAssertFalse(second.converted)
    }

    /// A click while an ask is up used to be dropped: the button did nothing at
    /// all, which reads as broken when the window is behind another app and the
    /// click came from a menu command or a shortcut. It still must not convert
    /// behind the open question, and must not replace it — it brings it forward.
    func testSecondClickBringsThePendingQuestionForward() {
        var reveals = 0
        let prompt = OfficialVersionPrompt(revealWindow: { reveals += 1 })
        _ = localAsk(prompt: prompt, chromeId: officialId)
        let before = prompt.question?.id

        let second = localAsk(prompt: prompt, chromeId: adBlock)

        XCTAssertFalse(second.converted, "a click must not convert behind the open question")
        XCTAssertEqual(prompt.question?.id, before, "a click must not replace the open question")
        XCTAssertEqual(reveals, 1, "the click puts the open question back in front of the user")
        // Tidiness: retire the ask so the deadline task has nothing to find.
        prompt.question = nil
    }

    /// The reveal happens only when there is a question to show; a first click that
    /// asks one of its own is already in the window the user clicked in.
    func testAFirstClickDoesNotAskForTheWindow() {
        var reveals = 0
        let prompt = OfficialVersionPrompt(revealWindow: { reveals += 1 })

        _ = localAsk(prompt: prompt, chromeId: officialId)

        XCTAssertEqual(reveals, 0, "the first click asks from the window it was made in")
        prompt.question = nil
    }

    // MARK: - The store and local gates share one session memory

    func testStoreAskSeedsTheSessionMemoryForTheButton() {
        let prompt = OfficialVersionPrompt()
        prompt.checkBeforeStoreInstall(chromeId: officialId) {}
        prompt.question = nil
        // The button click after a store confirm must not re-ask.
        let after = localAsk(prompt: prompt, chromeId: officialId)
        XCTAssertFalse(after.asked)
        XCTAssertTrue(after.converted)
    }

    func testStoreFlowKeepsAskingPerClick() {
        let prompt = OfficialVersionPrompt()
        prompt.checkBeforeStoreInstall(chromeId: officialId) {}
        XCTAssertNotNil(prompt.question)
        prompt.question = nil
        // The store path reads no memory: every store click asks again.
        prompt.checkBeforeStoreInstall(chromeId: officialId) {}
        XCTAssertNotNil(prompt.question)
        prompt.question = nil
    }

    /// A store click that arrives while a question is up used to replace it. The
    /// conversion the first question was holding then never ran: no log, no alert,
    /// the card stuck at idle. The new install goes ahead instead.
    func testStoreClickDoesNotSwallowAPendingQuestion() {
        let prompt = OfficialVersionPrompt()
        var firstConverted = false
        prompt.checkBeforeStoreInstall(chromeId: officialId) { firstConverted = true }
        let pending = prompt.question?.id
        var secondConverted = false

        prompt.checkBeforeStoreInstall(chromeId: adBlock) { secondConverted = true }

        XCTAssertEqual(prompt.question?.id, pending, "the pending question was replaced")
        XCTAssertTrue(secondConverted, "the second install was dropped instead of converting")
        XCTAssertFalse(firstConverted, "the pending question's conversion ran without an answer")
        prompt.question = nil
    }

    /// The guard must not stop the store path from asking when nothing is pending.
    func testStoreClickStillAsksWhenNothingIsPending() {
        let prompt = OfficialVersionPrompt()
        var converted = false

        prompt.checkBeforeStoreInstall(chromeId: officialId) { converted = true }

        XCTAssertNotNil(prompt.question)
        XCTAssertFalse(converted)
        prompt.question = nil
    }

    func testDroppedUnshownLocalAskConvertsOnTheNextClick() {
        let prompt = OfficialVersionPrompt()
        prompt.checkBeforeLocalConvert(chromeId: officialId) {}
        let question = prompt.question
        // A question that never shows is dropped; the flow it guarded may not
        // start behind the user's back, and the ask was booked either way.
        XCTAssertTrue(prompt.dropIfUnshown(question?.id ?? UUID()))
        XCTAssertNil(prompt.question)
        let second = localAsk(prompt: prompt, chromeId: officialId)
        XCTAssertFalse(second.asked)
        XCTAssertTrue(second.converted)
    }

    // MARK: - The button's seam through the view model

    /// The same fake shape the queue flow tests use, the pair this seam needs:
    /// record the run, exit zero.
    private final class SeamEngine: ConversionEngine, @unchecked Sendable {
        func run(args: [String],
                 onLine: @escaping (String) -> Void,
                 onExit: @escaping (Int32) -> Void) throws {
            DispatchQueue.main.async { onExit(0) }
        }
        func cancel() {}
    }

    private func makeViewModel() throws -> ConverterViewModel {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("official-prompt-vm-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        seamRoot = root
        let suite = "official-prompt-vm-\(UUID().uuidString)"
        seamSuite = suite
        let defaults = UserDefaults(suiteName: suite) ?? .standard
        let history = ConversionHistory(store: HistoryStore(root: root.appendingPathComponent("history", isDirectory: true)),
                                        defaults: defaults)
        let probe = ToolchainProbe(measure: {
            ToolchainProbe.Snapshot(xcode: .ready, teams: [], xcodeAccountPresent: true)
        })
        return ConverterViewModel(history: history, engine: SeamEngine(), lease: CLILease(), probe: probe)
    }

    /// A missing input path makes `userConvert` fail at its own input guard,
    /// which is precisely what proves the click reached it: phase lands failed
    /// and the question is gone.
    private func clickConvertAndSettle(vm: ConverterViewModel, file: StaticString = #filePath, line: UInt = #line) async {
        vm.userConvertWithOfficialCheck()
        for _ in 0..<200 { await Task.yield() }
    }

    func testButtonAsksForAnExtensionWithAnOfficialVersion() async throws {
        let vm = try makeViewModel()
        // Not `officialId`: the shared singleton picks that up in earlier
        // store tests, and the ask-once memory is per session and correct to
        // stay silent then. This row, only ever asked through fresh instances,
        // keeps the shared prompt clean for the path under test.
        vm.pendingStoreId = adBlock
        vm.options.inputPath = "/definitely-not-there-\(UUID().uuidString)"
        await clickConvertAndSettle(vm: vm)
        let question = try XCTUnwrap(OfficialVersionPrompt.shared.question,
                                     "a known extension must ask before converting")
        XCTAssertFalse(vm.hasActiveAttempt, "nothing may run while the question is up")
        question.convert()
        OfficialVersionPrompt.shared.question = nil
        for _ in 0..<200 { await Task.yield() }
        XCTAssertEqual(vm.phase, .failed, "answering must let the conversion run")
    }

    func testButtonConvertsAtOnceForAnUnknownExtension() async throws {
        let vm = try makeViewModel()
        vm.pendingStoreId = unknownId
        vm.options.inputPath = "/definitely-not-there-\(UUID().uuidString)"
        await clickConvertAndSettle(vm: vm)
        XCTAssertNil(OfficialVersionPrompt.shared.question,
                     "no table row means no question, the conversion goes straight through")
        XCTAssertEqual(vm.phase, .failed, "the conversion ran and failed at the missing input")
    }

    func testButtonConvertsAtOnceWithoutAnIdentity() async throws {
        let vm = try makeViewModel()
        vm.pendingStoreId = nil
        vm.options.inputPath = "/definitely-not-there-\(UUID().uuidString)"
        await clickConvertAndSettle(vm: vm)
        XCTAssertNil(OfficialVersionPrompt.shared.question,
                     "an unreadable manifest must never hold the button hostage")
        XCTAssertEqual(vm.phase, .failed, "the conversion ran and failed at the missing input")
    }
}
