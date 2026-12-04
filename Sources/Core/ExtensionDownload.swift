import Foundation

/// Fetches an extension package from a plain web address, for the "convert from a
/// link" shortcut. The Chrome Web Store's own packages go through `ChromeStore`;
/// this is the path for everything else a shortcut hands over — a project's
/// release archive, a self-hosted `.crx`.
///
/// The bytes decide what the file is, not its name: a link that answers with an
/// HTML error page fails here, instead of being handed to the converter as a
/// package and failing deep inside it.
///
/// The body is refused the moment it is known to be too big: a declared length
/// over the cap is answered before a byte is read, and a body with no declared
/// length is counted while it is written and abandoned the moment it passes the
/// cap. A hostile link therefore costs neither the disk nor the wait.
enum ExtensionDownload {
    enum Failure: LocalizedError {
        /// Not an http(s) address, or one with no host.
        case notWebAddress
        /// The server answered, but not with a package.
        case status(Int)
        /// The body was neither a zip nor a crx.
        case notAPackage
        /// A zero-byte body.
        case empty
        /// Larger than `maxBytes`.
        case tooLarge

        var errorDescription: String? {
            switch self {
            case .notWebAddress:
                return String(localized: "That link isn't a web address. Use one that starts with http:// or https://.")
            case let .status(code):
                return String(localized: "The download failed with status \(code).")
            case .notAPackage:
                return String(localized: "That link didn't return a .zip or .crx file.")
            case .empty:
                return String(localized: "That link returned an empty file.")
            case .tooLarge:
                return String(localized: "That file is larger than 512 MB, so Agent Duck won't download it.")
            }
        }
    }

    /// What a package's first bytes say it is.
    enum Kind: Equatable {
        case zip
        case crx

        var fileExtension: String {
            switch self {
            case .zip: return "zip"
            case .crx: return "crx"
            }
        }
    }

    /// The largest package this path accepts. A conversion already caps its own
    /// unpacking; this bound stops a bad link from filling the disk first.
    static let maxBytes = 512 * 1024 * 1024

    /// How long the server may go quiet before the fetch is given up on.
    static let requestTimeout: TimeInterval = 60

    /// The ceiling for the whole response, so a server that dribbles bytes cannot
    /// hold a download open forever. Both bounds live here and nowhere else.
    static let resourceTimeout: TimeInterval = 300

    /// The configuration these fetches run with: the two timeouts above, and no
    /// cookie jar or disk cache — a package fetch is one request.
    static func configuration(_ base: URLSessionConfiguration = .ephemeral) -> URLSessionConfiguration {
        base.timeoutIntervalForRequest = requestTimeout
        base.timeoutIntervalForResource = resourceTimeout
        return base
    }

    /// Whether a response already says it is too big to fetch, so the body is
    /// never read. A non-positive length means the server declared none, and the
    /// streamed byte count bounds the body instead.
    static func refusesDeclaredSize(_ expectedContentLength: Int64) -> Bool {
        expectedContentLength > 0 && expectedContentLength > Int64(maxBytes)
    }

    /// Whether a body written so far has passed the cap and must be abandoned.
    static func exceedsCap(_ bytesWritten: Int64) -> Bool {
        bytesWritten > Int64(maxBytes)
    }

    /// Whether `url` is something this can fetch at all. Pure, so the rule is
    /// testable without a network.
    static func isWebAddress(_ url: URL) -> Bool {
        guard let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https" else { return false }
        guard let host = url.host, !host.isEmpty else { return false }
        return true
    }

    /// The package type of `name`, read from its leading bytes. Nil when it is
    /// neither a zip ("PK") nor a crx ("Cr24").
    static func kind(ofFileAt url: URL) -> Kind? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        guard let head = try? handle.read(upToCount: 4), head.count == 4 else { return nil }
        if head == Data("Cr24".utf8) { return .crx }
        if head.prefix(2) == Data("PK".utf8) { return .zip }
        return nil
    }

    /// The file name a package is written under: the name the server suggested, or
    /// the link's own last component, reduced to one safe component and given the
    /// extension its bytes call for.
    static func fileName(suggested: String?, url: URL, kind: Kind) -> String {
        for candidate in [suggested, url.lastPathComponent] {
            guard let candidate, !candidate.isEmpty else { continue }
            let base = (candidate as NSString).deletingPathExtension
            let name = SafeName.fileName(base)
            guard name != SafeName.fallback else { continue }
            return "\(name).\(kind.fileExtension)"
        }
        return "\(SafeName.fallback).\(kind.fileExtension)"
    }

    /// Downloads `url` into Caches and returns the package on disk. Throws
    /// `Failure` when the address, the response or the bytes are not a package,
    /// and as soon as the body is known to be too large.
    static func download(from url: URL) async throws -> URL {
        guard isWebAddress(url) else { throw Failure.notWebAddress }
        let fetched = try await CappedResponse.fetch(url)
        do {
            return try package(from: fetched, url: url)
        } catch {
            // A body that turned out not to be a package must not sit in Caches.
            try? FileManager.default.removeItem(at: fetched.file)
            throw error
        }
    }

    /// The finished body, moved into place once it is known to be a package this
    /// app can convert.
    private static func package(from fetched: CappedResponse.Fetched, url: URL) throws -> URL {
        let fm = FileManager.default
        guard fetched.status == 200 else { throw Failure.status(fetched.status) }
        guard let kind = kind(ofFileAt: fetched.file) else { throw Failure.notAPackage }
        let attributes = try? fm.attributesOfItem(atPath: fetched.file.path)
        let size = (attributes?[.size] as? NSNumber)?.intValue ?? 0
        guard size > 0 else { throw Failure.empty }
        // The stream already refuses a body past the cap; this is the same bound
        // on what actually landed, so a chunk past the check cannot slip through.
        guard size <= maxBytes else { throw Failure.tooLarge }
        let dest = fetched.file.deletingLastPathComponent().appendingPathComponent(
            fileName(suggested: fetched.suggestedName, url: url, kind: kind))
        if fm.fileExists(atPath: dest.path) { try fm.removeItem(at: dest) }
        try fm.moveItem(at: fetched.file, to: dest)
        return dest
    }
}

