import AppKit

/// Owns the app model so it exists before any window does: with the Dock icon hidden,
/// Dayglim launches into the menu bar without opening a window, and the model still
/// has to start the menu bar item, the global shortcut and notification scheduling.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let app = AppModel.forLaunch()

    func applicationWillFinishLaunching(_ notification: Notification) {
        app.prepareForLaunch()
        // Handle dayglim:// links here rather than letting SwiftUI open a new window for them.
        NSAppleEventManager.shared().setEventHandler(self, andSelector: #selector(handleURLEvent(_:reply:)),
                                                     forEventClass: AEEventClass(kInternetEventClass),
                                                     andEventID: AEEventID(kAEGetURL))
    }

    @objc private func handleURLEvent(_ event: NSAppleEventDescriptor, reply: NSAppleEventDescriptor) {
        guard let text = event.paramDescriptor(forKeyword: keyDirectObject)?.stringValue,
              let url = URL(string: text), let link = DeepLink(url: url) else { return }
        app.open(link)
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        app.start()
        #if DEBUG
        if LaunchOptions.takesSnapshots {
            Task { await SnapshotRunner(app: app).run() }
        } else if LaunchOptions.checksLaunch {
            Task { await LaunchCheck(app: app).run() }
        } else if LaunchOptions.installsUpdate {
            Task {
                guard let release = try? await UpdateService.latestRelease(), let asset = release.diskImage, let version = release.tag.split(separator: "v").last else {
                    print("UPDATE-CHECK no release"); return NSApp.terminate(nil)
                }
                let done = await app.installUpdate(asset, version: String(version))
                print("UPDATE-CHECK installed=\(done) version=\(version)")
                if !done { NSApp.terminate(nil) }
            }
        } else if LaunchOptions.checksSchedule {
            Task { await ScheduleCheck(app: app).run() }
        }
        #endif
    }

    /// Closing the window leaves Dayglim running for reminders and the menu bar.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }
}
