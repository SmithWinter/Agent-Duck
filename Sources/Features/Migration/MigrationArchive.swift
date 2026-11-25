import SwiftUI
import AppKit
import UniformTypeIdentifiers

/// Moves a set of converted extensions to another Mac. Signatures and installed
/// apps are tied to the Mac that built them, so what travels is the source of
/// each extension plus enough to rebuild it under the same name; the new Mac
/// converts them again through the batch queue.
enum MigrationArchive {
    private static let manifestName = "vibeduck-extensions.json"
    /// Manifest name used by exports made before the rename; imports still read it.
    private static let legacyManifestName = "viaduct-extensions.json"

    struct Entry: Codable {
        var name: String
        var appName: String
        var storeId: String?
        var version: String?
        /// Path inside the archive, nil when the source was gone at export time
        /// (store installs re-download by id instead).
        var source: String?
        var iconPNG: Data?
    }

    /// The format this build writes. 1 is the original manifest, which had a
    /// `format` key. 2 names the field `formatVersion`. Both still import.
    static let formatVersion = 2

    struct Manifest: Codable {
        var formatVersion = MigrationArchive.formatVersion
        var exported: Date
        var extensions: [Entry]

        init(exported: Date, extensions: [Entry]) {
            self.exported = exported
            self.extensions = extensions
        }

        private enum CodingKeys: String, CodingKey {
            case formatVersion, exported, extensions
        }

