import Foundation

/// Bulk re-sign / fix-all runs, driven from the Settings page. Owns the busy
/// flag, the per-row progress and the status line; views observe it.
@MainActor
final class BulkActions: ObservableObject {
    static let shared = BulkActions(vm: ConverterViewModel.shared)

    private let vm: ConverterViewModel
    private var history: ConversionHistory { vm.history }

    init(vm: ConverterViewModel) {
        self.vm = vm
        // A re-sign and a store rebuild write the same installed bundles, so each
        // reads the other's busy flag through a hook: the rebuild must not install
        // over a bundle a re-sign is about to swap, and the quit guard and Sparkle
        // must see a re-sign as busy. Closures resolve at call time, so wiring them
        // here cannot recurse into the singletons' initialisation.
        vm.extensionUpdater.resignInFlight = { [weak self] in self?.resignBusy ?? false }
        vm.extensionResignInFlight = { [weak self] in self?.resignBusy ?? false }
    }

    /// Signature state per converted extension, computed off the main thread and
    /// refreshed when the row appears or after it is re-signed.
    @Published var health: [ConversionRecord.ID: ExtensionResigner.Health] = [:]
    /// Rows with a re-sign in flight; their menu becomes a spinner.
    /// Maps record ID to its current resign attempt generation (UUID).
    /// A stale progress callback from an abandoned attempt will carry an old
    /// generation and be ignored.
    @Published var resigningGenerations: [ConversionRecord.ID: UUID] = [:]
    /// 0…1 progress of the re-sign currently running, for the percent loader.
    @Published var resignProgress: Double = 0
    /// "Re-signing 2 of 6…" while Re-sign all or Fix all runs.
    @Published var bulkStatus: String?
    /// True while the Safari extension is being registered again.
    @Published var reinstallingSafariExtension = false

    /// Any re-sign in progress, single or bulk. Only one runs at a time, since
    /// two codesign passes over the same bundle would race.
    var resignBusy: Bool {
        bulkStatus != nil || !resigningGenerations.isEmpty
    }

    /// Set when quit was confirmed: bulk runs stop after the record they are on.
    /// A single re-sign cannot be interrupted mid-codesign, so it finishes; the
    /// launch sweep in `ExtensionResigner.removeStaleStagingFolders` clears any
    /// staging folder a killed run leaves behind.
    private var stopRequested = false

    /// Quit calls this after the user confirms: stop starting new bulk records.
    func cancelRunning() {
        stopRequested = true
    }

    /// Records whose installed app is still on disk — the targets of Re-sign all.
    var resignAllTargets: [ConversionRecord] {
        Self.resignTargets(history.records)
    }

    /// Which of `records` a re-sign may touch: the app is on disk, and it is one
    /// this app built. A native host is left out — Safari's own extension, or any
    /// other developer's, is signed by them, and re-signing it fails on their
    /// receipt instead of changing anything the user can use.
    static func resignTargets(_ records: [ConversionRecord]) -> [ConversionRecord] {
        records.filter { rec in
            guard let path = rec.installedPath, FileManager.default.fileExists(atPath: path) else { return false }
            return !ExtensionOrigin.isNative(appAt: path)
        }
    }

    /// Which flows block a re-sign, as pure logic so a test pins it: a user
    /// conversion, a batch, or a store rebuild installing over the same bundles.
    /// A re-sign overlapping a rebuild can swap the pre-update app back over the
    /// freshly installed one while the history already claims the new version.
    static func noExternalFlow(hasActiveAttempt: Bool, batchActive: Bool, updatingExtensions: Bool) -> Bool {
        !hasActiveAttempt && !batchActive && !updatingExtensions
    }

    /// A bulk run signs bundles on disk, so it must not overlap any conversion
    /// flow: a batch in flight, a single run, a parked signing question, or a
    /// store rebuild writing the same bundle would race the codesign passes with
    /// the flow's own.
    private var noFlowRunning: Bool {
        Self.noExternalFlow(hasActiveAttempt: vm.hasActiveAttempt,
                            batchActive: ConversionQueue.shared.isBatchPendingOrRunning,
                            updatingExtensions: vm.isUpdatingExtensions)
    }

