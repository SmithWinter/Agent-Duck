import Foundation

/// The engine a run is driven through. `NativeEngine` is the one that ships,
/// driving the Swift engine; `CLIRunner` — the node engine it replaced — is gone
/// from the bundle and is no longer wired as an engine here. The caller holds the
/// engine slot for the whole run, and `onLine` and `onExit` arrive on the main
/// queue. `cancel()` is called from the engine lease's executor, so it must be
/// safe to call from any thread.
protocol ConversionEngine: AnyObject, Sendable {
    func run(args: [String],
             onLine: @escaping (String) -> Void,
             onExit: @escaping (Int32) -> Void) throws
    func cancel()
    /// How the last completed run ended, read after `onExit` fires. Engines run
    /// through `ProcessSupervisor` report the real outcome, so a deadline stop is
    /// distinguishable from an exit; fakes have no supervisor and report `.exited`.
    var lastOutcome: ProcessOutcome { get }
}

extension ConversionEngine {
    var lastOutcome: ProcessOutcome { .exited }
}

/// An engine that can bound a run. A test fake may only implement
/// `ConversionEngine`, so a caller that needs a deadline falls back to the
/// unbounded run rather than refusing to start.
protocol TimedConversionEngine: ConversionEngine {
    func run(args: [String],
             onLine: @escaping (String) -> Void,
             onExit: @escaping (Int32) -> Void,
             timeout: TimeInterval?) throws
}

/// A `✗` line the CLI printed. `raw` is always the CLI's own text. `causeKey` and
/// `fixKey` are copy keys, set only when the line is one the failure table knows.
/// `detail` is the engine's specific reason for a contract error (which file,
/// which limit), shown when the table has no copy for the code.
struct FailureReason: Equatable {
    let raw: String
    let causeKey: String?
    let fixKey: String?
    let detail: String?
}

/// One conversion run, from the moment it takes the engine slot until the engine
/// exits. It reads the engine's output and reports what it finds as `Event`s, so
/// the view model decides what the user sees. It holds no UI state.
@MainActor
final class ConversionPipeline {
    enum Event: Equatable {
        /// A log line, with terminal colour codes removed.
        case line(String)
        /// The run moved forward to this phase. A run never moves backward.
        case phase(ConvertPhase)
        /// The engine reported the app it installed.
        case installed(String)
        /// The engine exited while its attempt was still current.
        case exited(Exit)
        /// The engine could not start. No `exited` follows.
        case launchFailed(String)
    }

    struct Exit: Equatable {
        let code: Int32
        /// The arguments the run started with, so the caller can run it again.
        let args: [String]
        /// The last `✗` reason the engine printed during the run.
        let failure: FailureReason?
        /// True when the run hit its deadline and the supervisor stopped it. A user
        /// cancel bumps the generation so this event never fires for it; a timeout
        /// does not, so this flag is how the exit tells the two apart.
        let timedOut: Bool
        /// True when the session spoke the JSONL contract. The native engine
        /// rejects flags it does not know, so a caller must not append a
        /// prose-engine flag (like `--force`) to a contract run's args.
        let contract: Bool
    }

    /// The deadline for a user-driven conversion, matching the auto-updater's
    /// rebuild timeout (`ExtensionUpdater.rebuildTimeout`). Without it a wedged
    /// engine would hold the engine slot until the app quits, stalling every
    /// conversion and the store auto-update behind it.
    static let userRunTimeout: TimeInterval = 20 * 60

    /// Identifies the attempt in flight. Cancelling, or beginning another attempt,
    /// moves this on, and the events of the older attempt stop.
    private(set) var generation = 0

