import SwiftUI
import AppKit
import Combine

/// One extension waiting in a batch.
struct QueueItem: Identifiable {
    enum Status: Equatable {
        case pending, preparing, converting
        case done
        case failed(String)
        case skipped(String)

        var isFinished: Bool {
            switch self {
            case .done, .failed, .skipped: return true
            default: return false
            }
        }

        var isFailed: Bool {
            if case .failed = self { return true }
            return false
        }

        /// The item is being worked on right now.
        var isBusy: Bool {
            switch self {
            case .preparing, .converting: return true
            default: return false
            }
        }
    }

    let id = UUID()
    var name: String
    var iconPNG: Data?
    /// Produces the file or folder to convert. Runs off the main thread, so it
    /// can download from the store or copy out of a browser profile.
    var prepare: () async throws -> URL
    /// Stamped on the history record so auto-update and the store page's
    /// Remove button work for the result.
    var storeId: String?
    /// Chrome extension id, when known. Lets settings come along.
    var chromeId: String?
    /// The browser profile to take settings from; nil searches every profile.
    var settingsProfile: BrowserProfile?
    var status: Status = .pending
    /// False for an item that can never succeed as queued, such as a refused drop or a
    /// link. Retry Failed leaves it failed.
    var retryable = true
    var installedPath: String?
    /// The log of this item's own run (or the reason it never started), kept so a
    /// failed row can show what went wrong after the next item has started.
    var log: [String] = []

    init(name: String, iconPNG: Data? = nil, storeId: String? = nil, chromeId: String? = nil,
         settingsProfile: BrowserProfile? = nil, prepare: @escaping () async throws -> URL) {
        self.name = name
        self.iconPNG = iconPNG
        self.storeId = storeId
        self.chromeId = chromeId
        self.settingsProfile = settingsProfile
        self.prepare = prepare
    }

    /// A file already on disk.
    static func file(_ url: URL) -> QueueItem {
        let info = ExtensionInspector.inspectSync(path: url.path)
        return QueueItem(name: info?.name ?? url.deletingPathExtension().lastPathComponent,
                         iconPNG: info?.icon?.pngData(),
                         chromeId: ExtensionIdentity.chromeId(forSource: url.path)) { url }
    }
}

/// Runs a list of conversions one after another through the same one-tap flow
/// a single drop uses, so signing and history all behave the same. The CLI only
/// runs one process at a time, so this is strictly serial.
@MainActor
final class ConversionQueue: ObservableObject {
    static let shared = ConversionQueue()

    enum StopReason: Equatable {
        case needsXcode
        case cancelled
    }

    /// A batch that is waiting for the signing answer before it can start.
    private struct ParkedBatch {
        let items: [QueueItem]
        let vm: ConverterViewModel
    }

    @Published private(set) var items: [QueueItem] = []
    @Published private(set) var isRunning = false
    @Published private(set) var stopReason: StopReason?

    private weak var vm: ConverterViewModel?
    /// The signing answer a batch is waiting for before it can start or park.
    private var pendingStart: Task<Void, Never>?
    private var currentIndex: Int?
    /// The task running the current item's `prepare()` (its store download, say),
    /// so `finish` can cancel one that is still in flight.
    private var prepareTask: Task<Void, Never>?
    /// Set right before an item's attempt starts and cleared by the single
    /// `runEnded` call that ends it. An attempt counts as started from the moment
    /// `userConvert()` accepts it, through its Xcode check, so an item is never
    /// marked before its attempt has ended.
    private var expectingEnd = false
    /// New per batch. The prepare step awaits (store downloads take seconds),
    /// so a task from a stopped batch can resume after the next one started;
    /// it checks this before touching `items`.
    private var batchID = UUID()
    private var parkedBatch: ParkedBatch?
    /// The signing answer the current batch was started with. Kept after the batch
    /// ends, so Retry Failed runs under the same answer and never asks again.
    private var batchSigningAnswered = false
    /// Callers waiting for the batch to be over, woken by `batchEnded()`.
    private var batchEndWaiters: [CheckedContinuation<Void, Never>] = []

