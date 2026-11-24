import Foundation

/// Why a manifest could not be loaded.
///
/// The distinction matters to the user: a missing manifest means the archive is
/// not an extension at all, while an unparseable one means it is an extension
/// with a broken file. The app shows a different fix for each.
public enum ManifestLoadError: Error, Equatable {
    case missing(root: String, entries: [String])
    case unreadable(String)
    case invalidJSON(String)
    case invalid(ManifestError)
}

extension Manifest {
    public static let fileName = "manifest.json"

    /// The directory that actually holds `manifest.json`.
    ///
    /// Chrome's own archives put it at the root. A user who zips a folder gets it
    /// one level down, and reporting "not a browser extension" for a perfectly
    /// good extension is a bad answer. Descending is only done when there is
    /// exactly one candidate, so an archive with several top-level directories
    /// still reports what it found instead of guessing.
    public static func resolveRoot(_ root: URL) -> URL {
        if FileManager.default.fileExists(atPath: root.appendingPathComponent(fileName).path) {
            return root
        }
        let entries = ((try? FileManager.default.contentsOfDirectory(atPath: root.path)) ?? [])
            .filter { $0 != ".DS_Store" && $0 != "__MACOSX" }
        guard entries.count == 1, let only = entries.first else { return root }
        let candidate = root.appendingPathComponent(only, isDirectory: true)
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: candidate.path, isDirectory: &isDirectory),
              isDirectory.boolValue,
              FileManager.default.fileExists(atPath: candidate.appendingPathComponent(fileName).path) else {
            return root
        }
        return candidate
    }

    /// Reads and parses `manifest.json` from an extracted extension.
    public static func load(from root: URL) throws -> Manifest {
        let path = root.appendingPathComponent(Manifest.fileName)
        guard FileManager.default.fileExists(atPath: path.path) else {
            // Name what IS there. The usual cause is an archive holding something
            // else — a store page saved as .zip, a source tarball, an extension
            // nested two levels deep — and the listing says which at a glance.
            let entries = ((try? FileManager.default.contentsOfDirectory(atPath: root.path)) ?? [])
                .filter { $0 != ".DS_Store" && $0 != "__MACOSX" }
                .sorted()
            throw ManifestLoadError.missing(root: root.path, entries: entries)
        }
        guard let text = try? String(contentsOf: path, encoding: .utf8) else {
            throw ManifestLoadError.unreadable(path.path)
        }
        let document: JSONValue
        do {
            document = try JSONC.parse(text)
        } catch {
            throw ManifestLoadError.invalidJSON("\(error)")
        }
        do {
            return try Manifest.parse(document)
        } catch let error as ManifestError {
            throw ManifestLoadError.invalid(error)
        }
    }
}
