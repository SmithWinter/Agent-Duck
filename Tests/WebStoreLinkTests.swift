import XCTest
@testable import Vibeduck

/// Pins how a pasted, dropped or typed Chrome Web Store address becomes an
/// extension id. Pure parsing: no network and no conversion.
final class WebStoreLinkTests: XCTestCase {
    private let validId = "cjpalhdlnbpafiamejdnhcphjbkeiagm"

    private func parsed(_ raw: String, file: StaticString = #filePath, line: UInt = #line) throws -> WebStoreLink {
        try XCTUnwrap(try? WebStoreLink.parse(raw).get(), "expected \(raw) to parse", file: file, line: line)
    }

    private func failure(_ raw: String) -> WebStoreLink.ParseError? {
        if case let .failure(error) = WebStoreLink.parse(raw) { return error }
        return nil
    }

    // MARK: - Accepted forms

    func testStoreLinkYieldsIdAndSlugHint() throws {
        let link = try parsed("https://chromewebstore.google.com/detail/ublock-origin/\(validId)")
        XCTAssertEqual(link.id.rawValue, validId)
        XCTAssertEqual(link.nameHint, "ublock-origin")
    }

    func testStoreLinkWithoutSchemeIsAccepted() throws {
        let link = try parsed("chromewebstore.google.com/detail/ublock-origin/\(validId)")
        XCTAssertEqual(link.id.rawValue, validId)
    }

    func testLegacyChromeWebStoreLinkIsAccepted() throws {
        let link = try parsed("https://chrome.google.com/webstore/detail/ublock-origin/\(validId)")
        XCTAssertEqual(link.id.rawValue, validId)
        XCTAssertEqual(link.nameHint, "ublock-origin")
    }

    func testWwwPrefixedHostIsAccepted() throws {
        let link = try parsed("https://www.chrome.google.com/webstore/detail/ublock-origin/\(validId)")
        XCTAssertEqual(link.id.rawValue, validId)
    }

    func testDetailLinkWithoutSlugHasNoNameHint() throws {
        let link = try parsed("https://chrome.google.com/webstore/detail/\(validId)")
        XCTAssertEqual(link.id.rawValue, validId)
        XCTAssertNil(link.nameHint)
    }

    func testBareIdIsAccepted() throws {
        let link = try parsed(validId)
        XCTAssertEqual(link.id.rawValue, validId)
        XCTAssertNil(link.nameHint)
    }

    func testSurroundingWhitespaceIsTrimmed() throws {
        XCTAssertEqual(try parsed("  \(validId)\n").id.rawValue, validId)
        XCTAssertEqual(try parsed("\t https://chromewebstore.google.com/detail/x/\(validId) ").id.rawValue, validId)
    }

    func testExtraSegmentsAfterTheIdAreIgnored() throws {
        let link = try parsed("https://chromewebstore.google.com/detail/ublock-origin/\(validId)/reviews")
        XCTAssertEqual(link.id.rawValue, validId)
        XCTAssertEqual(link.nameHint, "ublock-origin")
    }

    func testQueryAndFragmentAreIgnored() throws {
        let link = try parsed("https://chromewebstore.google.com/detail/ublock-origin/\(validId)?hl=vi&utm_source=x#reviews")
        XCTAssertEqual(link.id.rawValue, validId)
    }

    func testIdInsideAQueryParameterIsNotUsed() {
        XCTAssertEqual(failure("https://chromewebstore.google.com/detail/ublock-origin?id=\(validId)"), .invalid)
    }

    func testSlugIsCleanedForFileUse() throws {
        XCTAssertEqual(try parsed("https://chromewebstore.google.com/detail/.hidden/\(validId)").nameHint, "hidden")
        XCTAssertEqual(try parsed("https://chromewebstore.google.com/detail/%2e%2e/\(validId)").nameHint,
                       SafeName.fallback)
    }

    // MARK: - Rejected forms

    func testUppercaseIdIsRejectedBareAndInAURL() {
        let upper = validId.uppercased()
        XCTAssertEqual(failure(upper), .invalid)
        XCTAssertEqual(failure("https://chromewebstore.google.com/detail/ublock-origin/\(upper)"), .invalid)
    }

    func testWrongLengthIsRejected() {
        let short = String(validId.dropLast())
        let long = validId + "a"
        XCTAssertEqual(failure(short), .invalid)
        XCTAssertEqual(failure(long), .invalid)
        XCTAssertEqual(failure("https://chromewebstore.google.com/detail/x/\(short)"), .invalid)
        XCTAssertEqual(failure("https://chromewebstore.google.com/detail/x/\(long)"), .invalid)
    }

    func testIdOutsideTheLetterRangeIsRejected() {
        XCTAssertEqual(failure(String(repeating: "q", count: 32)), .invalid)
        XCTAssertEqual(failure("https://chromewebstore.google.com/detail/x/" + String(repeating: "z", count: 32)),
                       .invalid)
    }

    func testOtherHostsAreNotWebStore() {
        XCTAssertEqual(failure("https://example.com/detail/ublock-origin/\(validId)"), .notWebStore)
        XCTAssertEqual(failure("https://chromewebstore.google.com.example.com/detail/x/\(validId)"), .notWebStore)
        XCTAssertEqual(failure("https://example.com/?ref=chromewebstore.google.com/detail/x/\(validId)"), .notWebStore)
        XCTAssertEqual(failure("ftp://chromewebstore.google.com/detail/x/\(validId)"), .notWebStore)
    }

