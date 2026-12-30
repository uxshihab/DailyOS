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

    /// Asks every older copy that's open to quit, whatever it's called: it would remind you too, in its own way.
    @discardableResult
    static func quitOlder() -> [NSRunningApplication] {
        guard let identifier = Bundle.main.bundleIdentifier else { return [] }
        let current = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
        let older = NSRunningApplication.runningApplications(withBundleIdentifier: identifier).filter { app in
            guard app.processIdentifier != ProcessInfo.processInfo.processIdentifier, let url = app.bundleURL else { return false }
            return isOlder(name: url.lastPathComponent, version: Bundle(url: url)?.infoDictionary?["CFBundleShortVersionString"] as? String, than: current)
        }
        for app in older { app.terminate() }
        return older
    }

    nonisolated static func isOlder(name: String, version: String?, than current: String) -> Bool {
        name == fileName || version.map { $0.compare(current, options: .numeric) == .orderedAscending } ?? false
    }

    /// Called before the data is opened, so the two don't share it. Gives up after 3 seconds.
    static func quit() {
        let running = quitOlder()
        guard !running.isEmpty else { return }
        let deadline = Date().addingTimeInterval(3)
        // Signal 0 only asks whether the process still exists.
        while Date() < deadline, running.contains(where: { kill($0.processIdentifier, 0) == 0 || errno == EPERM }) { usleep(50_000) }
    }
}
