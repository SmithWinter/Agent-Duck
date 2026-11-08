import XCTest
@testable import Vibeduck

/// The Web Store strings the sheets, the paste confirmation and the download notices
/// show. Each one must exist for both the standard and the agent table.
@MainActor
final class WebStoreCopyTests: XCTestCase {
    func testEveryWebStoreStringHasStandardAndAgentCopy() {
        let keys = [
            "main.webstore.button",
            "webstore.error.invalid",
            "webstore.error.busy",
            "webstore.error.presentation",
            "webstore.confirm.title",
            "webstore.confirm.install",
            "webstore.download.title",
            "webstore.download.cancelled",
            "webstore.download.failed.title",
            "webstore.download.blocked",
            "webstore.notice.ok",
        ]
        for key in keys {
            XCTAssertNotNil(CopyTables.lookup(key, table: CopyTables.standard), "no standard copy for \(key)")
            XCTAssertNotNil(CopyTables.lookup(key, table: CopyTables.agent), "no agent copy for \(key)")
        }
    }

    func testConfirmationNamesTheExtensionId() {
        let id = "cjpalhdlnbpafiamejdnhcphjbkeiagm"
        for mode in [AppMode.standard, AppMode.agent] {
            let text = Vibeduck.copy("webstore.confirm.title", mode: mode, args: [NSString(string: id)])
            XCTAssertTrue(text.contains(id), "the confirmation does not name the id in \(mode)")
        }
    }
}
