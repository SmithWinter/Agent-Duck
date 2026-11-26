import Foundation

/// Several files dropped or picked at once go through the queue instead of
/// the single-extension card.
enum BatchConvert {
    @MainActor
    static func start(_ urls: [URL], vm: ConverterViewModel) {
        Task {
            // Reading each manifest (and unzipping archives to do it) blocks the
            // thread it waits on, so it runs on a thread of its own rather than a
            // cooperative-pool thread.
            guard let items = try? await ProcessSupervisor.offPool({ urls.map { QueueItem.file($0) } }) else { return }
            ConversionQueue.shared.start(items, vm: vm)
        }
    }

    /// Prepares dropped URLs into queue items and starts the batch on `queue`,
    /// returning whether the queue accepted it. The on-screen flow is reset only
    /// once the batch is accepted, so a refused batch leaves a Delivered card on
    /// screen instead of clearing it into an empty window with nothing running.
    ///
    /// `queue` defaults to the shared one; tests pass their own. Reading archives
    /// blocks, so item preparation runs off the cooperative pool, and the flow is
    /// re-checked afterwards because that read can outlast a state change.
    @MainActor
    static func accept(_ urls: [URL], vm: ConverterViewModel,
                       queue: ConversionQueue = .shared,
                       messages: [DropRejection: String]) async -> Bool {
        guard vm.canStartNewFlow else { return false }
        guard let items = try? await ProcessSupervisor.offPool({
            DropRejection.queueItems(for: urls, messages: messages)
        }) else { return false }
        guard vm.canStartNewFlow else { return false }
        guard queue.start(items, vm: vm) else { return false }
        vm.resetUserFlow()
        return true
    }

    /// Resolve dropped item providers to file URLs, in drop order.
    static func loadURLs(from providers: [NSItemProvider], completion: @escaping ([URL]) -> Void) {
        let group = DispatchGroup()
        var found = [URL?](repeating: nil, count: providers.count)
        let lock = NSLock()
        for (i, provider) in providers.enumerated() {
            group.enter()
            _ = provider.loadObject(ofClass: URL.self) { url, _ in
                lock.lock(); found[i] = url; lock.unlock()
                group.leave()
            }
        }
        group.notify(queue: .main) { completion(found.compactMap { $0 }) }
    }
}