    var canResignAll: Bool {
        !resignBusy && !resignAllTargets.isEmpty && noFlowRunning
    }

    /// One row's re-sign may start now: the same no-race rule as the bulk runs,
    /// so a per-row click cannot start a codesign pass over a bundle a
    /// conversion flow is signing.
    var canResignOne: Bool {
        !resignBusy && noFlowRunning
    }

    /// Records the health monitor flagged — the targets of Fix all.
    var fixAllTargets: [ConversionRecord] {
        let issues = ExtensionHealthMonitor.shared.issues
        return history.records.filter { issues[$0.id] != nil }
    }

    var canFixAll: Bool {
        !resignBusy && !fixAllTargets.isEmpty && noFlowRunning
    }

    /// How one re-sign ended. `adHoc` means it succeeded without an Apple
    /// Development certificate, which Safari only accepts with unsigned extensions allowed.
    enum ResignOutcome {
        case signed
        case adHoc
        case failed(Error)
    }

    /// Computes a record's signature state off the main thread. A record whose app
    /// is gone clears its state rather than reporting it as unsigned. The read runs
    /// `pluginkit`, which blocks the thread it waits on, so it takes a thread of its
    /// own: one parked pool thread per row would leave nothing to run the rest of the
    /// page, a re-sign included.
    func refreshHealth(_ rec: ConversionRecord) async {
        guard let path = rec.installedPath, FileManager.default.fileExists(atPath: path) else {
            health[rec.id] = nil
            return
        }
        // A read that was stopped before it answered leaves the row without a
        // verdict rather than reporting it healthy.
        guard let state = try? await ProcessSupervisor.offPool({ ExtensionResigner.health(appPath: path) }) else {
            return
        }
        health[rec.id] = state
    }

    /// Re-signs one record and refreshes its health. The caller decides how to report it.
    /// `progressRange` maps the record's own 0…1 progress into the run's overall 0…1,
    /// so a bulk run can show one continuous loader across all its rows.
    /// `generation` is the attempt token; if nil, a new one is created.
    func resignRecord(_ rec: ConversionRecord, progressRange: Range<Double> = 0.0..<1.0,
                      generation: UUID? = nil) async -> ResignOutcome {
        let gen = generation ?? UUID()
        resigningGenerations[rec.id] = gen
        resignProgress = progressRange.lowerBound
        let span = progressRange.upperBound - progressRange.lowerBound
        let outcome: ResignOutcome
        do {
            outcome = try await history.resign(rec, progress: { value in
                Task { @MainActor in
                    // A record the run already abandoned keeps its progress to
                    // itself: its slice is behind the bar, and pulling the bar
                    // back into it would read as the run going backwards.
                    // Also ignore stale callbacks from abandoned attempts (wrong generation).
                    guard self.resigningGenerations[rec.id] == gen else { return }
                    self.resignProgress = progressRange.lowerBound + value * span
                }
            }) ? .adHoc : .signed
        } catch {
            outcome = .failed(error)
        }
        // Remove only if this attempt still owns the row: a stale attempt that
        // was abandoned (and superseded by a newer one) must not delete the
        // newer attempt's generation.
        if resigningGenerations[rec.id] == gen {
            resigningGenerations.removeValue(forKey: rec.id)
        }
        // Read the row's health after the run, not inside it: a check that answers
        // slowly must not hold the run on the record it has just finished, which is
        // a percent loader frozen at the last step of the first record.
        Task { await refreshHealth(rec) }
        return outcome
    }

