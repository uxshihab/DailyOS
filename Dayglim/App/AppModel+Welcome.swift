import AppKit
import SwiftUI

enum WelcomeStep: Int, CaseIterable {
    case hello, notifications, reminders
}

/// The first-launch welcome, shown as a sheet on the main window.
struct WelcomeRequest: Identifiable {
    let id = UUID()
    var step: WelcomeStep = .hello
}

/// First-launch welcome and the About window.
extension AppModel {
    /// Shows the welcome once, on a first launch with no data. Someone upgrading, or
    /// restoring onto a new Mac, already has reminders or habits and never sees it.
    func showWelcomeIfNeeded() {
        let store = UserDefaults.standard
        guard !store.bool(forKey: Prefs.hasSeenWelcome) else { return }
        if !reminderStore.allReminders().isEmpty || !habitStore.allHabits().isEmpty {
            store.set(true, forKey: Prefs.hasSeenWelcome)
            return
        }
        welcome = WelcomeRequest()
    }

    /// Help → Welcome to Dayglim.
    func showWelcome() {
        showMainWindow()
        welcome = WelcomeRequest()
    }

    /// Ends the welcome: saves the name and adds the chosen starter reminders.
    func finishWelcome(name: String, templates: [ReminderTemplate]) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { UserDefaults.standard.set(String(trimmed.prefix(40)), forKey: Prefs.userName) }
        UserDefaults.standard.set(true, forKey: Prefs.hasSeenWelcome)
        welcome = nil
        let added = addReminders(from: templates)
        if added > 0 { showToast(String(localized: "Added \(added) reminders")) }
        selection = .today
    }

    func skipWelcome() {
        UserDefaults.standard.set(true, forKey: Prefs.hasSeenWelcome)
        welcome = nil
    }

    /// Today asks to throw the old copy away, until it's gone.
    func lookForOldCopy() {
        oldCopy = OldCopy.find()
        guard oldCopy != nil, !UserDefaults.standard.bool(forKey: Prefs.renewedLoginItem) else { return }
        UserDefaults.standard.set(true, forKey: Prefs.renewedLoginItem)
        LaunchAtLoginService.renew()
    }

    // MARK: About

    func showAbout() {
        if aboutWindow == nil {
            let window = NSWindow(contentViewController: NSHostingController(rootView: AboutView().environment(self)))
            window.title = String(localized: "About Dayglim")
            window.styleMask = [.titled, .closable, .fullSizeContentView]
            window.titlebarAppearsTransparent = true
            window.titleVisibility = .hidden
            window.isMovableByWindowBackground = true
            window.isReleasedWhenClosed = false
            window.standardWindowButton(.miniaturizeButton)?.isHidden = true
            window.standardWindowButton(.zoomButton)?.isHidden = true
            window.center()
            aboutWindow = window
        }
        NSApp.activate()
        aboutWindow?.makeKeyAndOrderFront(nil)
    }
}

extension Bundle {
    var shortVersion: String { infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0" }
    var buildNumber: String { infoDictionary?["CFBundleVersion"] as? String ?? "1" }
}
