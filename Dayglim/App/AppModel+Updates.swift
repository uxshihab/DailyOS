import AppKit
import OSLog
import SwiftUI

private let updateLogger = Logger(subsystem: "com.dailyos.DailyOS", category: "Updates")

/// Checking for new releases and the update popup.
extension AppModel {
    /// Checks shortly after launch, then every few hours while Dayglim runs.
    func startAutomaticUpdateChecks() {
        updateTask?.cancel()
        updateTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(10))
            var isLaunch = true
            while !Task.isCancelled {
                guard let self else { return }
                await self.runAutomaticUpdateCheck(isLaunch: isLaunch)
                isLaunch = false
                try? await Task.sleep(for: .seconds(15 * 60))
            }
        }
    }

    /// Dayglim's window came forward. In the menu bar it runs for days, so a new version could wait for hours.
    func checkForUpdatesOnOpening() {
        guard updateTask != nil, UpdatePolicy.isCheckDue(lastCheck: lastUpdateCheck, now: Date(), interval: UpdatePolicy.intervalWhenOpened) else { return }
        Task { await runAutomaticUpdateCheck(isLaunch: true) }
    }

    private func runAutomaticUpdateCheck(isLaunch: Bool) async {
        let store = UserDefaults.standard
        guard store.bool(forKey: Prefs.automaticUpdateChecks), !isCheckingForUpdates else { return }
        if isLaunch || UpdatePolicy.isCheckDue(lastCheck: lastUpdateCheck, now: Date()) {
            // Offline or GitHub unavailable: stay quiet and try again at the next pass.
            do { _ = try await fetchUpdate() } catch {
                updateLogger.info("Update check failed: \(error.localizedDescription, privacy: .public)")
            }
        }
        // Like reminders, the popup waits while you're away, in full screen or presenting.
        guard let release = availableUpdate, let version = release.version?.description, holdReason == nil, !isPaused,
              breakSession == nil, welcome == nil,
              store.string(forKey: Prefs.skippedUpdateVersion) != version, updateWindow?.isVisible != true,
              UpdatePolicy.shouldPrompt(version: version, remindLaterVersion: store.string(forKey: Prefs.remindUpdateVersion),
                                        remindLaterUntil: store.object(forKey: Prefs.remindUpdateUntil) as? Date, now: Date())
        else { return }
        showUpdate(release, activating: false)
    }

    var lastUpdateCheck: Date? { UserDefaults.standard.object(forKey: Prefs.lastUpdateCheck) as? Date }

    private func fetchUpdate() async throws -> UpdateDecision {
        isCheckingForUpdates = true
        defer { isCheckingForUpdates = false }
        let latest = try await UpdateService.latestRelease()
        let store = UserDefaults.standard
        store.set(Date(), forKey: Prefs.lastUpdateCheck)
        // Not the same as being up to date, so don't say so.
        guard let latest else { throw UpdateError.nothingPublished }
        let decision = UpdatePolicy.decide(current: Bundle.main.shortVersion, release: latest,
                                           skippedVersion: store.string(forKey: Prefs.skippedUpdateVersion))
        switch decision {
        case .upToDate: availableUpdate = nil
        case .available(let release), .skipped(let release): availableUpdate = release
        }
        return decision
    }

    /// Dayglim → Check for Updates…: always answers, and shows a skipped version again.
    func checkForUpdates() async {
        guard !isCheckingForUpdates else { return }
        do {
            switch try await fetchUpdate() {
            case .available(let release), .skipped(let release):
                showUpdate(release, activating: true)
            case .upToDate:
                let alert = NSAlert()
                alert.messageText = String(localized: "Dayglim is up to date")
                alert.informativeText = String(localized: "Version \(Bundle.main.shortVersion) is the newest version.")
                NSApp.activate()
                alert.runModal()
            }
        } catch {
            showError(String(localized: "Couldn't check for updates"), error)
        }
    }

    // MARK: Popup

    /// Shows the update popup in its own window. An automatic one comes to the front without
    /// taking the keyboard from the app you're in. However it's closed, the same version
    /// isn't shown automatically again for a day.
    func showUpdate(_ release: ReleaseInfo, activating: Bool, phase: UpdateView.Phase = .prompt) {
        if let version = release.version?.description {
            UserDefaults.standard.set(version, forKey: Prefs.remindUpdateVersion)
            UserDefaults.standard.set(Date().addingTimeInterval(UpdatePolicy.remindLater), forKey: Prefs.remindUpdateUntil)
        }
        updateWindow?.close()
        let window = NSWindow(contentViewController: NSHostingController(
            rootView: UpdateView(release: release, phase: phase).environment(self)))
        window.title = String(localized: "Dayglim Update")
        window.styleMask = [.titled, .closable, .fullSizeContentView]
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isMovableByWindowBackground = true
        window.standardWindowButton(.miniaturizeButton)?.isHidden = true
        window.standardWindowButton(.zoomButton)?.isHidden = true
        window.isReleasedWhenClosed = false
        window.center()
        updateWindow = window
        if activating {
            NSApp.activate()
            window.makeKeyAndOrderFront(nil)
        } else {
            window.orderFrontRegardless()
        }
    }

    func closeUpdateWindow() {
        updateWindow?.close()
        updateWindow = nil
    }

    func skipUpdate(_ release: ReleaseInfo) {
        UserDefaults.standard.set(release.version?.description, forKey: Prefs.skippedUpdateVersion)
        closeUpdateWindow()
    }

    /// Puts the new version in this one's place and opens it. Returns whether it could: where the app was
    /// opened from a disk image, or macOS doesn't allow it, the disk image is still there to do it by hand.
    func installUpdate(_ asset: ReleaseInfo.Asset, version: String) async -> Bool {
        do { try await UpdateInstaller.install(asset, version: version) } catch {
            updateLogger.error("Couldn't update in place: \(error.localizedDescription, privacy: .public)")
            #if DEBUG
            print("UPDATE-CHECK failed: \(error.localizedDescription)")
            #endif
            return false
        }
        Relauncher.relaunch { [weak self] error in
            self?.closeUpdateWindow()
            self?.showError(String(localized: "The update is installed. Quit Dayglim and open it again."), error)
        }
        return true
    }

    /// Opens the downloaded disk image, then quits so the old copy can be replaced.
    func quitAndInstall(_ diskImage: URL) {
        guard NSWorkspace.shared.open(diskImage) else {
            NSWorkspace.shared.activateFileViewerSelecting([diskImage])
            return
        }
        Task {
            try? await Task.sleep(for: .seconds(1))
            NSApp.terminate(nil)
        }
    }
}