/// One response, streamed into a file of ours while its size is watched. The
/// framework's own download task would write the whole body before any check
/// could refuse it, which is exactly the disk and the wait the cap exists to
/// save.
private final class CappedResponse: NSObject, URLSessionDataDelegate, @unchecked Sendable {
    /// What one fetch produced: the file the body went to, under a temporary
    /// name in the Links folder, and the headers that named it.
    struct Fetched {
        let file: URL
        let status: Int
        let suggestedName: String?
    }

    private let file: URL
    private let lock = NSLock()
    /// Written and read on the session's delegate queue only.
    private var handle: FileHandle?
    private var written: Int64 = 0
    private var status = 0
    private var suggestedName: String?
    private var refusal: ExtensionDownload.Failure?
    /// The wait's bookkeeping, reached from the delegate queue and from `run`.
    private var finished = false
    private var answer: Result<Fetched, Error>?
    private var waiter: CheckedContinuation<Fetched, Error>?

    private init(file: URL) {
        self.file = file
    }

    /// Fetches `url` and answers the file its body was written to. The wait ends
    /// when the body is refused, not when the server stops sending.
    static func fetch(_ url: URL) async throws -> Fetched {
        let folder = AppPaths.cachesRoot.appendingPathComponent("Links", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let scratch = folder.appendingPathComponent("download-\(UUID().uuidString).part")
        guard FileManager.default.createFile(atPath: scratch.path, contents: nil) else {
            throw CocoaError(.fileWriteUnknown)
        }
        let receiver = CappedResponse(file: scratch)
        let session = URLSession(configuration: ExtensionDownload.configuration(),
                                 delegate: receiver, delegateQueue: nil)
        defer { session.finishTasksAndInvalidate() }
        do {
            return try await receiver.run(session.dataTask(with: url))
        } catch {
            try? FileManager.default.removeItem(at: scratch)
            throw error
        }
    }

    /// Starts the task and waits for it. An answer that landed before the wait
    /// began — a task cancelled in the same turn — is handed over here instead of
    /// waiting for a callback that has already fired.
    private func run(_ task: URLSessionDataTask) async throws -> Fetched {
        try await withCheckedThrowingContinuation { continuation in
            lock.lock()
            let early = answer
            answer = nil
            if early == nil { waiter = continuation }
            lock.unlock()
            if let early {
                continuation.resume(with: early)
            } else {
                task.resume()
            }
        }
    }

    /// Resolves the wait once. The second caller is dropped, so a cancel that
    /// lands after the file was written cannot answer twice.
    private func finish(_ outcome: Result<Fetched, Error>) {
        lock.lock()
        guard !finished else {
            lock.unlock()
            return
        }
        finished = true
        let waiting = waiter
        waiter = nil
        if waiting == nil { answer = outcome }
        lock.unlock()
        waiting?.resume(with: outcome)
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask,
                    didReceive response: URLResponse,
                    completionHandler: @escaping (URLSession.ResponseDisposition) -> Void) {
        status = (response as? HTTPURLResponse)?.statusCode ?? 200
        suggestedName = response.suggestedFilename
        // A redirect answers more than once: the handle belongs to the body that
        // follows the last response.
        try? handle?.close()
        handle = nil
        // The refusal the cap exists for: a body the server already declares too
        // big is answered here, before any of it is read.
        if ExtensionDownload.refusesDeclaredSize(response.expectedContentLength) {
            refusal = .tooLarge
            completionHandler(.cancel)
            return
        }
        handle = FileHandle(forWritingAtPath: file.path)
        completionHandler(.allow)
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        let next = written + Int64(data.count)
        // With no declared length this count is the only bound on the body.
        if ExtensionDownload.exceedsCap(next) {
            refusal = .tooLarge
            dataTask.cancel()
            return
        }
        guard let handle else { return }
        do {
            try handle.write(contentsOf: data)
            written = next
        } catch {
            // A body that could not be written is not a package, and the caller
            // must not be left waiting for a task that is about to be cancelled.
            refusal = nil
            dataTask.cancel()
            finish(.failure(error))
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        try? handle?.close()
        handle = nil
        if let refusal {
            finish(.failure(refusal))
            return
        }
        if let error {
            finish(.failure(error))
            return
        }
        finish(.success(Fetched(file: file, status: status, suggestedName: suggestedName)))
    }
}
