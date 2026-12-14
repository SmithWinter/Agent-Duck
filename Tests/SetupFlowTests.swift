import XCTest
@testable import Vibeduck

/// The setup checklist's decisions: which steps a Mac gets, what counts as done,
/// which step opens first, and when setup ends. Every collaborator is injected, so
/// nothing here launches a tool, reads a browser's folder, or writes the real
/// defaults domain.
final class SetupFlowTests: XCTestCase {
    /// The answers the checks hand back. A class so a test can adjust one field
    /// after the defaults are in place, and so the closures can capture it.
    private final class Answers: @unchecked Sendable {
        var readiness = ConvertReadiness.Snapshot(engineReady: true,
                                                  templateState: .ok,
                                                  codesignReady: true)
        var xcode: CLIRunner.XcodeStatus = .ready
        var teams: [SigningAccount.Team] = []
        var appleAccount = false
        var hasBrowsers = false
        var storeButton = false
        var blocked: [ChromiumBrowser] = []
    }

    /// The checks a test can adjust after the flow is built, and the record of what
    /// the flow asked for — in the order it asked, so the handover from the import
    /// sheet to the briefing is a fact rather than a delay in the source.
    @MainActor
    private final class Events {
        var names: [String] = []
        var scheduled: [(delay: TimeInterval, work: @MainActor () -> Void)] = []

        /// Runs what the flow has scheduled so far, in order.
        func runScheduled() {
            let pending = scheduled
            scheduled = []
            for entry in pending { entry.work() }
        }
    }

    @MainActor
    private func makeFlow(_ answers: Answers, events: Events? = nil) -> SetupFlow {
        let events = events ?? Events()
        // Its own defaults domain per test, so the done flag and the store-button
        // prompt never touch the running app's.
        let suite = "setup-flow-tests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        addTeardownBlock { defaults.removePersistentDomain(forName: suite) }
        return SetupFlow(
            defaults: defaults,
            readiness: { answers.readiness },
            toolchain: {
                ToolchainProbe.Snapshot(xcode: answers.xcode,
                                        teams: answers.teams,
                                        xcodeAccountPresent: answers.appleAccount)
            },
            blockedBrowsers: { answers.blocked },
            hasBrowsers: { answers.hasBrowsers },
            storeButtonReady: { answers.storeButton },
            refreshSigningTeams: {},
            refreshStoreButton: {},
            presentImport: { events.names.append("import") },
            presentIntro: { events.names.append("intro") },
            schedule: { delay, work in events.scheduled.append((delay, work)) }
        )
    }

    // MARK: - What happens after setup

    /// The welcome screen's Import from Chrome opens a sheet; the briefing used to
    /// be scheduled half a second later regardless, so a first-run user got a
    /// window on top of the list they had just asked for.
    @MainActor
    func testFinishingWithImportHoldsTheBriefingUntilTheSheetCloses() {
        let events = Events()
        let flow = makeFlow(Answers(), events: events)

        flow.finish(openImport: true)
        events.runScheduled()

        XCTAssertEqual(events.names, ["import"], "the import sheet opens first")

        flow.importClosed()
        events.runScheduled()
        XCTAssertEqual(events.names, ["import", "intro"], "the briefing follows the sheet")

        flow.importClosed()
        events.runScheduled()
        XCTAssertEqual(events.names, ["import", "intro"], "a second close shows nothing")
    }

    /// Without the import, the briefing is still the next thing after setup.
    @MainActor
    func testFinishingWithoutImportShowsTheBriefingOnItsOwn() {
        let events = Events()
        let flow = makeFlow(Answers(), events: events)

        flow.finish(openImport: false)
        events.runScheduled()

        XCTAssertEqual(events.names, ["intro"])
    }

    // MARK: - Which steps a Mac gets

    @MainActor
    func testABrowserMacGetsReadinessDiskStoreThenSigning() {
        let answers = Answers()
        answers.hasBrowsers = true

        XCTAssertEqual(makeFlow(answers).steps,
                       [.engine, .diskAccess, .storeButton, .signing])
    }

    /// Readiness is the one step no Mac can do without, and signing is the one
    /// nothing else waits on, so it goes last.
    @MainActor
    func testAMacWithoutABrowserSkipsDiskAccessAndStillEndsOnSigning() {
        let flow = makeFlow(Answers())

        XCTAssertEqual(flow.steps, [.engine, .storeButton, .signing])
        XCTAssertFalse(flow.canImport)
    }

    @MainActor
    func testTheWelcomeScreenOffersImportOnlyWithABrowserToRead() {
        let answers = Answers()
        answers.hasBrowsers = true

        XCTAssertTrue(makeFlow(answers).canImport)
    }

    // MARK: - What counts as done