        private enum LegacyKey: String, CodingKey {
            case format
        }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            // Exports from before the rename carry `format` instead, and no field
            // at all came before that.
            let legacy = try decoder.container(keyedBy: LegacyKey.self)
            formatVersion = try container.decodeIfPresent(Int.self, forKey: .formatVersion)
                ?? legacy.decodeIfPresent(Int.self, forKey: .format)
                ?? 1
            exported = try container.decode(Date.self, forKey: .exported)
            extensions = try container.decode([Entry].self, forKey: .extensions)
        }
    }

    enum Failure: LocalizedError {
        case nothingToExport, notAnArchive, zip(String), newerFormat(Int)
        var errorDescription: String? {
            switch self {
            case .nothingToExport: return String(localized: "There are no converted extensions to export.")
            case .notAnArchive:    return String(localized: "That file isn't an Agent Duck extensions export.")
            case let .zip(why):    return why
            case let .newerFormat(version):
                return String(localized: "This export uses format \(version), which this version of Agent Duck can't read. Update Agent Duck to import it.")
            }
        }
    }

    /// Write every record whose source or store id survives into a zip at `to`.
    /// Returns how many extensions went in. `zip` is the archiver, so a test can
    /// make it fail.
    @discardableResult
    static func export(_ records: [ConversionRecord], to destination: URL,
                       zip: ([String]) throws -> Void = ditto) throws -> Int {
        let fm = FileManager.default
        let work = fm.temporaryDirectory.appendingPathComponent("vibeduck-export-\(UUID().uuidString)")
        let root = work.appendingPathComponent("Agent Duck extensions", isDirectory: true)
        let sources = root.appendingPathComponent("sources", isDirectory: true)
        try fm.createDirectory(at: sources, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: work) }

        var entries: [Entry] = []
        for (i, rec) in records.enumerated() {
            var entry = Entry(name: rec.name, appName: rec.resolvedAppName, storeId: rec.storeId,
                              version: rec.version, source: nil, iconPNG: rec.iconData)
            let src = URL(fileURLWithPath: rec.sourcePath)
            // A seeded copy holds Chrome settings, which never leave this Mac. Such a
            // record goes out as a store id only, or is left out.
            if fm.fileExists(atPath: src.path), !ExtensionSettingsTransfer.holdsSeed(src) {
                let ext = src.pathExtension
                let rel = "sources/\(i)" + (ext.isEmpty ? "" : ".\(ext)")
                try fm.copyItem(at: src, to: root.appendingPathComponent(rel))
                entry.source = rel
            } else if rec.storeId == nil {
                continue   // nothing on either side to rebuild from
            }
            entries.append(entry)
        }
        guard !entries.isEmpty else { throw Failure.nothingToExport }

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        try encoder.encode(Manifest(exported: Date(), extensions: entries))
            .write(to: root.appendingPathComponent(manifestName))

        // The save panel already asked about replacing, but a zip that fails
        // partway must not take the previous export with it: the archive is
        // written beside the destination and moved into place once it is whole.
        let staged = destination.deletingLastPathComponent()
            .appendingPathComponent(".\(destination.lastPathComponent).\(UUID().uuidString)")
        do {
            try zip(["-c", "-k", "--norsrc", "--noextattr", "--keepParent", root.path, staged.path])
            if fm.fileExists(atPath: destination.path) {
                _ = try fm.replaceItemAt(destination, withItemAt: staged)
            } else {
                try fm.moveItem(at: staged, to: destination)
            }
        } catch {
            try? fm.removeItem(at: staged)
            throw error
        }
        return entries.count
    }

    /// What an import unpacked: the queue items plus the folder their sources
    /// sit in, which has to stay until the queue is done with them.
    struct Unpacked {
        var items: [QueueItem]
        var folder: URL
    }

    /// Where imports unpack. Only a staging area: a conversion archives its own
    /// copy of the source, so nothing here is needed once the batch is over.
    private static var extractionRoot: URL {
        AppPaths.cachesRoot.appendingPathComponent("migration", isDirectory: true)
    }

    /// Unpack an export and turn it into queue items. Slow on a big export, so
    /// keep it off the main thread.
    static func unpack(_ archive: URL, into extractionFolder: URL = extractionRoot) throws -> Unpacked {
        let fm = FileManager.default
        let dest = extractionFolder.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try fm.createDirectory(at: extractionFolder, withIntermediateDirectories: true)
        do {
            return Unpacked(items: try queueItems(extractedTo: dest, from: archive), folder: dest)
        } catch {
            try? fm.removeItem(at: dest)
            throw error
        }
    }

    private static func queueItems(extractedTo dest: URL, from archive: URL) throws -> [QueueItem] {
        let fm = FileManager.default
        do {
            try SafeUnzip.extract(archive, to: dest)
        } catch {
            throw Failure.zip(error.localizedDescription)
        }

        guard let manifestURL = fm.enumerator(at: dest, includingPropertiesForKeys: nil)?
                .compactMap({ $0 as? URL })
                .first(where: { [manifestName, legacyManifestName].contains($0.lastPathComponent) }) else {
            throw Failure.notAnArchive
        }
        let root = manifestURL.deletingLastPathComponent()
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let manifest = try? decoder.decode(Manifest.self, from: Data(contentsOf: manifestURL)) else {
            throw Failure.notAnArchive
        }
        // Newer formats may hold fields this build would misread, so they are refused.
        guard manifest.formatVersion <= formatVersion else {
            throw Failure.newerFormat(manifest.formatVersion)
        }

        // Entries that fail validation are dropped one by one, so a single bad
        // entry in an otherwise good export doesn't block the rest.
        return manifest.extensions.compactMap { queueItem(for: $0, root: root) }
    }

    /// The queue item for one manifest entry, or nil when the entry can't be
    /// trusted. Its source must stay inside the export's folder, its store id
    /// must be well formed, and it needs a source or a store id to convert from.
    private static func queueItem(for entry: Entry, root: URL) -> QueueItem? {
        let storeId: ChromeExtensionID?
        if let raw = entry.storeId {
            guard let valid = ChromeExtensionID(raw) else {
                NSLog("MigrationArchive: skipped an entry with a malformed store id.")
                return nil
            }
            storeId = valid
        } else {
            storeId = nil
        }

        // A source that was never unpacked (SafeUnzip refused it, or the export
        // left it out) counts as no source at all, so the store id can take over.
        let local: URL?
        switch entry.source {
        case nil:
            local = nil
        case let source?:
            guard let confined = confinedSource(source, under: root) else {
                NSLog("MigrationArchive: skipped an entry whose source leaves the archive.")
                return nil
            }
            local = FileManager.default.fileExists(atPath: confined.path) ? confined : nil
        }
        guard local != nil || storeId != nil else { return nil }

        let name = SafeName.fileName(entry.appName)
        return QueueItem(name: name, iconPNG: entry.iconPNG,
                         storeId: storeId?.rawValue, chromeId: storeId?.rawValue) {
            if let local { return local }
            guard let storeId else { throw Failure.notAnArchive }
            return try await ChromeStore.downloadCRX(id: storeId.rawValue)
        }
    }

    /// Where an entry's source file lives, when that place is inside `root`
    /// once symlinks are resolved. Nil for absolute paths, `..` escapes, and
    /// links that lead out.
    static func confinedSource(_ source: String, under root: URL) -> URL? {
        guard !source.isEmpty, !source.hasPrefix("/") else { return nil }
        let rootPath = root.resolvingSymlinksInPath().standardizedFileURL.path
        let candidate = root.appendingPathComponent(source).resolvingSymlinksInPath().standardizedFileURL
        guard candidate.path.hasPrefix(rootPath + "/") else { return nil }
        return candidate
    }

    /// Delete unpacked imports: `folder` alone, or every one when it's nil.
    /// One that a history record still points into stays, which only happens
    /// when archiving that record's source failed and the record kept this path.
    static func removeExtracted(_ folder: URL? = nil, keeping sourcePaths: [String]) {
        let fm = FileManager.default
        let folders = folder.map { [$0] }
            ?? (try? fm.contentsOfDirectory(at: extractionRoot, includingPropertiesForKeys: nil)) ?? []
        for dir in folders {
            let prefix = dir.standardizedFileURL.path + "/"
            guard !sourcePaths.contains(where: { $0.hasPrefix(prefix) }) else { continue }
            try? fm.removeItem(at: dir)
        }
    }

    /// Seconds a zip may take. A large library export can be slow, but a run past
    /// this is stuck and is stopped.
    private static let dittoTimeout: TimeInterval = 600

    private static func ditto(_ args: [String]) throws {
        let result = try ProcessSupervisor.shared.runSync(URL(fileURLWithPath: "/usr/bin/ditto"),
                                                          args: args,
                                                          timeout: dittoTimeout)
        guard result.exitCode == 0 else {
            let msg = result.stderrText.trimmingCharacters(in: .whitespacesAndNewlines)
            throw Failure.zip(msg.isEmpty ? String(localized: "ditto exited with \(result.exitCode).") : msg)
        }
    }
}