    func testMissingIdIsInvalid() {
        XCTAssertEqual(failure("https://chromewebstore.google.com/detail/"), .invalid)
        XCTAssertEqual(failure("https://chromewebstore.google.com/detail/ublock-origin"), .invalid)
        XCTAssertEqual(failure("https://chrome.google.com/webstore/detail/"), .invalid)
        XCTAssertEqual(failure("https://chrome.google.com/webstore/detail/ublock-origin"), .invalid)
    }

    func testStorePathWithoutDetailIsInvalid() {
        XCTAssertEqual(failure("https://chromewebstore.google.com/category/extensions/productivity"), .invalid)
        XCTAssertEqual(failure("https://chrome.google.com/webstore/category/extensions"), .invalid)
    }

    func testEmptyInputIsEmpty() {
        XCTAssertEqual(failure(""), .empty)
        XCTAssertEqual(failure("   \n"), .empty)
    }

    func testTextThatIsNeitherAddressNorIdIsInvalid() {
        XCTAssertEqual(failure("hello world"), .invalid)
        XCTAssertEqual(failure("cjpalhdlnb pafiamejdnhcphjbkeiagm"), .invalid)
    }

    // MARK: - Helpers

    func testLooksLikeAddressSeparatesUrlsFromIds() {
        XCTAssertTrue(WebStoreLink.looksLikeAddress("chromewebstore.google.com/detail/x/y"))
        XCTAssertTrue(WebStoreLink.looksLikeAddress("https://example.com"))
        XCTAssertFalse(WebStoreLink.looksLikeAddress(validId))
    }

    func testRefusalsHaveTheirCopy() {
        XCTAssertNil(WebStoreLink.ParseError.empty.messageKey)
        XCTAssertEqual(WebStoreLink.ParseError.notWebStore.messageKey, DropRejection.webAddress.messageKey)
        XCTAssertEqual(WebStoreLink.ParseError.invalid.messageKey, "webstore.error.invalid")
    }
}

/// Retry routing for a failed store download. The retry must download the same
/// store extension again, and only a new input or a reset may end that routing.
@MainActor
final class WebStoreRetryRoutingTests: XCTestCase {
    private var root: URL!
    private var suiteName: String!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("web-store-retry-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        suiteName = "web-store-retry-\(UUID().uuidString)"
    }

    override func tearDownWithError() throws {
        WebStoreDownloadState.shared.setDownloading(false)
        OfficialVersionPrompt.shared.question = nil
        UserDefaults.standard.removePersistentDomain(forName: suiteName)
        try? FileManager.default.removeItem(at: root)
    }

    /// A view model on a temporary history and engine folder. Nothing runs, so
    /// only the routing state is exercised.
    private func makeViewModel() throws -> ConverterViewModel {
        let store = HistoryStore(root: root.appendingPathComponent("history", isDirectory: true))
        let history = ConversionHistory(store: store, defaults: try XCTUnwrap(UserDefaults(suiteName: suiteName)))
        let updater = CLIUpdater(cliDir: root.appendingPathComponent("cli", isDirectory: true))
        return ConverterViewModel(history: history, updater: updater)
    }

    private func storeRequest() throws -> ConverterViewModel.StoreRequest {
        let id = try XCTUnwrap(ChromeExtensionID("cjpalhdlnbpafiamejdnhcphjbkeiagm"))
        return ConverterViewModel.StoreRequest(id: id, name: "uBlock Origin")
    }

    func testFailedStoreDownloadTryAgainRetriesTheDownload() throws {
        let vm = try makeViewModel()
        let request = try storeRequest()

        vm.failStoreDownload(request, summary: "The network is down.")

        XCTAssertEqual(vm.phase, .failed)
        XCTAssertEqual(vm.retryAction, .storeDownload(request))
    }

    func testResetEndsStoreDownloadRouting() throws {
        let vm = try makeViewModel()
        vm.failStoreDownload(try storeRequest(), summary: "The network is down.")

        vm.resetUserFlow()

        XCTAssertNil(vm.lastStoreRequest)
        XCTAssertEqual(vm.retryAction, .chooseFile)
    }

    func testPickingAnInputEndsStoreDownloadRouting() throws {
        let vm = try makeViewModel()
        vm.failStoreDownload(try storeRequest(), summary: "The network is down.")
        let folder = root.appendingPathComponent("picked", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

        vm.selectInput(path: folder.path)

        XCTAssertNil(vm.lastStoreRequest)
        XCTAssertEqual(vm.retryAction, .rerun)
    }

    // MARK: - Pick gate

    func testStoreDownloadBlocksNewPicksUntilItEnds() throws {
        let vm = try makeViewModel()
        XCTAssertTrue(vm.canPickInput)

        WebStoreDownloadState.shared.setDownloading(true)
        XCTAssertTrue(vm.isBusy)
        XCTAssertFalse(vm.canPickInput, "a pick made during a download would be overwritten by its completion")

        WebStoreDownloadState.shared.setDownloading(false)
        XCTAssertFalse(vm.isBusy)
        XCTAssertTrue(vm.canPickInput)
    }

    func testPendingOfficialVersionQuestionBlocksNewPicks() throws {
        let vm = try makeViewModel()
        let alternative = SafariAlternative(name: "Example", url: URL(string: "https://example.com/")!)
        OfficialVersionPrompt.shared.question = OfficialVersionPrompt.Question(alternative: alternative, convert: {})

        XCTAssertFalse(vm.canPickInput)

        OfficialVersionPrompt.shared.question = nil
        XCTAssertTrue(vm.canPickInput)
    }
}
