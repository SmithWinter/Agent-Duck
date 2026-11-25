import AppKit
import Foundation

/// The Xcode and signing answers that Convert needs. They take several process
/// launches and a keychain scan, so they are measured off the main actor and
/// cached. The cache is dropped whenever the app becomes active again, because
/// that is when a user may have changed Xcode or signed in to an Apple account.
final class ToolchainProbe: @unchecked Sendable {
    static let shared = ToolchainProbe(measure: ToolchainProbe.measureLive)

    struct Snapshot: Equatable, Sendable {
        let xcode: CLIRunner.XcodeStatus
        let teams: [SigningAccount.Team]
        /// Whether Xcode knows about any Apple ID. This tells "never signed in"
        /// apart from "signed in, but no signing certificate yet".
        let xcodeAccountPresent: Bool
    }

    /// The live measurement, using the same checks Convert ran on the main actor.
    static let measureLive: @Sendable () -> Snapshot = {
        Snapshot(xcode: CLIRunner.xcodeStatus(),
                 teams: SigningAccount.availableTeams(),
                 xcodeAccountPresent: SigningAccount.xcodeAccountPresent())
    }

    private let measure: @Sendable () -> Snapshot
    private let lock = NSLock()
    private var cached: Snapshot?
    private var inFlight: Task<Snapshot, Never>?
    /// Bumped on every invalidation, so a measurement that started before it is
    /// never cached.
    private var epoch = 0

    init(measure: @escaping @Sendable () -> Snapshot) {
        self.measure = measure
        // The observer runs synchronously on the posting thread, so the cache is
        // already dropped when a focus-driven recheck reads it.
        NotificationCenter.default.addObserver(
            forName: NSApplication.didBecomeActiveNotification, object: nil, queue: nil
        ) { [weak self] _ in
            self?.invalidate()
        }
    }

    /// The current answer. The first call measures off the main actor, and
    /// concurrent callers share that one measurement.
    func snapshot() async -> Snapshot {
        let claim: (value: Snapshot?, task: Task<Snapshot, Never>?, epoch: Int) = locked {
            if let cached { return (cached, nil, epoch) }
            if let inFlight { return (nil, inFlight, epoch) }
            let task = Task.detached(priority: .userInitiated) { [measure] in
                // The measurement launches tools and scans the keychain, each of
                // which blocks the thread it waits on, so the blocking runs on a
                // thread of its own and this task only awaits it. The in-flight
                // task is never cancelled, so the inline fallback is unreachable;
                // it exists so a cancelled wait still returns an answer.
                await (try? ProcessSupervisor.offPool(measure)) ?? measure()
            }
            inFlight = task
            return (nil, task, epoch)
        }
        if let value = claim.value { return value }
        guard let task = claim.task else {
            preconditionFailure("a snapshot without a cached value always has a measurement in flight")
        }
        let value = await task.value
        locked {
            if epoch == claim.epoch {
                cached = value
                inFlight = nil
            }
        }
        return value
    }

    /// The `.app` of the best Xcode on disk, for "Open Xcode" actions. A Spotlight
    /// search backs it and can take a while, so it runs off the main actor. It is
    /// not cached, because it is asked for only on a click.
    func installedXcodeApp() async -> URL? {
        await Self.measureOffMain { CLIRunner.installedXcodeApp() }
    }

    /// Runs blocking `work` on a thread of its own and returns its value, so the
    /// main actor never waits on a process launch or a disk scan — and neither
    /// does a cooperative-pool thread, which a parked `runSync` would starve.
    static func measureOffMain<T: Sendable>(_ work: @escaping @Sendable () -> T) async -> T {
        await (try? ProcessSupervisor.offPool(work)) ?? work()
    }

    /// Forgets the cached answer. The next `snapshot()` measures again, and a
    /// measurement already running is not cached.
    func invalidate() {
        locked {
            epoch += 1
            cached = nil
            inFlight = nil
        }
    }

    private func locked<T>(_ body: () -> T) -> T {
        lock.lock()
        defer { lock.unlock() }
        return body()
    }
}
