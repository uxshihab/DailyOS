import SwiftUI

struct AppCommands: Commands {
    let app: AppModel

    private var currentRange: ExportRange {
        ExportRange(rawValue: UserDefaults.standard.string(forKey: Prefs.exportRange) ?? "") ?? .month
    }

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("New Reminder") { app.newReminder() }
                .keyboardShortcut("n", modifiers: .command)
            Button("New Habit") { app.newHabit() }
                .keyboardShortcut("n", modifiers: [.command, .shift])
        }
        CommandGroup(replacing: .appInfo) {
            Button("About DailyOS") { app.showAbout() }
            Button("Check for Updates…") { Task { await app.checkForUpdates() } }
                .disabled(app.isCheckingForUpdates)
        }
        CommandGroup(replacing: .help) {
            Button("Welcome to DailyOS") { app.showWelcome() }
        }
        CommandGroup(replacing: .importExport) {
            Button("Back Up…") { app.backUpToFile() }
            Button("Restore from Backup…") { app.chooseBackupToRestore() }
            Menu("Export History") {
                Button("Reminder History (CSV)…") { app.exportHistory(.reminders, range: currentRange) }
                Button("Habit History (CSV)…") { app.exportHistory(.habits, range: currentRange) }
            }
        }
        CommandMenu("Reminders") {
            if app.isPaused {
                Button("Resume Reminders") { app.resumeReminders() }
            } else {
                Menu("Pause Reminders") {
                    ForEach(PauseOption.allCases) { option in
                        Button(option.title) { app.pauseReminders(option) }
                    }
                }
            }
        }
        CommandMenu("Go") {
            ForEach(Array(SidebarItem.primary.enumerated()), id: \.element) { index, item in
                Button(item.title) { app.selection = item }
                    .keyboardShortcut(KeyEquivalent(Character(String(index + 1))), modifiers: .command)
            }
            Divider()
            Button("All Reminders") { app.selection = .allReminders }
                .keyboardShortcut("0", modifiers: .command)
        }
    }
}