    /// Settles what a record the ceiling gave up on would otherwise leave behind.
    /// Its own work may never return, so its generation entry would never come
    /// out: that reads as a re-sign in flight for good, which blocks every later
    /// bulk run, the store rebuild, the auto-update and the quit guard. The
    /// progress moves past the abandoned record's slice for the same reason — the
    /// bar must not sit on a step the run has already reported as failed.
    func abandon(_ rec: ConversionRecord, progressRange: Range<Double>) {
        resigningGenerations.removeValue(forKey: rec.id)
        resignProgress = progressRange.upperBound
    }

    /// The slice of an overall 0…1 run that record `index` of `count` occupies, so
    /// one continuous loader covers a bulk re-sign instead of one bar per row.
    /// An empty list maps to the whole run rather than dividing by it: `0 / 0` is a
    /// not-a-number, and a range built from one poisons every percentage after it.
    nonisolated static func bulkRange(index: Int, count: Int) -> Range<Double> {
        guard count > 0 else { return 0.0..<1.0 }
        let total = Double(count)
        return Double(index) / total ..< Double(index + 1) / total
    }

    /// The ceiling for one record inside a bulk run. Every spawned tool has its
    /// own timeout, but the in-process steps (signature validation, the install
    /// swap, the TCC-gated plist read) have none, and one of those wedging must
    /// not stall the whole run. The ceiling covers the per-tool timeouts plus a
    /// margin; a record that outlives it is abandoned — its off-pool thread keeps
    /// running to its own bound, but the loop moves on — and reported as failed.
    static let recordDeadline: TimeInterval = 15 * 60

    /// Outcome of a deadline-bounded wait: the work finished, or the ceiling hit.
    enum DeadlineOutcome<Value: Sendable> {
        case completed(Value)
        case timedOut
    }

    /// Runs `work`, giving up the wait after `seconds`. The loser is cancelled;
    /// a parked off-pool thread underneath keeps running to its own bound (the
    /// supervisor force-finishes stopped runs), so the wait itself is what gets
    /// abandoned, never the machine. Pure apart from the clock, so a test pins
    /// both outcomes.
    ///
    /// The two timers race through a one-shot gate rather than a task group: a
    /// group waits for every child it started before it returns, so a child that
    /// cannot be cancelled — the wedged in-process step this ceiling exists for —
    /// would hold the caller for exactly as long as the group was meant to
    /// avoid. Here the deadline resumes the caller by itself and the work's own
    /// task is left to finish or not, unobserved.
    nonisolated static func withDeadline<Value: Sendable>(
        _ seconds: TimeInterval,
        _ work: @escaping @Sendable () async -> Value
    ) async -> DeadlineOutcome<Value> {
        let gate = DeadlineGate<Value>()
        return await withCheckedContinuation { continuation in
            gate.attach(continuation)
            let running = Task.detached(priority: .userInitiated) {
                let value = await work()
                // First decide wins and cancels the losing timer.
                gate.decide(.completed(value))
            }
            let timer = Task.detached {
                try? await Task.sleep(nanoseconds: sleepNanoseconds(seconds))
                if gate.decide(.timedOut) { running.cancel() }
            }
            gate.setTimer(timer)
        }
    }

    /// `seconds` as the nanoseconds `Task.sleep` takes, clamped at both ends: a
    /// negative, infinite or absurd ceiling must not trap the conversion (which
    /// it would) nor overflow the multiply.
    nonisolated static func sleepNanoseconds(_ seconds: TimeInterval) -> UInt64 {
        guard seconds.isFinite, seconds > 0 else { return 0 }
        let nanoseconds = seconds * 1_000_000_000
        return nanoseconds >= Double(UInt64.max) ? UInt64.max : UInt64(nanoseconds)
    }

