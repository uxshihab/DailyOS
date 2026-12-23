import AppKit

/// Quits DailyOS and opens it again.
@MainActor
enum Relauncher {
    private static let key = "relaunchingProcess"

    static func relaunch(onFailure: @escaping (Error) -> Void) {
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.createsNewApplicationInstance = true
        UserDefaults.standard.set(Int(ProcessInfo.processInfo.processIdentifier), forKey: key)
        NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: configuration) { _, error in
            Task { @MainActor in
                if let error {
                    UserDefaults.standard.removeObject(forKey: key)
                    onFailure(error)
                } else {
                    NSApp.terminate(nil)
                }
            }
        }
    }

    /// Called first thing at launch: waits for the DailyOS that opened this one to quit, so
    /// the two never share the data store or the global shortcut. Gives up after 5 seconds.
    static func waitForPreviousInstance() {
        let store = UserDefaults.standard
        let previous = pid_t(truncatingIfNeeded: store.integer(forKey: key))
        store.removeObject(forKey: key)
        guard previous > 0, previous != ProcessInfo.processInfo.processIdentifier,
              NSRunningApplication(processIdentifier: previous)?.bundleIdentifier == Bundle.main.bundleIdentifier else { return }
        let deadline = Date().addingTimeInterval(5)
        // Signal 0 only asks whether the process still exists.
        while Date() < deadline, NSRunningApplication(processIdentifier: previous) != nil,
              kill(previous, 0) == 0 || errno == EPERM { usleep(50_000) }
    }
}