    var doneCount: Int { items.filter { $0.status == .done }.count }
    var failedCount: Int { items.filter { $0.status.isFailed }.count }
    /// Failed items Retry Failed would run again.
    var retryableFailedCount: Int { items.filter { $0.status.isFailed && $0.retryable }.count }
    var finishedCount: Int { items.filter { $0.status.isFinished }.count }
    var isFinished: Bool { !isRunning && !items.isEmpty }

    /// Whether the main window shows the batch panel. A batch is on screen while it
    /// runs, and stays once it ends so its results can be read, until `dismiss()`
    /// clears its rows. Derived from the batch's own state, so no caller has to
    /// remember to open the panel.
    var isPanelVisible: Bool { Self.panelVisible(isRunning: isRunning, itemCount: items.count) }

    /// The rule behind `isPanelVisible`, kept pure so it is testable without a batch.
    nonisolated static func panelVisible(isRunning: Bool, itemCount: Int) -> Bool {
        isRunning || itemCount > 0
    }

    /// Whether a finished batch earns the one-shot celebration burst: every item
    /// delivered, none failed. Kept pure so it is testable without a batch.
    nonisolated static func celebrates(isRunning: Bool, itemCount: Int, doneCount: Int) -> Bool {
        !isRunning && itemCount > 0 && doneCount == itemCount
    }

    /// Whether a finished batch is still owed its celebration. Set where a batch
    /// stops fully delivered. The panel is only built once the batch is over — the
    /// grid holds the column while it runs — so the signal has to outlive the view
    /// that would otherwise hold it, and wait for the panel that plays it.
    @Published private(set) var isCelebrationPending = false

    /// Takes the owed celebration, so exactly one panel plays it: a panel re-created
    /// later finds nothing pending and stays quiet. Answers false when there is none.
    func takeCelebration() -> Bool {
        guard isCelebrationPending else { return false }
        isCelebrationPending = false
        return true
    }

    /// Whether the main window shows the batch as a grid of cards, one per extension.
    /// A running batch shows each item's own state that way, so the whole batch is
    /// readable at once; once it ends the row panel takes the column back, because the
    /// results and the closing actions (Retry Failed, Open Safari, Close) live there.
    var showsWorkspaceGrid: Bool {
        Self.workspaceGridVisible(isRunning: isRunning, itemCount: items.count)
    }

    /// The rule behind `showsWorkspaceGrid`, kept pure so it is testable without a batch.
    nonisolated static func workspaceGridVisible(isRunning: Bool, itemCount: Int) -> Bool {
        isRunning && itemCount > 0
    }

    /// Whether the batch surface takes the main window's action column. `isPanelVisible`
    /// says a batch is on screen at all; past that the panel gives way while the
    /// single-run card has something of its own to show — a picked input, a run, or a
    /// store download — so work started from the window is never hidden behind finished
    /// batch rows. The exception is the Xcode gate a batch stopped at: its rows carry
    /// Retry Failed, so the panel stays until it is closed.
    ///
    /// The `idle` phase is a contract with `finish()`: it resets the view model when the
    /// batch ends, and that reset is what leaves a finished batch's rows on screen. A
    /// leftover `.done` or `.failed` phase hides the panel behind a single-run card.
    nonisolated static func panelTakesColumn(isPanelVisible: Bool,
                                             isRunning: Bool,
                                             needsXcode: Bool,
                                             phase: ConvertPhase,
                                             inputPicked: Bool,
                                             storeDownloading: Bool) -> Bool {
        guard isPanelVisible else { return false }
        if isRunning || needsXcode { return true }
        return phase == .idle && !inputPicked && !storeDownloading
    }

    /// The batch's title while it runs: what it is doing and how far it has got.
    var runningTitle: String {
        let position = min(finishedCount + 1, items.count)
        return T("queue.header.title") + " " + T("queue.progress.count", position, items.count)
    }

