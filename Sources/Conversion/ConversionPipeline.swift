import Foundation

/// The engine a run is driven through. `CLIRunner` is the live one. The caller
/// holds the engine slot for the whole run, and `onLine` and `onExit` arrive on
/// the main queue. `cancel()` is called from the engine lease's executor, so it
/// must be safe to call from any thread.
protocol ConversionEngine: AnyObject, Sendable {
    func run(args: [String],
             onLine: @escaping (String) -> Void,
             onExit: @escaping (Int32) -> Void) throws
    func cancel()
}

extension CLIRunner: ConversionEngine {}

/// A `✗` line the CLI printed. `raw` is always the CLI's own text. `causeKey` and
/// `fixKey` are copy keys, set only when the line is one the failure table knows.
struct FailureReason: Equatable {
    let raw: String
    let causeKey: String?
    let fixKey: String?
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
    }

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
            try engine.run(
                args: args,
                onLine: { [weak self] line in self?.receive(line, generation: generation) },
                onExit: { [weak self] code in
                    self?.finish(code, args: args, token: held, generation: generation)
                })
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

    /// Reads one line of engine output: the log line, then the installed path and
    /// the phase it names, in that order.
    private func receive(_ line: String, generation: Int) {
        guard generation == self.generation else { return }
        let clean = ConversionOutput.stripANSI(line)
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

    /// The engine process ended. The slot is handed back first and always, so a
    /// cancelled run can't keep it. Only the attempt that is still current reports.
    private func finish(_ code: Int32, args: [String], token held: CLILease.Token, generation: Int) {
        token = nil
        releasing = Task { await lease.release(held) }
        guard generation == self.generation else { return }
        onEvent(.exited(Exit(code: code, args: args, failure: lastFailure)))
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
            return FailureReason(raw: text, causeKey: known.causeKey, fixKey: known.fixKey)
        }
        return FailureReason(raw: text, causeKey: nil, fixKey: nil)
    }

    /// The failure card's text for a CLI reason: the plain cause and the next step
    /// when the reason is in the table, otherwise the CLI's own words. The raw
    /// line stays in the log either way.
    static func failureText(for reason: FailureReason) -> String {
        guard let causeKey = reason.causeKey, let fixKey = reason.fixKey else { return reason.raw }
        return "\(T(causeKey)) \(T(fixKey))"
    }

    /// Known CLI failures, matched by the start of the reason text. Each maps to
    /// copy keys in the copy tables (see `failure.cause.*` and `failure.fix.*`).
    private static let knownFailures: [(prefix: String, causeKey: String, fixKey: String)] = [
        ("Build failed", "failure.cause.build_failed", "failure.fix.build_failed"),
        ("Packager did not produce", "failure.cause.packager", "failure.fix.packager"),
        ("Bundle identifier mismatch", "failure.cause.bundle_id", "failure.fix.retry_or_report"),
        ("Input not found", "failure.cause.input_missing", "failure.fix.input_missing"),
        ("Conversion did not complete", "failure.cause.incomplete", "failure.fix.retry_or_report"),
    ]
}