    private let engine: ConversionEngine
    private let lease: CLILease
    /// The phase the screen shows now. A line only moves the run forward from here.
    private let currentPhase: () -> ConvertPhase
    private let onEvent: (Event) -> Void
    /// The engine slot held by the run in flight, so `cancel()` can stop that run and no other.
    private var token: CLILease.Token?
    /// The hand-back of the slot the last run held. The next start waits for it, so a
    /// run that follows another never mistakes the slot it just left for someone else's.
    private var releasing: Task<Void, Never>?
    private var lastFailure: FailureReason?
    /// JSONL contract state for the run in flight: the version negotiated on the
    /// first envelope, and the last `seq` seen. A version change mid-run or a seq
    /// jump is ENGINE_PROTOCOL_VIOLATION (contract §2, §7).
    private var engineContractVersion: Int?
    private var lastEngineSeq = 0

    init(engine: ConversionEngine,
         lease: CLILease,
         currentPhase: @escaping () -> ConvertPhase,
         onEvent: @escaping (Event) -> Void) {
        self.engine = engine
        self.lease = lease
        self.currentPhase = currentPhase
        self.onEvent = onEvent
    }

    /// Starts a new attempt and returns its generation. Pass that value to `start`.
    func beginAttempt() -> Int {
        generation += 1
        return generation
    }

    /// Waits for the engine slot, then runs `args` while holding it. A cancel, or a
    /// newer attempt, that arrives during the wait gives the slot straight back.
    func start(args: [String], generation: Int) async {
        lastFailure = nil
        engineContractVersion = nil
        lastEngineSeq = 0
        await releasing?.value
        // Only a background job is worth the wait line. The slot can still be the
        // previous conversion's, while its engine winds down.
        if let owner = await lease.currentOwner, owner != .conversion {
            onEvent(.line("→ Waiting for a background update to finish…"))
        }
        let held: CLILease.Token
        do {
            held = try await lease.acquire(owner: .conversion)
        } catch {
            // Another copy of the app owns the engine, so this attempt reports why
            // instead of running beside it.
            onEvent(.launchFailed(error.localizedDescription))
            return
        }
        let attached = await lease.attach(held) { [engine] in engine.cancel() }
        assert(attached, "a token that was just acquired holds the engine slot")
        guard attached, generation == self.generation else {
            await lease.release(held)
            return
        }
        token = held
        do {
            let onLine: (String) -> Void = { [weak self] line in self?.receive(line, generation: generation) }
            let onExit: (Int32) -> Void = { [weak self] code in
                self?.finish(code, args: args, token: held, generation: generation)
            }
            // Test fakes only conform to ConversionEngine, so they run unbounded;
            // a real engine gets the deadline and releases the slot when it lapses.
            if let timed = engine as? TimedConversionEngine {
                try timed.run(args: args, onLine: onLine, onExit: onExit, timeout: Self.userRunTimeout)
            } else {
                try engine.run(args: args, onLine: onLine, onExit: onExit)
            }
        } catch {
            token = nil
            await lease.release(held)
            onEvent(.launchFailed(error.localizedDescription))
        }
    }

    /// Stops the attempt in flight, if there is one. Its events stop, and its engine
    /// slot goes back once the engine has exited. A cancel after the engine has
    /// exited finds no token, so it never reaches the next owner's run.
    func cancel() {
        generation += 1
        if let held = token {
            Task { await lease.cancel(held) }
        }
    }

    /// Reads one line of engine output. A native-engine line is one JSON event; a
    /// node-engine line is prose. Both reach this callback the same way, so the
    /// shape of the line decides which reading applies: a line that opens as a JSON
    /// object is a contract line (contract §2: with `--contract-version` on, stdout
    /// is JSONL only) and is never prose.
    private func receive(_ line: String, generation: Int) {
        guard generation == self.generation else { return }
        let clean = ConversionOutput.stripANSI(line)
        if clean.trimmingCharacters(in: .whitespaces).hasPrefix("{") {
            receiveContractLine(clean)
            return
        }
        onEvent(.line(clean))
        // Keep the CLI's own reason for failing. The log stays hidden, so without
        // this every failure reads as the same generic sentence, and a specific,
        // actionable message like "the extension is ad-hoc" goes unseen.
        if let reason = Self.errorReason(in: clean) { lastFailure = reason }
        if let path = ConversionOutput.installedPath(from: clean) { onEvent(.installed(path)) }
        if let next = ConvertPhase.detect(from: clean), next.rawValue > currentPhase().rawValue {
            onEvent(.phase(next))
        }
    }

