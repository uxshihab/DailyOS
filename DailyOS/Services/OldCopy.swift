import AppKit

/// Before 1.3.0 the app was called DailyOS. Everything it knew is still here, because macOS goes by the
/// app's identifier and that hasn't changed. But a new name means a second app in Applications, and two
/// would remind you twice: the old one is asked to quit, and Today asks you to throw it away.
@MainActor
enum OldCopy {
    private nonisolated static let fileName = "DailyOS.app"

    /// The old app, if it's still on this Mac, and not in the Trash or on a disk image.
    static func find() -> URL? {
        guard let identifier = Bundle.main.bundleIdentifier else { return nil }
        return find(among: NSWorkspace.shared.urlsForApplications(withBundleIdentifier: identifier))
    }

    nonisolated static func find(among apps: [URL]) -> URL? {
        apps.first { $0.lastPathComponent == fileName && !$0.pathComponents.contains(".Trash") && !$0.path.hasPrefix("/Volumes/") }
    }

    /// Called before the data is opened, so the two don't share it. Gives up after 3 seconds.
    static func quit() {
        guard let identifier = Bundle.main.bundleIdentifier else { return }
        let running = NSRunningApplication.runningApplications(withBundleIdentifier: identifier).filter { $0.bundleURL?.lastPathComponent == fileName }
        guard !running.isEmpty else { return }
        for app in running { app.terminate() }
        let deadline = Date().addingTimeInterval(3)
        // Signal 0 only asks whether the process still exists.
        while Date() < deadline, running.contains(where: { kill($0.processIdentifier, 0) == 0 || errno == EPERM }) { usleep(50_000) }
    }
}
