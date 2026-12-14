import Foundation

/// What the Notification Center widget shows about this Mac's conversions.
///
/// The app writes it, the widget extension reads it. This file is compiled into
/// both bundles — an app extension cannot import the app module — so it uses
/// Foundation only and carries no app types.
struct WidgetSnapshot: Codable, Equatable {
    /// How the last run ended. A run that never reached the engine is not
    /// recorded at all: it says nothing about the extension.
    enum Status: String, Codable {
        case done
        case failed
    }

    /// The most recent finished conversion.
    struct LastRun: Codable, Equatable {
        /// The extension's display name, as the history record names it.
        var name: String
        var status: Status
        var finishedAt: Date
    }

    /// Nil until a run has finished on this Mac. A first-ever failure still sets
    /// it, so "nothing yet" and "the last one failed" stay different states.
    var lastRun: LastRun?
    /// How many conversions the history holds, which is what the widget counts.
    var totalCount: Int

    /// The snapshot to write at launch: whatever the previous snapshot knew about
    /// the last run, with the history's current count.
    ///
    /// A launch says nothing about a conversion, so it must not overwrite the last
    /// run's status or time. `newestName`/`newestDate` cover the install that has a
    /// history but no snapshot yet — a build from before the widget existed — and
    /// those records are successes, because only a finished run is recorded.
    static func refreshed(previous: WidgetSnapshot?,
                          newestName: String?,
                          newestDate: Date?,
                          totalCount: Int) -> WidgetSnapshot {
        var lastRun = previous?.lastRun
        if lastRun == nil, let newestName, let newestDate {
            lastRun = LastRun(name: newestName, status: .done, finishedAt: newestDate)
        }
        return WidgetSnapshot(lastRun: lastRun, totalCount: totalCount)
    }
}

/// Where the snapshot lives: one JSON file the app and the widget both reach.
///
/// It sits inside the widget's own sandbox container, which is the only folder a
/// sandboxed extension may read. An app group would be the tidier answer, but it
/// needs a provisioning profile, and this project builds unsigned and signs
/// ad-hoc at release — so the app (not sandboxed, and free to write anywhere the
/// user can) places the file where the widget will look for it.
struct WidgetSnapshotStore {
    /// The file inside the container's Application Support folder.
    static let fileName = "widget-snapshot.json"
    /// The segment the widget's bundle id adds to the app's.
    static let widgetSuffix = ".widget"

    /// The folder the snapshot file sits in.
    let directory: URL

    /// A store in `directory`, which tests point at a temporary folder.
    init(directory: URL) {
        self.directory = directory
    }

    var fileURL: URL {
        directory.appendingPathComponent(Self.fileName)
    }

    /// The widget bundle id of `appBundleID`, or nil when there is no id to build
    /// one from. The widget ships inside the app, so its id is the app's plus
    /// `.widget`, in the Dev build too (`com.smithwinter.agentduck.dev.widget`).
    static func widgetBundleID(forAppBundleID appBundleID: String?) -> String? {
        guard let appBundleID, !appBundleID.isEmpty else { return nil }
        return appBundleID + widgetSuffix
    }

    /// The store inside the widget's container, for the app to write to.
    ///
    /// Nil until the widget has run at least once: the system creates that
    /// container when the extension first launches, and a container invented by
    /// another process is not worth the risk. `home` is injectable so tests can
    /// lay out a pretend home folder.
    static func forWidget(ofApp bundleID: String?,
                          home: URL = FileManager.default.homeDirectoryForCurrentUser,
                          fileManager: FileManager = .default) -> WidgetSnapshotStore? {
        guard let widgetID = widgetBundleID(forAppBundleID: bundleID) else { return nil }
        let data = home
            .appendingPathComponent("Library/Containers", isDirectory: true)
            .appendingPathComponent(widgetID, isDirectory: true)
            .appendingPathComponent("Data", isDirectory: true)
        var isDirectory: ObjCBool = false
        guard fileManager.fileExists(atPath: data.path, isDirectory: &isDirectory),
              isDirectory.boolValue else { return nil }
        return WidgetSnapshotStore(directory: data.appendingPathComponent("Library/Application Support",
                                                                         isDirectory: true))
    }

    /// The store the widget itself reads: its own Application Support folder, the
    /// one place the sandbox always allows.
    static func current(fileManager: FileManager = .default) -> WidgetSnapshotStore? {
        guard let base = fileManager.urls(for: .applicationSupportDirectory,
                                          in: .userDomainMask).first else { return nil }
        return WidgetSnapshotStore(directory: base)
    }

    /// The last written snapshot, or nil when the file is missing or unreadable.
    /// A half-written or older file must never stop the widget from drawing.
    func read() -> WidgetSnapshot? {
        guard let data = try? Data(contentsOf: fileURL) else { return nil }
        return try? JSONDecoder().decode(WidgetSnapshot.self, from: data)
    }

    /// Writes the snapshot atomically. A failure is logged and dropped: the widget
    /// keeps showing the previous state, and a conversion never fails over it.
    func write(_ snapshot: WidgetSnapshot) {
        do {
            try FileManager.default.createDirectory(at: directory,
                                                    withIntermediateDirectories: true)
            let data = try JSONEncoder().encode(snapshot)
            try data.write(to: fileURL, options: .atomic)
        } catch {
            NSLog("Vibeduck widget snapshot: %@", "couldn't write it: \(error.localizedDescription)")
        }
    }
}
