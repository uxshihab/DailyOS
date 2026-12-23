import SwiftUI

struct AppCommands: Commands {
    let app: AppModel

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("New Reminder") { app.newReminder() }
                .keyboardShortcut("n", modifiers: .command)
            Button("New Habit") { app.newHabit() }
                .keyboardShortcut("n", modifiers: [.command, .shift])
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
