import Foundation

/// The single owner of the engine slot. The engine (node plus viaduct) runs one
/// job at a time, and every job holds the slot for its whole life: user
/// conversions, store auto-update rebuilds, one-off queries and engine swaps.
///
/// A caller takes the slot with `acquire`, gives it back with `release`, and
/// stops only its own job with `cancel(_:)`. A deferred engine swap runs on the
/// release that frees the slot, before any waiter gets it.
actor CLILease {
    static let shared = CLILease()

    /// Who holds the slot. Used for diagnostics and to label the wait in the log.
    enum Owner: String, Sendable {
        case conversion
        case autoUpdate
        case query
        case engineSwap
    }

    /// Proof of holding the slot. Only the lease creates tokens, and a token only
    /// means something while it is the current holder.
    struct Token: Hashable, Sendable {
        fileprivate let id: UUID
        let owner: Owner
    }

    /// Engine work that needs the slot. `apply` changes the installed engine.
    /// `discard` cleans up the staged copy when a newer swap replaces this one
    /// before it runs.
    struct DeferredSwap: Sendable {
        let apply: @Sendable () -> Void
        let discard: @Sendable () -> Void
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
    /// Only ever set while the slot is held. Releasing the slot takes it.
    private var deferredSwap: DeferredSwap?

    init() {
        var captured: AsyncStream<Bool>.Continuation?
        holdChanges = AsyncStream<Bool> { captured = $0 }
        // AsyncStream calls its builder synchronously, so the continuation is set here.
        holdContinuation = captured!
    }

    /// The owner holding the slot right now, or nil when it is free.
    var currentOwner: Owner? { holder?.token.owner }

    /// Waits for the slot and then holds it for `owner`. Waiters are served in
    /// arrival order, after any deferred engine swap.
    func acquire(owner: Owner) async -> Token {
        if holder == nil { return grant(owner) }
        return await withCheckedContinuation { waiters.append((owner: owner, resume: $0)) }
    }

    /// Gives the slot back. A deferred swap runs next, then the first waiter.
    /// Releasing a token that is not the holder is a programming error.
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

    /// Applies an engine swap under the slot. When the slot is free the swap runs
    /// now and this returns after it. Otherwise the swap is kept and runs when the
    /// current holder releases. A newer request replaces a waiting one, and the
    /// replaced request's `discard` runs.
    func requestEngineSwap(_ swap: DeferredSwap) async {
        guard holder == nil else {
            deferredSwap?.discard()
            deferredSwap = swap
            return
        }
        let token = grant(.engineSwap)
        await Task.detached { swap.apply() }.value
        release(token)
    }

    private func grant(_ owner: Owner) -> Token {
        let token = Token(id: UUID(), owner: owner)
        holder = Holder(token: token, cancel: nil)
        holdContinuation.yield(true)
        return token
    }

    private func handOff() {
        guard holder == nil else { return }
        if let swap = deferredSwap {
            deferredSwap = nil
            let token = grant(.engineSwap)
            Task.detached { [self] in
                swap.apply()
                await self.release(token)
            }
            return
        }
        if !waiters.isEmpty {
            let next = waiters.removeFirst()
            next.resume.resume(returning: grant(next.owner))
        }
    }
}
