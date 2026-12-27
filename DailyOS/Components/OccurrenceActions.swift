import SwiftUI

/// What can be done with one occurrence, for its menu. Ticks are for those who keep a report,
/// and only once its time has come. One that's still ahead can be moved or skipped.
struct OccurrenceMenuItems: View {
    let occurrence: ReminderOccurrence
    let now: Date
    @Environment(AppModel.self) private var app

    var body: some View {
        let reminder = occurrence.reminder
        let hasCome = occurrence.canAct(at: now)
        if occurrence.isResolved, app.keepsReport || !hasCome {
            Button(hasCome ? String(localized: "Clear the answer") : String(localized: "Bring it back"), systemImage: "arrow.uturn.backward") {
                app.undo(reminder, occurrence: occurrence.date)
            }
        }
        if hasCome, app.keepsReport {
            if !occurrence.isDone {
                Button("Mark as Done", systemImage: "checkmark.circle") { app.complete(reminder, occurrence: occurrence.date) }
            }
            if !occurrence.isResolved {
                Button("Skip", systemImage: "forward.end") { app.skip(reminder, occurrence: occurrence.date) }
            }
        }
        if !hasCome, !occurrence.isResolved {
            ForEach([10, 30, 60], id: \.self) { minutes in
                Button("\(Formatters.duration(minutes: minutes)) later", systemImage: "clock") { app.postpone(occurrence, minutes: minutes) }
            }
            Button("Skip this one", systemImage: "arrow.right") { app.skipAhead(occurrence) }
        }
        Divider()
        Button("Edit Reminder…", systemImage: "pencil") { app.edit(reminder) }
        Button("Switch Off", systemImage: "bell.slash") { app.setEnabled(false, for: reminder) }
    }
}

struct CompletionButton: View {
    let isDone: Bool
    var tint: Color = .accentColor
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: isDone ? "checkmark.circle.fill" : "circle")
                .font(.system(size: 20, weight: .regular))
                .foregroundStyle(isDone ? tint : Color.secondary.opacity(0.7))
                .contentTransition(.symbolEffect(.replace))
                .frame(width: 28, height: 28)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(isDone ? String(localized: "Mark as not done") : String(localized: "Mark as done"))
        .accessibilityLabel(isDone ? String(localized: "Completed") : String(localized: "Not completed"))
        .accessibilityHint(isDone ? String(localized: "Marks the reminder as not done") : String(localized: "Marks the reminder as done"))
    }
}