    /// The item the batch is working on, while it runs.
    var runningSubtitle: String {
        guard let current = items.first(where: { $0.status.isBusy }) else {
            return T("queue.status.starting")
        }
        return T("queue.subtitle.converting", current.name)
    }

    /// The batch's closing line, once it has stopped. A batch that ran to the end
    /// with failures counts what was delivered and what failed, so it never reads as
    /// a clean finish.
    var closingTitle: String {
        switch stopReason {
        case .needsXcode: return T("queue.finish.xcode")
        case .cancelled: return T("queue.finish.stopped")
        case nil:
            return failedCount > 0
                ? T("queue.finish.partial", doneCount, failedCount)
                : T("queue.finish.delivered")
        }
    }

    /// True while the batch waits on the signing question in the main window.
    var isAwaitingSigningAnswer: Bool { parkedBatch != nil }

    /// True while a batch is on its way: it is reading the signing answer, parked
    /// on that question, or running. False once it is over, and false when it never
    /// started. A caller that handed items over reads this to know whether their
    /// sources are still needed.
    var isBatchPendingOrRunning: Bool { isRunning || parkedBatch != nil || pendingStart != nil }

    /// Waits until the batch this queue is holding is over: it ran to its end, or
    /// it was parked on the signing question and then discarded. Returns at once
    /// when nothing is pending, so a caller that started nothing never waits.
    func awaitBatchEnd() async {
        guard isBatchPendingOrRunning else { return }
        await withCheckedContinuation { batchEndWaiters.append($0) }
    }

    /// Wakes every caller waiting on the batch. Called wherever the batch stops
    /// being pending or running, so a wait never outlives the batch it was for.
    private func batchEnded() {
        let waiters = batchEndWaiters
        batchEndWaiters.removeAll()
        for waiter in waiters { waiter.resume() }
    }

    /// Starts a batch. When this Mac has no Apple team to sign with, the signing
    /// question is asked once here, before the batch takes the window, and its
    /// answer applies to every item. The team check is read off the main actor, so
    /// a batch that asks the question starts once that answer lands.
    ///
    /// A flow already on screen is never replaced. While one is busy the batch is
    /// refused: the window comes forward, and nothing is cancelled. Returns false
    /// when the batch was refused, so the caller can keep its own selection.
    @discardableResult
    func start(_ newItems: [QueueItem], vm: ConverterViewModel) -> Bool {
        guard !newItems.isEmpty else { return false }
        guard !isRunning, pendingStart == nil, vm.canStartNewFlow else {
            MainWindow.show()
            return false
        }
        // An alert that went away without one of its buttons leaves no answer
        // coming, so the batch it was holding is dropped rather than blocking the next.
        if parkedBatch != nil, !vm.showAdhocWarning {
            parkedBatch = nil
            batchEnded()
        }
        guard parkedBatch == nil else { return false }
        // Without the question in play there is nothing to read, so the batch starts now.
        guard asksSigningQuestion(vm) else {
            launch(newItems, vm: vm, signingAnswered: false)
            return true
        }
        pendingStart = Task { @MainActor [weak self] in
            let answer = await SigningService.answer(probe: vm.probe)
            guard let self else { return }
            self.pendingStart = nil
            guard self.asksSigningQuestion(vm), answer.teams.isEmpty else {
                self.launch(newItems, vm: vm, signingAnswered: false)
                return
            }
            self.parkedBatch = ParkedBatch(items: newItems, vm: vm)
            // The same alert a single conversion raises. Its buttons call back into
            // `confirmParkedBatch()` or `discardParkedBatch()`.
            vm.adhocDespiteAccount = answer.xcodeAccountPresent
            MainWindow.show()
            vm.showAdhocWarning = true
        }
        return true
    }

    /// Whether the signing question can still apply to a batch started on `vm`.
    /// Either answer already given for this Mac or this batch settles it.
    private func asksSigningQuestion(_ vm: ConverterViewModel) -> Bool {
        !vm.adhocAcknowledged && !vm.signingWarningAnsweredForBatch
    }

