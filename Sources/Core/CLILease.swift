import Foundation

/// The single owner of the engine slot. The engine (node plus viaduct) runs one
/// job at a time, and every job holds the slot for its whole life: user
/// conversions, store auto-update rebuilds and one-off queries.
///
/// A caller takes the slot with `acquire`, gives it back with `release`, and
/// stops only its own job with `cancel(_:)`.
actor CLILease {
    static let shared = CLILease()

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

    init() {
        var captured: AsyncStream<Bool>.Continuation?
        holdChanges = AsyncStream<Bool> { captured = $0 }
        // AsyncStream calls its builder synchronously, so the continuation is set here.
        holdContinuation = captured!
    }

    /// The owner holding the slot right now, or nil when it is free.
    var currentOwner: Owner? { holder?.token.owner }

    /// Waits for the slot and then holds it for `owner`. Waiters are served in
    /// arrival order.
    func acquire(owner: Owner) async -> Token {
        if holder == nil { return grant(owner) }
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
}
