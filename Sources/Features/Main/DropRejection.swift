import Foundation

/// Why a dropped item can't be converted. The verdict is plain data, so it can
/// cross from the background check back to the main window.
enum DropRejection: CaseIterable, Hashable, Sendable {
    /// A file or folder with no readable Chrome extension manifest.
    case notExtension
    /// A web address, such as a Chrome Web Store link dragged from a browser.
    case webAddress
    /// The drop carried an item Vibeduck could not load.
    case unreadable
    /// A Chrome Web Store address whose extension id is not valid. Only a dropped or
    /// pasted address can produce it, never a file check.
    case invalidStoreLink

    /// The copy key of the message that explains this refusal.
    var messageKey: String {
        switch self {
        case .notExtension:     return "drop.rejected.not_extension"
        case .webAddress:       return "drop.rejected.web_url"
        case .unreadable:       return "drop.rejected.unreadable"
        case .invalidStoreLink: return "webstore.error.invalid"
        }
    }

    /// The verdict for a dropped URL, or nil when it can be converted. Reading a
    /// .zip or .crx extracts it, so this blocks: call it off the main thread.
    static func check(_ url: URL) -> DropRejection? {
        guard url.isFileURL else { return .webAddress }
        // The inspector falls back to a name-only result for anything it can't
        // read. Chrome requires a manifest version, so a result without one means
        // there is no extension manifest to convert.
        let info = ExtensionInspector.inspectSync(path: url.path)
        guard let version = info?.version, !version.isEmpty else { return .notExtension }
        return nil
    }

    /// Queue entries for a multi-item drop. A refused item is queued as well, and
    /// its prepare step fails with the refusal, so it shows as a failed row in the
    /// batch panel instead of vanishing. Blocking, like `check`. `messages` holds
    /// the text for each refusal, looked up on the main actor beforehand.
    static func queueItems(for urls: [URL], messages: [DropRejection: String]) -> [QueueItem] {
        urls.map { url in
            if let rejection = check(url) {
                let text = messages[rejection] ?? ""
                return QueueItem(name: url.isFileURL ? url.lastPathComponent : url.absoluteString) {
                    throw DroppedItemError(errorDescription: text)
                }
            }
            return QueueItem.file(url)
        }
    }
}

/// The failure a refused item reports to the batch panel.
struct DroppedItemError: LocalizedError {
    let errorDescription: String?
}