/// Whether an export or import is being written or unpacked. Lives outside the
/// view so closing and reopening Settings mid-way can't start a second one.
@MainActor
private final class MigrationWork: ObservableObject {
    static let shared = MigrationWork()
    @Published var isBusy = false
}

/// Settings card with the two halves of a move.
struct MigrationSection: View {
    @ObservedObject var vm: ConverterViewModel
    @ObservedObject var history: ConversionHistory
    @ObservedObject private var queue = ConversionQueue.shared
    @ObservedObject private var work = MigrationWork.shared
    @State private var status: String?
    @Environment(\.appMode) private var mode

    /// Rows for the Advanced page's card: the move's title and caption with the two
    /// actions, then the status of the last export or import.
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SettingsRow(title: copy("settings.advanced.migration.title", mode: mode),
                        caption: copy("settings.advanced.migration.subtitle", mode: mode)) {
                HStack(spacing: Theme.Space.sm) {
                    Button(copy("settings.advanced.migration.export", mode: mode)) { exportAll() }
                        .buttonStyle(.raycastTertiary)
                        .fixedSize()
                        .disabled(work.isBusy || history.records.isEmpty)
                    Button(copy("settings.advanced.migration.import", mode: mode)) { importArchive() }
                        .buttonStyle(.raycastTertiary)
                        .fixedSize()
                        .disabled(work.isBusy || vm.isRunning || queue.isBatchPendingOrRunning)
                }
            }
            if let status {
                Text(verbatim: status)
                    .font(Theme.Font.caption())
                    .foregroundStyle(Theme.Colors.mute)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, Theme.Space.lg)
                    .padding(.bottom, Theme.Space.sm)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private func exportAll() {
        guard !work.isBusy else { return }
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "Agent Duck extensions.zip"
        panel.allowedContentTypes = [.zip]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let records = history.records
        work.isBusy = true
        status = copy("settings.advanced.migration.exporting", mode: mode)
        Task { @MainActor in
            // Copying every source and zipping them takes a while on a long history;
            // `ditto` blocks the thread it waits on, so it runs on a thread of its own.
            let result = await ProcessSupervisor.offPoolResult { try MigrationArchive.export(records, to: url) }
            work.isBusy = false
            switch result {
            case let .success(n):
                status = n == 1
                    ? copy("settings.advanced.migration.exported_one", mode: mode)
                    : copy("settings.advanced.migration.exported_many", mode: mode, args: [n])
                NSWorkspace.shared.activateFileViewerSelecting([url])
            case let .failure(error):
                status = error.localizedDescription
            }
        }
    }