    func resignOne(_ rec: ConversionRecord) {
        guard canResignOne else { return }
        // Claim the run synchronously, before the task's first hop: the guard above
        // reads resignBusy, and without an insert here a second click in that window
        // would start a second codesign pass over the same bundle.
        let generation = UUID()
        resigningGenerations[rec.id] = generation
        Task {
            // Same ceiling as the bulk loops: an in-process step that wedges must
            // not leave this row's generation for good, which would read
            // as a re-sign in flight and block every later run, the auto-update
            // and the quit guard until restart.
            let outcome: ResignOutcome
            switch await Self.withDeadline(Self.recordDeadline, { await self.resignRecord(rec, generation: generation) }) {
            case .completed(let value): outcome = value
            case .timedOut:
                abandon(rec, progressRange: 0.0..<1.0)
                outcome = .failed(ProcessError.timedOut(seconds: Self.recordDeadline))
            }
            ExtensionHealthMonitor.shared.scan()
            switch outcome {
            case .signed:
                break
            case .adHoc:
                ResignReport.adHocNotice(name: rec.name)
            case .failed(let error):
                ResignReport.failure(name: rec.name, error: error)
            }
        }
    }

    /// Re-signs every record whose installed app is still on disk, one at a time,
    /// and reports how many worked and which did not.
    func resignAll() {
        guard canResignAll else { return }
        let targets = resignAllTargets
        let mode = ModeStore.shared.mode
        // Claim the run before the task starts: `bulkStatus` is what makes
        // `resignBusy` true, and a click that lands before the task's first pass
        // would otherwise read the flag as clear and start a second pass over the
        // same bundles, two codesigns deep, on the same files.
        bulkStatus = copy("settings.extensions.list.resigning", mode: mode, args: [1, targets.count])
        stopRequested = false
        Task {
            var signed = 0
            var adHoc = 0
            var failures: [(name: String, error: Error)] = []
            for (index, rec) in targets.enumerated() {
                guard !stopRequested else { break }
                bulkStatus = copy("settings.extensions.list.resigning", mode: mode, args: [index + 1, targets.count])
                let range = Self.bulkRange(index: index, count: targets.count)
                let generation = UUID()
                resigningGenerations[rec.id] = generation
                switch await Self.withDeadline(Self.recordDeadline, { await self.resignRecord(rec, progressRange: range, generation: generation) }) {
                case .completed(.signed): signed += 1
                case .completed(.adHoc): adHoc += 1
                case .completed(.failed(let error)): failures.append((rec.name, error))
                case .timedOut:
                    abandon(rec, progressRange: range)
                    failures.append((rec.name, ProcessError.timedOut(seconds: Self.recordDeadline)))
                }
            }
            bulkStatus = nil
            // Only a run that put the new certificate on every extension retires the renewal notice.
            if failures.isEmpty, adHoc == 0 {
                CertificateExpiryMonitor.shared.renewalResigned()
            }
            ExtensionHealthMonitor.shared.scan()
            ResignReport.summary(signed: signed, adHoc: adHoc, failures: failures)
        }
    }

    /// Repairs every extension the monitor flagged, one at a time. A signature
    /// problem is re-signed, and a registration problem is registered again. Only
    /// failures are reported, and then the monitor rescans so the banner shows what is left.
    func fixAll() {
        guard canFixAll else { return }
        let issues = ExtensionHealthMonitor.shared.issues
        let targets = history.records.filter { issues[$0.id] != nil }
        let mode = ModeStore.shared.mode
        // Claimed before the task starts, for the same reason `resignAll` does.
        bulkStatus = copy("settings.extensions.health.progress", mode: mode, args: [1, targets.count])
        stopRequested = false
        Task {
            var failures: [(name: String, error: Error)] = []
            for (index, rec) in targets.enumerated() {
                guard !stopRequested else { break }
                bulkStatus = copy("settings.extensions.health.progress", mode: mode, args: [index + 1, targets.count])
                let range = Self.bulkRange(index: index, count: targets.count)
                let generation = UUID()
                if issues[rec.id] == .notRegistered {
                    resigningGenerations[rec.id] = generation
                    switch await Self.withDeadline(Self.recordDeadline, {
                        () async -> Result<Void, Error> in
                            do { try await self.registerRecord(rec, generation: generation); return .success(()) }
                            catch { return .failure(error) }
                    }) {
                    case .completed(.success):
                        resignProgress = range.upperBound
                    case .completed(.failure(let error)):
                        failures.append((rec.name, error))
                    case .timedOut:
                        abandon(rec, progressRange: range)
                        failures.append((rec.name, ProcessError.timedOut(seconds: Self.recordDeadline)))
                    }
                } else {
                    resigningGenerations[rec.id] = generation
                    switch await Self.withDeadline(Self.recordDeadline,
                                                   { await self.resignRecord(rec, progressRange: range, generation: generation) }) {
                    case .completed(.signed), .completed(.adHoc):
                        break
                    case .completed(.failed(let error)):
                        failures.append((rec.name, error))
                    case .timedOut:
                        abandon(rec, progressRange: range)
                        failures.append((rec.name, ProcessError.timedOut(seconds: Self.recordDeadline)))
                    }
                }
            }
            bulkStatus = nil
            ResignReport.fixFailures(failures)
            ExtensionHealthMonitor.shared.scan()
        }
    }

