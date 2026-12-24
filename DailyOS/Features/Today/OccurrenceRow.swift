import SwiftUI

/// A timeline row for one occurrence with quick actions.
struct OccurrenceRow: View {
    let occurrence: ReminderOccurrence
    let now: Date
    var isLast = false

    @Environment(AppModel.self) private var app
    @State private var isHovering = false

    private var reminder: Reminder { occurrence.reminder }
    private var category: ReminderCategory { reminder.category }
    private var canToggle: Bool { occurrence.isDone || occurrence.canAct(at: now) }

    var body: some View {
        HStack(alignment: .top, spacing: DS.Spacing.m) {
            Text(Formatters.time(occurrence.date))
                .font(.dsTime)
                .foregroundStyle(occurrence.isOverdue(now: now) ? Color.orange : Color.secondary)
                .frame(width: 64, alignment: .trailing)
                .padding(.top, 15)

            rail

            HStack(spacing: DS.Spacing.m) {
                CategoryIcon(category: category, size: 30)
                    .opacity(occurrence.isResolved ? 0.55 : 1)
                VStack(alignment: .leading, spacing: 2) {
                    Text(reminder.title)
                        .font(.dsHeadline)
                        .strikethrough(occurrence.isDone, color: .secondary)
                        .foregroundStyle(occurrence.isResolved ? .secondary : .primary)
                        .lineLimit(1)
                    HStack(spacing: 4) {
                        Text(category.title)
                        Text("·")
                        statusText
                        QuietMark(occurrence: occurrence)
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                }
                Spacer(minLength: DS.Spacing.s)

                if isHovering && !occurrence.isResolved && occurrence.canAct(at: now) {
                    Button { app.snooze(reminder, occurrence: occurrence.date) } label: {
                        Image(systemName: "zzz")
                    }
                    .buttonStyle(.icon)
                    .help("Snooze \(Formatters.duration(minutes: reminder.snoozeMinutes))")
                    .accessibilityLabel("Snooze \(Formatters.duration(minutes: reminder.snoozeMinutes))")
                    .transition(.opacity)
                }
                actionsMenu
                CompletionButton(isDone: occurrence.isDone, tint: category.color) {
                    withAnimation(.snappy) { app.toggleCompletion(occurrence) }
                }
                // Before its time only the space is there, so the rows still line up.
                .opacity(canToggle ? 1 : 0)
                .disabled(!canToggle)
                .accessibilityHidden(!canToggle)
            }
            .padding(.vertical, DS.Spacing.s)
            .padding(.horizontal, DS.Spacing.s)
            .hoverHighlight()
            .contentShape(Rectangle())
            .onTapGesture(count: 2) { app.edit(reminder) }
        }
        .fixedSize(horizontal: false, vertical: true)
        .onHover { hovering in withAnimation(.easeOut(duration: 0.12)) { isHovering = hovering } }
        .contextMenu { OccurrenceMenuItems(occurrence: occurrence, now: now) }
        .accessibilityElement(children: .contain)
        .accessibilityAction(named: "Edit Reminder") { app.edit(reminder) }
    }

    private var rail: some View {
        VStack(spacing: 0) {
            ZStack {
                Circle()
                    .strokeBorder(category.color, lineWidth: 2)
                    .background(Circle().fill(occurrence.isDone ? category.color : Color.dsCard))
            }
            .frame(width: 11, height: 11)
            .padding(.top, 18)
            Rectangle()
                .fill(Color.primary.opacity(isLast ? 0 : 0.08))
                .frame(width: 2)
                .frame(maxHeight: .infinity)
        }
        .frame(width: 12)
    }

    @ViewBuilder private var statusText: some View {
        if occurrence.isDone {
            Text(doneText).foregroundStyle(.green)
        } else if occurrence.isSkipped {
            Text("Skipped")
        } else if let until = occurrence.snoozedUntil, until > now {
            Text("Snoozed until \(Formatters.time(until))").foregroundStyle(.orange)
        } else if occurrence.isOverdue(now: now) {
            Text("Overdue").foregroundStyle(.orange)
        } else {
            Text(Formatters.relative(from: now, to: occurrence.date))
        }
    }

    private var doneText: String {
        guard let log = occurrence.log else { return String(localized: "Done") }
        return String(localized: "Done at \(Formatters.time(log.loggedAt))")
    }

    private var actionsMenu: some View {
        Menu {
            OccurrenceMenuItems(occurrence: occurrence, now: now)
        } label: {
            Image(systemName: "ellipsis")
        }
        .menuStyle(.button)
        .buttonStyle(.borderless)
        .menuIndicator(.hidden)
        .fixedSize()
        .opacity(isHovering ? 1 : 0.35)
        .help("More actions")
        .accessibilityLabel("More actions for \(reminder.title)")
    }
}

/// Shared actions for an occurrence (row menu and context menu). Before its time there's
/// nothing to answer yet, only the reminder itself to change.
struct OccurrenceMenuItems: View {
    let occurrence: ReminderOccurrence
    let now: Date
    @Environment(AppModel.self) private var app

    var body: some View {
        let reminder = occurrence.reminder
        let canAct = occurrence.canAct(at: now)
        if occurrence.isResolved || occurrence.status == .snoozed {
            Button("Undo", systemImage: "arrow.uturn.backward") { app.undo(reminder, occurrence: occurrence.date) }
        }
        if canAct && !occurrence.isDone {
            Button("Mark as Done", systemImage: "checkmark.circle") { app.complete(reminder, occurrence: occurrence.date) }
        }
        if canAct && !occurrence.isResolved {
            Button("Skip", systemImage: "forward.end") { app.skip(reminder, occurrence: occurrence.date) }
            Menu("Snooze", systemImage: "zzz") {
                ForEach(ReminderDraft.snoozeOptions, id: \.self) { minutes in
                    Button(Formatters.duration(minutes: minutes)) {
                        app.snooze(reminder, occurrence: occurrence.date, minutes: minutes)
                    }
                }
            }
        }
        if canAct || occurrence.log != nil { Divider() }
        Button("Edit Reminder…", systemImage: "pencil") { app.edit(reminder) }
        Button("Disable Reminder", systemImage: "bell.slash") { app.setEnabled(false, for: reminder) }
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