    /// "Convert Anyway" on the batch's signing question: the batch starts, and no
    /// item asks again.
    func confirmParkedBatch() {
        guard let parked = parkedBatch else { return }
        parkedBatch = nil
        launch(parked.items, vm: parked.vm, signingAnswered: true)
    }

    /// Cancel or Open Xcode on the batch's signing question: the batch never starts.
    func discardParkedBatch() {
        parkedBatch = nil
        batchEnded()
    }

    /// Runs the failed items that can succeed again, in order. Finished items keep
    /// their results, skipped items stay skipped, and a refused item stays failed. The
    /// batch's signing answer carries over, so the question is not asked again under
    /// the batch panel.
    func retryFailed() {
        guard !isBatchPendingOrRunning, let vm, retryableFailedCount > 0 else { return }
        guard vm.canStartNewFlow else {
            MainWindow.show()
            return
        }
        var retried = items
        for index in retried.indices where retried[index].status.isFailed && retried[index].retryable {
            retried[index].status = .pending
            retried[index].log = []
        }
        launch(retried, vm: vm, signingAnswered: batchSigningAnswered)
    }

    /// Stops the batch. A delivered run that is still being written to history can't
    /// be stopped, because its install is already done, so the cancel waits for it.
    func cancel() {
        guard isRunning else { return }
        if let vm, vm.isRecordingRun { return }
        expectingEnd = false
        if let vm, vm.hasActiveAttempt { vm.cancel() }
        finish(reason: .cancelled)
    }

    /// Close the batch panel once the batch is over, dropping its rows so the
    /// window's drop card takes the column back.
    func dismiss() {
        guard !isRunning else { return }
        items = []
        stopReason = nil
        isCelebrationPending = false
    }

    private func launch(_ newItems: [QueueItem], vm: ConverterViewModel, signingAnswered: Bool) {
        // A batch never cancels an attempt in flight. The signing alert that "Convert
        // Anyway" answers is still up at this point, so only a running attempt counts here.
        guard !vm.hasActiveAttempt else {
            MainWindow.show()
            // The batch never runs, so a caller waiting on it is done waiting.
            batchEnded()
            return
        }
        self.vm = vm
        items = newItems
        stopReason = nil
        isCelebrationPending = false
        batchID = UUID()
        isRunning = true
        vm.batchActive = true
        batchSigningAnswered = signingAnswered
        vm.signingWarningAnsweredForBatch = signingAnswered
        vm.userRunEnded = { [weak self] end in self?.runEnded(end) }
        runNext()
    }

    // MARK: - Running

    private func runNext() {
        guard isRunning, vm != nil else { return }
        guard let index = items.firstIndex(where: { $0.status == .pending }) else {
            finish(reason: nil)
            return
        }
        currentIndex = index
        items[index].status = .preparing
        announceProgress()
        let item = items[index]
        let batch = batchID
        // Tracked so Stop cancels a prepare that is still downloading: without the
        // cancel, the download runs to completion after the batch ended and its
        // result is dropped by the batch guard below.
        prepareTask = Task {
            let path: URL
            do {
                path = try await item.prepare()
            } catch {
                guard isRunning, batchID == batch else { return }
                // A refused drop fails the same way every time, so Retry Failed skips it.
                markFailed(index, error.localizedDescription, log: ["✗ \(error.localizedDescription)"],
                           retryable: !(error is DroppedItemError))
                runNext()
                return
            }
            guard isRunning, batchID == batch else { return }
            convert(index: index, path: path.path)
        }
    }

