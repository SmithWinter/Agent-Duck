import Foundation

/// The folders Vibeduck keeps its data in, under Application Support and Caches.
/// Every such path goes through here. The Dev build (bundle id ending in `.dev`)
/// gets its own folders, so it never reads, migrates or deletes the installed
/// app's archive, engine or staged copies.
enum AppPaths {
    /// Folder for the shipped app and every build that doesn't have a `.dev` id.
    static let productionFolder = "Vibeduck"
    /// Folder for the Dev build, which runs beside the installed app.
    static let devFolder = "Vibeduck Dev"

    /// True when `bundleID` names the Dev build. Pure, so tests can check both
    /// builds without a bundle.
    static func isDevBundleID(_ bundleID: String?) -> Bool {
        bundleID?.hasSuffix(".dev") == true
    }

    /// The folder name for `bundleID`. Pure, so tests can check both builds
    /// without a bundle.
    static func folderName(forBundleID bundleID: String?) -> String {
        isDevBundleID(bundleID) ? devFolder : productionFolder
    }

    /// True when the running app is the Dev build.
    static var isDevBuild: Bool {
        isDevBundleID(Bundle.main.bundleIdentifier)
    }

    /// The folder name for the running app.
    static var folderName: String {
        folderName(forBundleID: Bundle.main.bundleIdentifier)
    }

    /// `~/Library/Application Support/<folder>`: the history, icons, backups, the
    /// source archive and the installed engine.
    static var supportRoot: URL {
        userDirectory(.applicationSupportDirectory).appendingPathComponent(folderName, isDirectory: true)
    }

    /// `~/Library/Caches/<folder>`: staged copies, downloads and the migration
    /// staging area. Anything here may be purged by macOS and is rebuilt on demand.
    static var cachesRoot: URL {
        userDirectory(.cachesDirectory).appendingPathComponent(folderName, isDirectory: true)
    }

    private static func userDirectory(_ directory: FileManager.SearchPathDirectory) -> URL {
        guard let url = FileManager.default.urls(for: directory, in: .userDomainMask).first else {
            preconditionFailure("the user domain always has a \(directory) folder")
        }
        return url
    }
}
