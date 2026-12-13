import Foundation

/// Watches the folders converted apps live in, so an app dragged to the Trash in
/// Finder reaches the health monitor within a second or two instead of at the next
/// launch or six-hour scan.
///
/// A folder descriptor reports writes to the folder itself, and "Move to Trash" is
/// a rename inside it, so the event lands here. The descriptor is opened read-only
/// (`O_EVTONLY`); a folder that cannot be opened is simply not watched, and the
/// activation and periodic scans still cover it.
@MainActor
final class InstallFolderWatcher {
    private var sources: [String: DispatchSourceFileSystemObject] = [:]
    private var onChange: (@MainActor () -> Void)?
    private let queue = DispatchQueue(label: "vibeduck.install-folders", qos: .utility)

    /// Replaces the watched set. A folder that stays in the set keeps its
    /// descriptor, so a history change does not re-arm the watcher.
    func update(folders: Set<String>, onChange: @escaping @MainActor () -> Void) {
        self.onChange = onChange
        for (path, source) in sources where !folders.contains(path) {
            source.cancel()
            sources[path] = nil
        }
        for folder in folders where sources[folder] == nil {
            guard let source = Self.makeSource(folder: folder, queue: queue, fire: { [weak self] in
                Task { @MainActor in self?.onChange?() }
            }) else { continue }
            sources[folder] = source
        }
    }

    /// Closes every descriptor. Calling it twice is safe.
    func stop() {
        for source in sources.values { source.cancel() }
        sources.removeAll()
        onChange = nil
    }

    /// One folder descriptor, or nil when the folder can't be opened — a volume
    /// that is gone, a folder this process can't read.
    private static func makeSource(folder: String, queue: DispatchQueue,
                                   fire: @escaping @Sendable () -> Void) -> DispatchSourceFileSystemObject? {
        let descriptor = open(folder, O_EVTONLY)
        guard descriptor >= 0 else { return nil }
        let source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: descriptor,
            eventMask: [.write, .delete, .rename],
            queue: queue)
        source.setEventHandler(handler: fire)
        source.setCancelHandler { close(descriptor) }
        source.resume()
        return source
    }
}
