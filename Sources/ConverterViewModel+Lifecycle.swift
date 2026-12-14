import Combine
import ServiceManagement

extension ConverterViewModel {
    // MARK: - Launch & Background Service Lifecycle

    /// Launch hook: start store auto-update and the other background work. The
    /// engine is bundled with the app, so there is nothing to install here. Idempotent.
    func onLaunch() {
        // Re-point records whose app moved to another install folder, then the
        // other direction: an app deleted and reinstalled may have lost its
        // history, while the converted extensions stayed in ~/Applications. Both
        // disk scans run off the main thread, and the re-point lands before the
        // recovery so the two never disagree. A record whose app is gone stays in
        // history; the health monitor reports it as removed.
        Task { @MainActor in
            await history.recoverMovedAsync()
            await ExtensionRecovery.run(history: history)
            await refreshNativeExtensions()
        }
        // Settings copies left by a run that never finished. No run exists yet.
        ExtensionSettingsTransfer.removeLeftoverSeeds()
        // Staging folders left by a re-sign or an engine install that was killed
        // before it could clean up after itself.
        ExtensionResigner.removeStaleStagingFolders()
        refreshSigningTeams()
        refreshStoreButton()
        startAutoUpdate()
        lifecycleWatches.watch(history.$records.dropFirst()) { [weak self] in
            self?.syncLoginItem()
        }
    }

    /// Re-read the store-button heartbeat (live changes arrive via the
    /// observer in init).
    func refreshStoreButton() {
        storeButtonEnabled = StoreButton.isEnabled
    }

    /// Re-scans the extension list from disk; the extension list's refresh button
    /// calls this. Re-points records whose app moved, adopts converted apps the
    /// history doesn't know, re-classifies the native hosts and re-runs the health
    /// scan. A record whose app is gone stays, so the refresh cannot make the
    /// "removed" row vanish under the user. A press while a refresh is running is
    /// a no-op.
    func refreshExtensions() {
        guard !refreshingExtensions else { return }
        refreshingExtensions = true
        // Everything disk-heavy (re-point scan, recovery scan, native scan) runs
        // off the main actor; only the record updates and the published-list swap
        // land on it.
        Task { @MainActor in
            defer { refreshingExtensions = false }
            await history.recoverMovedAsync()
            await ExtensionRecovery.run(history: history)
            await refreshNativeExtensions()
            ExtensionHealthMonitor.shared.scan()
        }
    }

    /// Scans the install folders for native Safari extension hosts, skipping the
    /// converted apps the history already owns. The disk work runs off the main
    /// actor; the published list is replaced in one go when the scan lands.
    func refreshNativeExtensions(folders: [URL] = ExtensionRecovery.installFolders) async {
        let known = Set(history.records.compactMap(\.installedPath).map(ExtensionRecovery.standardized))
        let entries = await Task.detached(priority: .utility) {
            ExtensionRecovery.scanNative(folders: folders, skipping: known).map { found in
                NativeExtensionEntry(found,
                                     iconData: ExtensionRecovery.iconPNGData(forAppAt: found.installedPath))
            }
        }.value
        nativeExtensions = entries
        nativeExtensionsLoaded = true
    }

    /// Whether the main window shows its first-run checklist. `nativeLoaded` is what
    /// keeps it from flashing: before the first scan the native list is empty because
    /// nothing has been read yet, so the checklist would appear for a frame and be
    /// replaced by the list. A removal waiting out its undo window keeps it away too:
    /// the list is empty because the user just took an extension off it, and the undo
    /// panel already says so. Pure, so the branch is pinned without a window.
    static func showsFirstRunChecklist(records: [ConversionRecord],
                                       nativeExtensions: [NativeExtensionEntry],
                                       nativeLoaded: Bool,
                                       removalPending: Bool) -> Bool {
        records.isEmpty && nativeExtensions.isEmpty && nativeLoaded && !removalPending
    }

    /// Work out which Apple teams this Mac can sign with, and whether it can
    /// team-sign at all. Off the main thread: it's four `defaults` reads, a
    /// keychain scan and the provisioning profiles on disk, and nothing on
    /// screen is waiting for the answer.
    func refreshSigningTeams() {
        Task {
            signingTeams = await SigningService.answer(probe: probe).teams
        }
    }

    /// Start store auto-update at launch and re-check daily. Idempotent. The
    /// per-record weekly gate keeps CWS polling to at most once a week.
    func startAutoUpdate() {
        syncLoginItem()
        guard autoUpdateEnabled else { return }
        updateStoreExtensionsIfNeeded()
        lifecycleWatches.scheduleDailyUpdate { [weak self] in
            guard let self, self.autoUpdateEnabled, !self.hasActiveAttempt, !self.batchActive else { return }
            self.updateStoreExtensionsIfNeeded()
        }
    }

    /// Register/unregister the app as a login item for whatever needs it
    /// running. SMAppService.mainApp — no separate helper bundle/plist to maintain.
    func syncLoginItem() {
        do {
            // Background features need the app relaunched at login so their
            // timers survive reboots: the weekly store update.
            if autoUpdateEnabled {
                if SMAppService.mainApp.status != .enabled { try SMAppService.mainApp.register() }
            } else {
                if SMAppService.mainApp.status == .enabled { try SMAppService.mainApp.unregister() }
            }
        } catch {
            appendLog("⚠︎ Login-item update failed: \(error.localizedDescription)")
        }
    }
}

/// The view model's background-lifecycle state: the daily update timer and the
/// history watch. Kept out of the view model so this mutable state is private
/// here instead of sitting exposed on the view model for the whole module.
@MainActor
final class LifecycleWatches {
    /// Re-checks the extension store once a day.
    private var updateTimer: Timer?
    /// Forwards history-record changes to the login-item sync.
    private var historyWatch: AnyCancellable?

    /// Starts the daily store-update timer; a second call is a no-op.
    /// `@Sendable` because the timer hands the closure to a run-loop callback
    /// that is not isolated to the main actor.
    func scheduleDailyUpdate(fire: @escaping @MainActor @Sendable () -> Void) {
        guard updateTimer == nil else { return }
        updateTimer = Timer.scheduledTimer(withTimeInterval: 24 * 3600, repeats: true) { _ in
            Task { @MainActor in fire() }
        }
    }

    /// Forwards changes of `publisher` to `onChange`, delivered on the main run
    /// loop. Replaces any previous watch.
    func watch<P: Publisher>(_ publisher: P, onChange: @escaping () -> Void) where P.Failure == Never {
        historyWatch = publisher
            .receive(on: RunLoop.main)
            .sink { _ in onChange() }
    }
}