    /// Reads one JSONL contract line: the envelope is checked first — one `v` for the
    /// whole session and never above what this build speaks, `seq` strictly
    /// consecutive from 1 (contract §2, §7) — then the event decodes and is applied.
    /// A line that opens as JSON but is not a valid envelope is an
    /// ENGINE_PROTOCOL_VIOLATION; a valid envelope with a `type` this build does not
    /// know decodes to nil and is skipped, exactly as §7 requires.
    private func receiveContractLine(_ line: String) {
        guard let envelope = EngineEnvelope.parse(line) else {
            noteProtocolViolation("stdout line is not a JSONL envelope")
            return
        }
        if let negotiated = engineContractVersion {
            guard envelope.v == negotiated else {
                noteProtocolViolation("contract version changed mid-run (\(negotiated) → \(envelope.v))")
                return
            }
        } else {
            guard envelope.v <= NativeEngine.contractVersion else {
                noteProtocolViolation("engine speaks contract \(envelope.v), app needs \(NativeEngine.contractVersion)")
                return
            }
            engineContractVersion = envelope.v
        }
        guard envelope.seq == lastEngineSeq + 1 else {
            noteProtocolViolation("seq jumped \(lastEngineSeq) → \(envelope.seq)")
            return
        }
        lastEngineSeq = envelope.seq
        if let event = EngineEvent.decode(line) { receive(event) }
    }

    /// Records a contract break as the run's failure reason, so the exit that ends
    /// the session carries it (ENGINE_PROTOCOL_VIOLATION, contract §5).
    private func noteProtocolViolation(_ what: String) {
        lastFailure = FailureReason(raw: "ENGINE_PROTOCOL_VIOLATION: \(what)",
                                    causeKey: nil, fixKey: nil, detail: nil)
    }

    /// Applies one contract event. The phase guard holds for both engines: a run
    /// never moves backward, whatever the engine claims.
    private func receive(_ event: EngineEvent) {
        switch event {
        case let .phase(phase, detail):
            // The engine's words for the step, for the log it drives.
            if let detail, !detail.isEmpty { onEvent(.line(detail)) }
            if phase.rawValue > currentPhase().rawValue { onEvent(.phase(phase)) }
        case let .artifact(artifact):
            if artifact.kind == .app { onEvent(.installed(artifact.path)) }
        case let .failure(failure):
            onEvent(.line(failure.message))
            // The detail is the engine's specific reason — which file, which
            // limit — so it always goes to the log even when the failure card
            // has localized copy for the code.
            if let detail = failure.detail, !detail.isEmpty {
                onEvent(.line(detail))
            }
            // A non-blocking failure is one the engine recovered from, so the run
            // goes on and must not be reported as failed.
            guard failure.blocking else { return }
            let keys = Self.knownCodes[failure.code]
            lastFailure = FailureReason(raw: failure.message,
                                        causeKey: keys?.causeKey,
                                        fixKey: keys?.fixKey,
                                        detail: failure.detail)
        case let .issue(issue):
            // Warnings are report-only, but "copy the log" is the failure card's
            // advice, so a warning the engine emitted must land in that log —
            // otherwise a WAR-sloppy store extension converts with zero signal.
            if issue.severity != "error" {
                onEvent(.line("warning [\(issue.category)]: \(issue.message)"))
            }
        case .transform, .result:
            // The report writes these down and the compatibility check reads the
            // blocking issues; the pipeline only drives the screen.
            break
        }
    }

