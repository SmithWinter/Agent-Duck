import EngineManifest
import Foundation

/// What an extension **is**, before anything is changed.
///
/// Stage 3 of `docs/architecture/pipeline.md`. It answers "what is this" and
/// nothing else: every judgement about what needs fixing belongs to `plan`.
public struct ExtensionModel: Sendable {
    public let root: URL
    public let manifest: Manifest
    /// The manifest `name` with `__MSG_*__` resolved. The app name, bundle id and
    /// output directory are derived from this, so a literal token here would
    /// produce `__MSG_extName___Safari`.
    public let displayName: String
    /// Every file the manifest names, sorted. A file named here but dropped
    /// during staging becomes a 404 inside Safari with no error anywhere.
    public let referencedPaths: [String]
    public let scriptPaths: [String]
    public let htmlPaths: [String]

    public init(root: URL, manifest: Manifest) {
        self.root = root
        self.manifest = manifest
        self.displayName = I18n.resolve(
            manifest.name,
            root: root,
            defaultLocale: manifest.defaultLocale
        ) ?? manifest.name

        let paths = ReferencedPaths.collect(from: manifest)
        self.referencedPaths = paths
        self.scriptPaths = paths.filter { $0.hasSuffix(".js") }
        self.htmlPaths = paths.filter { $0.hasSuffix(".html") || $0.hasSuffix(".htm") }
    }

    /// Files the manifest names that are not on disk, WAR entries included. The
    /// emit stage blocks on the required subset (`ReferencedPaths.collectRequired`)
    /// and only warns on web_accessible_resources, so a non-empty value here is not
    /// by itself a broken build — compare against `collectRequired` for the gate.
    public func missingReferencedPaths() -> [String] {
        referencedPaths.filter {
            !FileManager.default.fileExists(atPath: root.appendingPathComponent($0).path)
        }
    }
}