    private func convert(index: Int, path: String) {
        guard let vm else { return }
        // Another attempt owns the view model. `userConvert()` would ignore this item
        // and no run-ended callback would come, so the item fails here instead.
        guard !vm.hasActiveAttempt else {
            markFailed(index, T("queue.reason.not_started"), log: [])
            runNext()
            return
        }
        vm.resetUserFlow()
        vm.selectInput(path: path)
        // A folder copied out of a browser profile is named after the
        // extension id, which is no name for an app.
        vm.options.appName = items[index].name
        vm.pendingStoreId = items[index].storeId
        vm.pendingChromeId = items[index].chromeId
        // Settings come along when the item has a Chrome id. The run seeds them.
        if let chromeId = items[index].chromeId {
            vm.pendingSettingsCarry = SettingsCarry(chromeId: chromeId,
                                                    profile: items[index].settingsProfile,
                                                    name: items[index].name)
        }
        items[index].status = .converting
        expectingEnd = true
        // Every attempt reports its end through `runEnded`, whether that happens inside
        // this call (a gate or an unusable input) or later (a check and a run).
        vm.userConvert()
    }

    /// Records why an item failed, with the log that explains it.
    private func markFailed(_ index: Int, _ reason: String, log: [String], retryable: Bool = true) {
        items[index].status = .failed(reason)
        items[index].log = log
        items[index].retryable = retryable
    }

    /// The one place an item's attempt ends. The item is marked, and the batch moves
    /// on, except for an Xcode stop, which ends the batch.
    private func runEnded(_ end: ConverterViewModel.RunEnd) {
        guard expectingEnd, let index = currentIndex, let vm else { return }
        expectingEnd = false
        vm.publishLog()
        switch end {
        case .installed:
            items[index].status = .done
            items[index].installedPath = vm.installedAppPath
        case .failed:
            markFailed(index, vm.failureSummary ?? T("queue.reason.failed"), log: vm.logLines)
        case .needsXcode:
            let reason = vm.failureSummary ?? T("queue.reason.xcode_required")
            markFailed(index, reason, log: vm.logLines)
            finish(reason: .needsXcode)
            return
        case .cancelled:
            finish(reason: .cancelled)
            return
        }
        // Let the run's own bookkeeping (history, the CLI update it may have
        // queued) finish on this turn before the next one resets the flow.
        DispatchQueue.main.async { [weak self] in self?.runNext() }
    }

    private func finish(reason: StopReason?) {
        currentIndex = nil
        prepareTask?.cancel()
        prepareTask = nil
        stopReason = reason
        let leftover: String
        switch reason {
        case .needsXcode: leftover = T("queue.reason.needs_xcode")
        case .cancelled:  leftover = T("queue.reason.cancelled")
        case nil:         leftover = ""
        }
        for i in items.indices where !items[i].status.isFinished {
            items[i].status = .skipped(leftover)
        }
        isRunning = false
        // Every item is settled by now, so this is the one place the batch can be
        // known fully delivered. The panel reads it when it takes the column.
        isCelebrationPending = Self.celebrates(isRunning: isRunning, itemCount: items.count,
                                             doneCount: doneCount)
        batchEnded()
        Announcer.say(closingTitle)
        if let vm {
            vm.batchActive = false
            vm.signingWarningAnsweredForBatch = false
            vm.userRunEnded = nil
            // A signing question left up by a single run can't outlive the batch.
            vm.showAdhocWarning = false
            // The Xcode gate has to stay on screen; anything else goes back to
            // the empty card so the last item doesn't look like a single run.
            // This reset is also what keeps the finished batch's panel on screen:
            // the view shows the panel only while phase is idle and no input is
            // picked, so the rows stay readable until the panel is dismissed.
            if reason != .needsXcode, !vm.isRunning { vm.resetUserFlow() }
        }
    }

    /// The batch's position, spoken as the grid header shows it while the batch runs ("Converting batch (2 of 3)").
    private func announceProgress() {
        Announcer.say(runningTitle)
    }

    // MARK: - After the batch

    /// Safari keeps converted extensions off until they're ticked in its
    /// settings, so the batch ends there instead of launching every host app.
    func openSafariExtensionSettings() {
        let last = items.last { $0.status == .done && $0.installedPath != nil }
        SafariSettings.open(hostAppAt: last?.installedPath)
    }
}
