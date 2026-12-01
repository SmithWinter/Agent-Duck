import Foundation

/// Fetches an extension package from a plain web address, for the "convert from a
/// link" shortcut. The Chrome Web Store's own packages go through `ChromeStore`;
/// this is the path for everything else a shortcut hands over — a project's
/// release archive, a self-hosted `.crx`.
///
/// The bytes decide what the file is, not its name: a link that answers with an
/// HTML error page fails here, instead of being handed to the converter as a
/// package and failing deep inside it.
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
    /// `Failure` when the address, the response or the bytes are not a package.
    static func download(from url: URL, session: URLSession = .shared) async throws -> URL {
        guard isWebAddress(url) else { throw Failure.notWebAddress }
        let (temp, response) = try await session.download(from: url)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 200
        guard status == 200 else {
            try? FileManager.default.removeItem(at: temp)
            throw Failure.status(status)
        }
        guard let kind = kind(ofFileAt: temp) else {
            try? FileManager.default.removeItem(at: temp)
            throw Failure.notAPackage
        }
        let fm = FileManager.default
        let attributes = try? fm.attributesOfItem(atPath: temp.path)
        let size = (attributes?[.size] as? NSNumber)?.intValue ?? 0
        guard size > 0 else {
            try? fm.removeItem(at: temp)
            throw Failure.empty
        }
        guard size <= maxBytes else {
            try? fm.removeItem(at: temp)
            throw Failure.tooLarge
        }
        // Packages from links live beside the store's own, so the launch sweep that
        // clears the caches takes them with it.
        let folder = AppPaths.cachesRoot.appendingPathComponent("Links", isDirectory: true)
        try fm.createDirectory(at: folder, withIntermediateDirectories: true)
        let dest = folder.appendingPathComponent(
            fileName(suggested: response.suggestedFilename, url: url, kind: kind))
        if fm.fileExists(atPath: dest.path) { try fm.removeItem(at: dest) }
        try fm.moveItem(at: temp, to: dest)
        return dest
    }
}
