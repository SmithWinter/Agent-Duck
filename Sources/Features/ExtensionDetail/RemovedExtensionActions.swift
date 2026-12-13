import Foundation

/// The two actions a record whose app is gone from disk offers: convert the
/// original source again, or drop the entry from history. Pure, so the rules can
/// be tested without a rendered sheet — the callers pass what the file system and
/// the bulk runs say.
enum RemovedExtensionActions {
    /// True when the record installed an app and the app is no longer there: the
    /// user deleted it outside this app. A record that never installed has no app
    /// to be missing, so it is not this case.
    static func isRemoved(installedPath: String?, appExists: Bool) -> Bool {
        installedPath != nil && !appExists
    }

    /// Whether Convert Again may run. It rebuilds from the archived source, so the
    /// source has to still be on disk — a recovered record points at a path that
    /// never exists — and nothing else may be re-signing or converting while it
    /// runs, because both would write the same `.app`.
    static func canReconvert(sourceExists: Bool, isBusy: Bool) -> Bool {
        sourceExists && !isBusy
    }
}
