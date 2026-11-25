import Foundation

/// What a delivered run records. The view model reads it on the main actor when the
/// run ends, so the record can't pick up state from a later run.
struct FinishedRun: Sendable {
    let name: String
    /// The unseeded input the history archives.
    let sourcePath: String
    let appName: String
    let installedPath: String?
    let iconData: Data?
    let storeId: String?
    /// The Chrome id known up front (an import, a store install). Nil when the
    /// source has to be read to find it.
    let chromeId: String?
    let version: String?
    let debug: Bool
}

/// The reads a finished run needs from disk: how the built app is signed, and the
/// Chrome id of the source when it wasn't known up front. Both inspect the built app
/// or unpack the source archive, so they run off the main actor.
enum RunRecording {
    struct Facts: Sendable {
        let build: SigningAccount.Build
        let chromeId: String?
    }

    static func measure(_ run: FinishedRun) async -> Facts {
        // The chrome id read may unpack the source archive, which blocks the thread
        // it waits on: run the measurement on a thread of its own. The fallback only
        // answers a cancelled wait, and drops the id rather than recompute it inline.
        await (try? ProcessSupervisor.offPool {
            Facts(build: SigningAccount.inspectBuild(installedAppPath: run.installedPath),
                  chromeId: run.chromeId == nil ? ExtensionIdentity.chromeId(forSource: run.sourcePath) : nil)
        }) ?? Facts(build: SigningAccount.inspectBuild(installedAppPath: run.installedPath),
                    chromeId: run.chromeId)
    }
}
