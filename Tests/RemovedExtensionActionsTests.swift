import XCTest
@testable import Vibeduck

/// The rules behind the Convert Again / Remove pair a removed record offers. Pure,
/// so they are pinned without rendering the dossier sheet or the row menu.
final class RemovedExtensionActionsTests: XCTestCase {
    /// The app was deleted outside this app: the row menu and the dossier both
    /// offer Convert Again, and the dossier also offers Remove.
    func testARecordWhoseAppWasDeletedIsRemovedExternally() {
        XCTAssertTrue(RemovedExtensionActions.isRemoved(installedPath: "/Applications/Alpha.app",
                                                        appExists: false))
    }

    /// A record that never installed has no app to be missing, so it is not this
    /// case: it keeps Reveal and Re-sign, and offers no Convert Again.
    func testARecordThatNeverInstalledIsNotRemovedExternally() {
        XCTAssertFalse(RemovedExtensionActions.isRemoved(installedPath: nil, appExists: false))
    }

    /// The app is still on disk: an ordinary installed row, unchanged.
    func testARecordWhoseAppIsOnDiskIsNotRemovedExternally() {
        XCTAssertFalse(RemovedExtensionActions.isRemoved(installedPath: "/Applications/Alpha.app",
                                                         appExists: true))
    }

    /// Convert Again rebuilds from the archived source in a free run lane.
    func testConvertAgainNeedsTheSourceAndAnIdleRunLane() {
        XCTAssertTrue(RemovedExtensionActions.canReconvert(sourceExists: true, isBusy: false))
        XCTAssertFalse(RemovedExtensionActions.canReconvert(sourceExists: false, isBusy: false),
                       "a recovered record points at a source that never exists")
        XCTAssertFalse(RemovedExtensionActions.canReconvert(sourceExists: true, isBusy: true),
                       "a re-sign or a conversion already owns the bundles")
    }
}
