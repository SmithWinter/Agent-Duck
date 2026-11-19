import Foundation

/// The single owner of the engine slot. The engine (node plus viaduct) runs one
/// job at a time, and every job holds the slot for its whole life: user
/// conversions, store auto-update rebuilds and one-off queries.
///
/// A caller takes the slot with `acquire`, gives it back with `release`, and
/// stops only its own job with `cancel(_:)`.
///
/// The slot is guarded twice. In memory, `holder` and `waiters` queue jobs inside
/// one process. Across processes, an exclusive `flock` on `engine.lock` keeps a
/// second copy of the app from running a job at the same time: two instances
/// would otherwise lose each other's history records and install over the same
/// `.app`. `shared` is the only lease that takes the file lock; a lease built
/// without a `lockURL` is in-process only, which is what a test wants.
actor CLILease {
    static let shared = CLILease(lockURL: AppPaths.supportRoot.appendingPathComponent("engine.lock"))

    /// Why the slot could not be taken. Both cases mean another copy of the app
    /// owns the engine on this Mac.
    enum LeaseError: LocalizedError {
        case anotherInstanceIsRunning
        case cannotLock(Int32)

        var errorDescription: String? {
            switch self {
            case .anotherInstanceIsRunning:
                return "Agent Duck is already running in another window."
            case .cannotLock(let code):
                return "Could not lock the engine slot (errno \(code))."
            }
        }
    }

    /// Who holds the slot. Used for diagnostics and to label the wait in the log.
    enum Owner: String, Sendable {
        case conversion
        case autoUpdate
        case query
    }

    /// Proof of holding the slot. Only the lease creates tokens, and a token only
    /// means something while it is the current holder.
    struct Token: Hashable, Sendable {
        fileprivate let id: UUID
        let owner: Owner
    }

    /// Whether the slot is held, one value per change, in order. The UI reads it
    /// to disable engine controls.
    nonisolated let holdChanges: AsyncStream<Bool>
    private let holdContinuation: AsyncStream<Bool>.Continuation

    private struct Holder {
        let token: Token
        var cancel: (@Sendable () -> Void)?
    }

    private var holder: Holder?
    private var waiters: [(owner: Owner, resume: CheckedContinuation<Token, Never>)] = []

    /// The file this lease locks, or nil for an in-process-only lease.
    private let lockURL: URL?
    /// The open descriptor holding the lock. Closing it releases the lock, and so
    /// does the process dying, so a crash never leaves a stale lock behind.
    private var lockFD: Int32 = -1

    init(lockURL: URL? = nil) {
        self.lockURL = lockURL
        var captured: AsyncStream<Bool>.Continuation?
        holdChanges = AsyncStream<Bool> { captured = $0 }
        // AsyncStream calls its builder synchronously, so the continuation is set here.
        holdContinuation = captured!
    }

    /// The owner holding the slot right now, or nil when it is free.
    var currentOwner: Owner? { holder?.token.owner }

    /// Waits for the slot and then holds it for `owner`. Waiters are served in
    /// arrival order. Throws when another copy of the app owns the engine.
    func acquire(owner: Owner) async throws -> Token {
        if holder == nil {
            try acquireFileLock()
            return grant(owner)
        }
        return await withCheckedContinuation { waiters.append((owner: owner, resume: $0)) }
    }

    /// Gives the slot back to the first waiter. Releasing a token that is not the
    /// holder is a programming error.
    func release(_ token: Token) {
        guard holder?.token == token else {
            assertionFailure("CLILease.release called with a token that does not hold the slot")
            return
        }
        holder = nil
        holdContinuation.yield(false)
        // A waiter keeps the file lock: the slot never goes free between the two.
        if waiters.isEmpty { releaseFileLock() }
        handOff()
    }

    /// Registers how to stop the job holding `token`. Returns false when `token`
    /// no longer holds the slot, and the caller must then not start its job.
    func attach(_ token: Token, cancel: @escaping @Sendable () -> Void) -> Bool {
        guard holder?.token == token else { return false }
        holder?.cancel = cancel
        return true
    }

    /// Stops the job that holds `token`. A token that no longer holds the slot does
    /// nothing, so a late cancel can never reach the next owner's job.
    func cancel(_ token: Token) {
        guard let current = holder, current.token == token, let stop = current.cancel else { return }
        stop()
    }

    private func grant(_ owner: Owner) -> Token {
        let token = Token(id: UUID(), owner: owner)
        holder = Holder(token: token, cancel: nil)
        holdContinuation.yield(true)
        return token
    }

    private func handOff() {
        guard holder == nil, !waiters.isEmpty else { return }
        let next = waiters.removeFirst()
        next.resume.resume(returning: grant(next.owner))
    }

    /// Takes the cross-process lock. `O_EXLOCK` is a BSD extension: the kernel
    /// grants it with the open, and drops it when the descriptor closes or the
    /// process dies, so there is no lock file to clean up after a crash.
    private func acquireFileLock() throws {
        guard let lockURL, lockFD < 0 else { return }
        try? FileManager.default.createDirectory(at: lockURL.deletingLastPathComponent(),
                                                 withIntermediateDirectories: true)
        let fd = open(lockURL.path, O_CREAT | O_EXLOCK | O_NONBLOCK | O_RDWR, 0o600)
        guard fd >= 0 else {
            if errno == EWOULDBLOCK { throw LeaseError.anotherInstanceIsRunning }
            throw LeaseError.cannotLock(errno)
        }
        lockFD = fd
    }

    private func releaseFileLock() {
        guard lockFD >= 0 else { return }
        close(lockFD)
        lockFD = -1
    }
}
