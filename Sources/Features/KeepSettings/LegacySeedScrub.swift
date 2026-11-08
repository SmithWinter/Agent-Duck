import Foundation

/// Removes the saved Chrome settings that older builds left in the source archive.
///
/// Builds before 2.0 archived the seeded copy of an extension as its source, so
/// every `chrome.storage` value sat in plain text under Application Support. This
/// runs once per install, at launch:
/// - A store install gets its .crx downloaded again into its slot, which replaces
///   the seeded copy.
/// - Any other seeded copy inside the archive is deleted. Its record keeps the
///   path, which no longer exists, so reconverting it reports that the file moved.
///
/// A record that fails (a download that didn't work, say) keeps its seeded copy
/// for the next launch. The flag that stops later launches from scrubbing again is
/// set only once every seeded record has been handled.
@MainActor
enum LegacySeedScrub {
    /// The defaults key that records a finished scrub.
    static let completedKey = "legacySeedScrubCompleted"

    /// What one launch's scrub did.
    struct Report: Equatable {
        var replaced = 0
        var deleted = 0
        var skipped = 0
        var failed = 0
    }

    /// Scrubs the archive unless an earlier launch already finished. Returns nil
    /// when there was nothing to do because the scrub already ran.
    @discardableResult
    static func runOnce(history: ConversionHistory, defaults: UserDefaults = .standard,
                        download: (String) async throws -> URL = ChromeStore.downloadCRX) async -> Report? {
        guard !defaults.bool(forKey: completedKey) else { return nil }

        // Scanning reads whole unpacked extensions, so it runs off the main actor.
        let candidates = history.records.map { Candidate(id: $0.id, path: $0.sourcePath) }
        let seededIDs = await seededRecordIDs(candidates)

        var report = Report()
        for id in seededIDs {
            // Re-read at handling time: an update or removal may have changed the record while earlier steps awaited.
            guard let record = history.records.first(where: { $0.id == id }),
                  ExtensionSettingsTransfer.holdsSeed(URL(fileURLWithPath: record.sourcePath)) else { continue }
            let outcome: Outcome
            if let storeId = record.storeId {
                outcome = await replace(record, storeId: storeId, history: history, download: download)
            } else {
                outcome = delete(record)
            }
            switch outcome {
            case .replaced: report.replaced += 1
            case .deleted: report.deleted += 1
            case .skipped: report.skipped += 1
            case .failed: report.failed += 1
            }
        }

        if report.failed == 0 {
            defaults.set(true, forKey: completedKey)
        }
        NSLog("Vibeduck storage: removed legacy settings copies: %d replaced, %d deleted, %d skipped, %d failed",
              report.replaced, report.deleted, report.skipped, report.failed)
        return report
    }

    private enum Outcome {
        case replaced, deleted, skipped, failed
    }

    /// A record's id and archived source path, the two things the scan needs. Plain values, so the scan can run off the main actor.
    private struct Candidate: Sendable {
        let id: ConversionRecord.ID
        let path: String
    }

    private static func seededRecordIDs(_ candidates: [Candidate]) async -> [ConversionRecord.ID] {
        await Task.detached(priority: .utility) {
            candidates.filter { ExtensionSettingsTransfer.holdsSeed(URL(fileURLWithPath: $0.path)) }
                .map(\.id)
        }.value
    }

    /// Downloads the store copy again and archives it over the seeded one.
    private static func replace(_ record: ConversionRecord, storeId: String, history: ConversionHistory,
                                download: (String) async throws -> URL) async -> Outcome {
        do {
            let crx = try await download(storeId)
            // A record removed during the download must not get its slot back.
            guard history.records.contains(where: { $0.id == record.id }) else { return .skipped }
            guard let archived = ExtensionUpdater.archiveSource(crx.path, recordID: record.id,
                                                                appName: record.resolvedAppName) else {
                return .failed
            }
            history.updateSource(id: record.id, path: archived)
            return .replaced
        } catch {
            logStorageError("couldn't download \(record.resolvedAppName) again to replace its settings copy: \(error.localizedDescription)")
            return .failed
        }
    }

    /// Deletes the record's own archived copy: its folder, or for a 1.x app name with
    /// "/" its nested item, never the shared parent folder. A path outside the archive
    /// belongs to the user and is left alone.
    private static func delete(_ record: ConversionRecord) -> Outcome {
        guard let slot = ExtensionUpdater.archivedSlot(containing: record.sourcePath),
              FileManager.default.fileExists(atPath: slot.path) else { return .skipped }
        do {
            try FileManager.default.removeItem(at: slot)
            return .deleted
        } catch {
            logStorageError("couldn't delete the settings copy of \(record.resolvedAppName): \(error.localizedDescription)")
            return .failed
        }
    }
}