    @MainActor
    func testTheReadinessRowIsDoneOnlyWhenThisInstallCanConvert() async {
        let healthy = makeFlow(Answers())
        await healthy.refreshNow()
        XCTAssertTrue(healthy.isDone(.engine))

        let answers = Answers()
        answers.readiness = ConvertReadiness.Snapshot(engineReady: false,
                                                      templateState: .ok,
                                                      codesignReady: true)
        let broken = makeFlow(answers)
        await broken.refreshNow()
        XCTAssertFalse(broken.isDone(.engine))
        XCTAssertFalse(broken.readiness?.isReady ?? true)
    }

    @MainActor
    func testTheSigningRowIsDoneOnlyOnceATeamCanSign() async {
        let signedOut = makeFlow(Answers())
        await signedOut.refreshNow()
        XCTAssertEqual(signedOut.account, .signedOut)
        XCTAssertFalse(signedOut.isDone(.signing))

        // An Apple ID without a certificate is the state the button exists for,
        // and it is not done.
        let answers = Answers()
        answers.appleAccount = true
        let half = makeFlow(answers)
        await half.refreshNow()
        XCTAssertEqual(half.account, .needsCertificate)
        XCTAssertFalse(half.isDone(.signing))

        let signed = Answers()
        signed.teams = [SigningAccount.Team(id: "TEAMID", account: nil)]
        let done = makeFlow(signed)
        await done.refreshNow()
        XCTAssertEqual(done.account, .signedIn)
        XCTAssertTrue(done.isDone(.signing))
    }

    @MainActor
    func testTheDiskRowIsDoneWhenNoBrowserIsBlocked() async {
        let allowed = makeFlow(Answers())
        await allowed.readDiskAccess()
        XCTAssertEqual(allowed.blockedBrowsers?.isEmpty, true)
        XCTAssertTrue(allowed.isDone(.diskAccess))

        let answers = Answers()
        answers.blocked = [.chrome, .edge]
        let blocked = makeFlow(answers)
        await blocked.readDiskAccess()
        XCTAssertEqual(blocked.blockedBrowsers, [.chrome, .edge])
        XCTAssertFalse(blocked.isDone(.diskAccess))
    }

    @MainActor
    func testTheStoreRowFollowsTheExtensionsHeartbeat() {
        XCTAssertFalse(makeFlow(Answers()).isDone(.storeButton))

        let answers = Answers()
        answers.storeButton = true
        XCTAssertTrue(makeFlow(answers).isDone(.storeButton))
    }

    // MARK: - Which step opens first

    /// A broken install is the first thing a new user is told about, so setup
    /// opens on the readiness row and stays there.
    @MainActor
    func testPreparingOpensTheReadinessRowWhenTheInstallIsBroken() async {
        let answers = Answers()
        answers.readiness = ConvertReadiness.Snapshot(engineReady: true,
                                                      templateState: .missing,
                                                      codesignReady: true)
        let flow = makeFlow(answers)
        flow.start()
        await flow.refreshNow()

        XCTAssertFalse(flow.preparing)
        XCTAssertEqual(flow.step, .engine)
        XCTAssertFalse(flow.showingWelcome)
    }

    /// Done steps are skipped: with access already allowed and the store button
    /// already on, the first thing left is signing.
    @MainActor
    func testPreparingSkipsTheStepsThatAlreadyNeedNothing() async {
        let answers = Answers()
        answers.blocked = []
        answers.storeButton = true
        let flow = makeFlow(answers)
        await flow.readDiskAccess()
        flow.start()
        await flow.refreshNow()

        XCTAssertEqual(flow.step, .signing)
        XCTAssertFalse(flow.showingWelcome)
    }

    @MainActor
    func testEverythingDoneGoesStraightToTheWelcomeScreen() async {
        let answers = Answers()
        answers.blocked = []
        answers.storeButton = true
        answers.teams = [SigningAccount.Team(id: "TEAMID", account: nil)]
        let flow = makeFlow(answers)
        await flow.readDiskAccess()
        flow.start()
        await flow.refreshNow()

        XCTAssertTrue(flow.showingWelcome)
    }

    @MainActor
    func testMovingPastTheLastStepShowsTheWelcomeScreen() async {
        let answers = Answers()
        answers.blocked = []
        answers.storeButton = true
        answers.teams = [SigningAccount.Team(id: "TEAMID", account: nil)]
        let flow = makeFlow(answers)
        await flow.readDiskAccess()
        await flow.refreshNow()

        flow.select(.signing)
        flow.next()

        XCTAssertTrue(flow.showingWelcome)
    }

    /// Signing is optional, so a Mac with nothing left but signing still finishes
    /// setup instead of blocking on it.
    @MainActor
    func testSkippingTheLastStepEndsSetupWithoutSigning() async {
        let answers = Answers()
        answers.blocked = []
        answers.storeButton = true
        let flow = makeFlow(answers)
        await flow.readDiskAccess()
        flow.start()
        await flow.refreshNow()

        XCTAssertEqual(flow.step, .signing)
        XCTAssertFalse(flow.isDone(.signing))

        flow.next()

        XCTAssertTrue(flow.showingWelcome)
    }
}