    /// Registers one record's extensions with Safari again. The row shows a spinner meanwhile.
    func registerRecord(_ rec: ConversionRecord, generation: UUID? = nil) async throws {
        // Claim before the guard: an early return must still release the row,
        // or a nil installedPath leaves it "resigning" for good.
        let gen = generation ?? UUID()
        resigningGenerations[rec.id] = gen
        defer {
            if resigningGenerations[rec.id] == gen {
                resigningGenerations.removeValue(forKey: rec.id)
            }
        }
        guard let path = rec.installedPath else { return }
        try await ExtensionResigner.register(appPath: path)
        await refreshHealth(rec)
    }

    /// Registers the app's extension again, then opens Safari's Extensions page
    /// and refreshes the store-button state. Safari's page opens even after a
    /// failure so the user can see where the extension stands.
    func reinstallSafariExtension() {
        guard !reinstallingSafariExtension else { return }
        reinstallingSafariExtension = true
        Task {
            let failures = await SafariExtensionReinstaller.reinstall(appPath: Bundle.main.bundlePath)
            reinstallingSafariExtension = false
            StoreButton.openSafariSettings()
            vm.refreshStoreButton()
            ExtensionHealthMonitor.shared.scan()
            if !failures.isEmpty {
                SafariExtensionReinstaller.showFailures(failures)
            }
        }
    }
}

/// The one-shot decision `withDeadline` resolves its race through: whichever of
/// the two timers lands first resumes the caller and the second is dropped. A
/// lock rather than an actor, so resuming cannot queue behind the very work the
/// deadline is walking away from.
private final class DeadlineGate<Value: Sendable>: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<BulkActions.DeadlineOutcome<Value>, Never>?
    private var timerTask: Task<Void, Never>?

    func attach(_ continuation: CheckedContinuation<BulkActions.DeadlineOutcome<Value>, Never>) {
        lock.lock()
        self.continuation = continuation
        lock.unlock()
    }

    func setTimer(_ timer: Task<Void, Never>) {
        lock.lock()
        if continuation == nil {
            // The work already won before the timer was registered; decide()
            // cancelled a nil timerTask, so cancel here or the timer lingers
            // for the whole deadline doing nothing.
            lock.unlock()
            timer.cancel()
            return
        }
        self.timerTask = timer
        lock.unlock()
    }

    /// Resolves the wait if it is still open, and answers whether this call won.
    /// Exactly one caller gets true, so the continuation is resumed once.
    @discardableResult
    func decide(_ outcome: BulkActions.DeadlineOutcome<Value>) -> Bool {
        lock.lock()
        let waiting = continuation
        continuation = nil
        let timer = timerTask
        timerTask = nil
        lock.unlock()
        if waiting != nil {
            // The first decide wins: cancel the other task so it doesn't linger
            timer?.cancel()
        }
        waiting?.resume(returning: outcome)
        return waiting != nil
    }
}