    private func importArchive() {
        guard !work.isBusy, !queue.isBatchPendingOrRunning else { return }
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.zip]
        panel.allowsMultipleSelection = false
        panel.message = copy("settings.advanced.migration.choose_export", mode: mode)
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let kept = history.records.map(\.sourcePath)
        work.isBusy = true
        status = copy("settings.advanced.migration.unpacking", mode: mode)
        Task { @MainActor in
            // Unpacking runs `unzip` under the watchdog, which blocks the thread it
            // waits on, so the whole step runs on a thread of its own.
            let result = await ProcessSupervisor.offPoolResult { () throws -> MigrationArchive.Unpacked in
                // No batch is pending or running, so nothing an earlier
                // import unpacked is still waiting to be converted.
                MigrationArchive.removeExtracted(keeping: kept)
                return try MigrationArchive.unpack(url)
            }
            work.isBusy = false
            let unpacked: MigrationArchive.Unpacked
            switch result {
            case let .success(value):
                unpacked = value
            case let .failure(error):
                status = error.localizedDescription
                return
            }

            // Something else may have started a batch while this was unpacking.
            guard !unpacked.items.isEmpty, !queue.isBatchPendingOrRunning else {
                status = unpacked.items.isEmpty ? copy("settings.advanced.migration.empty_archive", mode: mode)
                                                : copy("settings.advanced.migration.busy", mode: mode)
                MigrationArchive.removeExtracted(unpacked.folder, keeping: [])
                return
            }
            status = nil
            // The queue's sheet lives on the main window.
            MainWindow.show()
            guard queue.start(unpacked.items, vm: vm) else {
                // The queue refused the batch, so nothing will ever read these
                // sources and the folder goes now.
                status = copy("settings.advanced.migration.busy", mode: mode)
                MigrationArchive.removeExtracted(unpacked.folder, keeping: [])
                return
            }

            // Items only read their source when their turn comes, so the unpacked
            // folder has to outlive the whole batch. A batch parked on the signing
            // question has not read anything yet, so the wait covers that too: it
            // ends when the batch runs to its end, or when the parked batch is
            // discarded and will never run.
            await queue.awaitBatchEnd()
            let stillUsed = history.records.map(\.sourcePath)
            let folder = unpacked.folder
            _ = try? await ProcessSupervisor.offPool {
                MigrationArchive.removeExtracted(folder, keeping: stillUsed)
            }
        }
    }
}