    /// The engine process ended. The slot is handed back first and always, so a
    /// cancelled run can't keep it. Only the attempt that is still current reports.
    private func finish(_ code: Int32, args: [String], token held: CLILease.Token, generation: Int) {
        token = nil
        releasing = Task { await lease.release(held) }
        guard generation == self.generation else { return }
        // `onExit` fired after the engine recorded its outcome, so this reads the
        // real one: a timeout is not the same event as a cancel.
        let timedOut = engine.lastOutcome == .timedOut
        onEvent(.exited(Exit(code: code, args: args, failure: lastFailure, timedOut: timedOut,
                             contract: engineContractVersion != nil)))
    }

    // MARK: - CLI output

    /// The CLI's own failure text, recognised by the `✗` it prefixes errors with.
    /// Returns nil for anything else, so ordinary progress lines never masquerade
    /// as a reason. A known reason also carries its plain cause and next step.
    static func errorReason(in line: String) -> FailureReason? {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        guard trimmed.hasPrefix("✗") else { return nil }
        let text = trimmed.dropFirst().trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return nil }
        if let known = knownFailures.first(where: { text.hasPrefix($0.prefix) }) {
            return FailureReason(raw: text, causeKey: known.causeKey, fixKey: known.fixKey, detail: nil)
        }
        return FailureReason(raw: text, causeKey: nil, fixKey: nil, detail: nil)
    }

    /// The failure card's text for a CLI reason: the plain cause and the next step
    /// when the reason is in the table, otherwise the CLI's own words. The raw
    /// line stays in the log either way.
    static func failureText(for reason: FailureReason) -> String {
        guard let causeKey = reason.causeKey, let fixKey = reason.fixKey else {
            // No copy for this code: the engine's own sentence, plus its detail
            // when it carried one, so the card still says *why*.
            return reason.detail.map { "\(reason.raw) — \($0)" } ?? reason.raw
        }
        return "\(T(causeKey)) \(T(fixKey))"
    }

    /// Known CLI failures, matched by the start of the reason text. Each maps to
    /// copy keys in the copy tables (see `failure.cause.*` and `failure.fix.*`).
    /// This table exists for the prose engine only; the native engine names its
    /// failures by code, and `knownCodes` carries the same failures in that
    /// vocabulary plus `INPUT_UNREADABLE`, which the prose engine had no heading
    /// for.
    private static let knownFailures: [(prefix: String, causeKey: String, fixKey: String)] = [
        ("Build failed", "failure.cause.build_failed", "failure.fix.build_failed"),
        ("Packager did not produce", "failure.cause.packager", "failure.fix.packager"),
        ("Bundle identifier mismatch", "failure.cause.bundle_id", "failure.fix.retry_or_report"),
        ("Input not found", "failure.cause.input_missing", "failure.fix.input_missing"),
        ("Conversion did not complete", "failure.cause.incomplete", "failure.fix.retry_or_report"),
    ]

    /// The failure codes the copy tables carry, with the keys they read. The
    /// contract's other codes are absent here, so a failure the tables don't know
    /// shows the engine's own sentence plus its `detail`; the tables grow the
    /// rest as their copy lands, and a code with no entry costs nobody an error
    /// path.
    private static let knownCodes: [String: (causeKey: String, fixKey: String)] = [
        "BUILD_FAILED": ("failure.cause.build_failed", "failure.fix.build_failed"),
        "PACKAGER_NO_OUTPUT": ("failure.cause.packager", "failure.fix.packager"),
        "BUNDLE_ID_MISMATCH": ("failure.cause.bundle_id", "failure.fix.retry_or_report"),
        "INPUT_NOT_FOUND": ("failure.cause.input_missing", "failure.fix.input_missing"),
        "INPUT_UNREADABLE": ("failure.cause.input_unreadable", "failure.fix.input_unreadable"),
        "CONVERSION_INCOMPLETE": ("failure.cause.incomplete", "failure.fix.retry_or_report"),
    ]
}
