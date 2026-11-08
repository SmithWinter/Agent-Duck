import Foundation
@testable import Vibeduck

/// Replaces the system Trash for one test. Archive removals move into a folder the
/// test owns, so no test writes to the user's ~/.Trash. Call `install` in setUp and
/// `restore` in tearDown.
@MainActor
enum FakeTrash {
    static func install(in folder: URL) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        ExtensionUpdater.trash = { url in
            let destination = folder.appendingPathComponent("\(UUID().uuidString)-\(url.lastPathComponent)")
            try FileManager.default.moveItem(at: url, to: destination)
            return destination
        }
    }

    static func restore() {
        ExtensionUpdater.trash = ExtensionUpdater.moveToTrash
    }
}
