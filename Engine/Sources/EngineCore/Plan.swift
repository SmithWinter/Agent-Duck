import EngineQuirks
import Foundation

/// What the engine intends to do, decided before it touches a byte.
///
/// Spec: `docs/architecture/migration.md` §5 — "một plan rỗng là hợp lệ và phải
/// nói ra, không được im lặng". An empty plan is a fact about the extension, not
/// a failure, so it is reported as an `issue` with severity `info` rather than
/// swallowed.
public struct Plan: Sendable {
    public struct Entry: Sendable {
        public let transform: TransformID
        public let quirk: QuirkID?
        /// The quirk record's per-file ceiling, reported as `budgetBytes`.
        public let budgetBytes: Int
        /// Files this transform may touch, relative to the staged root.
        public let files: [String]
    }

    public let entries: [Entry]

    public init(entries: [Entry]) {
        self.entries = entries
    }

    public var isEmpty: Bool { entries.allSatisfy(\.files.isEmpty) }

    public var transformCount: Int { entries.filter { !$0.files.isEmpty }.count }

    public var files: [String] {
        Set(entries.flatMap(\.files)).sorted()
    }

    public var fileCount: Int { files.count }
}

public enum Planner {
    /// Directories that are never part of a shipped extension. `node_modules` is
    /// dev cruft; `__MACOSX` is what Finder adds to a zip.
    static let skippedDirectories: Set<String> = ["node_modules", "__MACOSX", ".git"]

    /// Every file a transform could touch, relative to `root`, sorted.
    ///
    /// Sorted because the report and the event order must be reproducible: two
    /// runs over the same extension have to produce the same stdout.
    public static func candidateFiles(root: URL) -> [String] {
        let manager = FileManager.default
        guard let walker = manager.enumerator(
            at: root,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) else { return [] }

        let rootPath = root.standardizedFileURL.path
        var found: [String] = []

        for case let url as URL in walker {
            let name = url.lastPathComponent
            let isDirectory = (try? url.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory ?? false
            if isDirectory {
                if skippedDirectories.contains(name) { walker.skipDescendants() }
                continue
            }
            guard ScriptLanguage.detect(path: name) != nil else { continue }

            let full = url.standardizedFileURL.path
            guard full.hasPrefix(rootPath + "/") else { continue }
            found.append(String(full.dropFirst(rootPath.count + 1)))
        }
        return found.sorted()
    }

    public static func plan(model: ExtensionModel, registry: TransformRegistry) -> Plan {
        let facts = ManifestFacts(manifest: model.manifest)
        let files = candidateFiles(root: model.root)

        var entries: [Plan.Entry] = []
        for transform in registry.transforms {
            let quirk = registry.quirk(for: transform.id)
            let targets = files.filter { path in
                guard let language = ScriptLanguage.detect(path: path) else { return false }
                return transform.mayApply(to: path, language: language, facts: facts)
            }
            entries.append(
                Plan.Entry(
                    transform: transform.id,
                    quirk: quirk?.id,
                    budgetBytes: quirk?.budgetBytes ?? 0,
                    files: targets
                )
            )
        }
        return Plan(entries: entries)
    }
}
