import SwiftUI

/// One day from morning to night, as a list.
struct DayScheduleView: View {
    let day: Date
    let occurrences: [ReminderOccurrence]

    @Environment(AppModel.self) private var app
    @AppStorage(Prefs.offToday) private var offNote = ""
    @AppStorage(Prefs.keepReport) private var keepsReport = false

    var body: some View {
        TimelineView(.everyMinute) { context in content(now: context.date) }
    }

    private func content(now: Date) -> some View {
        let isToday = Calendar.current.isDate(day, inSameDayAs: now)
        let off = isToday ? DayNote.off(offNote, on: now) : []
        // The line at the present moment goes before the first one that's still to come.
        let nowIndex = isToday ? (occurrences.firstIndex(where: { $0.dueDate > now }) ?? occurrences.count) : -1

        return ScrollView {
            Group {
                if occurrences.isEmpty {
                    VStack(spacing: DS.Spacing.m) {
                        InlineEmptyState(symbol: "calendar", title: String(localized: "Nothing scheduled"),
                                         message: String(localized: "There are no reminders on this day."))
                        if day >= Calendar.current.startOfDay(for: now) {
                            Button("Add Reminder on This Day") { app.newReminder(day: day) }.buttonStyle(.app())
                        }
                    }
                } else {
                    VStack(spacing: 0) {
                        ForEach(Array(occurrences.enumerated()), id: \.element.id) { index, occurrence in
                            if index == nowIndex { NowLine(now: now) }
                            DayRow(occurrence: occurrence, now: now, keepsReport: keepsReport, isOff: off.contains(occurrence.reminder.friend))
                        }
                        if nowIndex == occurrences.count { NowLine(now: now) }
                    }
                }
            }
            .cardStyle()
            .pageLayout()
        }
    }
}

private struct NowLine: View {
    let now: Date

    var body: some View {
        HStack(spacing: DS.Spacing.m) {
            Text(Formatters.time(now)).font(.dsTime).foregroundStyle(.red).frame(width: 70, alignment: .leading)
            Rectangle().fill(Color.dsNow).frame(height: 2)
        }
        .padding(.vertical, 3)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Current time \(Formatters.time(now))")
    }
}

private struct DayRow: View {
    let occurrence: ReminderOccurrence
    let now: Date
    let keepsReport: Bool
    let isOff: Bool
    @Environment(AppModel.self) private var app

    private var detail: String {
        let friend = occurrence.reminder.friend.title
        if occurrence.isDone, keepsReport, let log = occurrence.log { return friend + " · " + String(localized: "Done at \(Formatters.time(log.loggedAt))") }
        if occurrence.isSkipped { return friend + " · " + String(localized: "Skipped") }
        if let until = occurrence.snoozedUntil, until > now { return friend + " · " + String(localized: "Moved to \(Formatters.time(until))") }
        return isOff ? friend + " · " + String(localized: "Off for today") : friend
    }

    var body: some View {
        let isOver = (occurrence.dueDate <= now || occurrence.isSkipped || isOff) && !(keepsReport && occurrence.isDone)
        HStack(spacing: DS.Spacing.m) {
            Text(Formatters.time(occurrence.date)).font(.dsTime).foregroundStyle(.secondary).frame(width: 70, alignment: .leading)
            FriendIcon(friend: occurrence.reminder.friend).frame(width: 32).opacity(isOver ? 0.4 : 1)
            VStack(alignment: .leading, spacing: 1) {
                Text(occurrence.reminder.title).font(.dsHeadline).lineLimit(1)
                HStack(spacing: 6) {
                    Text(detail)
                    QuietMark(occurrence: occurrence)
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            .opacity(isOver ? 0.6 : 1)
            Spacer(minLength: DS.Spacing.s)
            Menu { OccurrenceMenuItems(occurrence: occurrence, now: now) } label: { Image(systemName: "ellipsis") }
                .menuStyle(.button)
                .buttonStyle(.borderless)
                .menuIndicator(.hidden)
                .fixedSize()
                .help("More actions")
                .accessibilityLabel("More actions for \(occurrence.reminder.title)")
            if keepsReport, occurrence.canAct(at: now) {
                CompletionButton(isDone: occurrence.isDone, tint: .dsOn) { withAnimation(.snappy) { app.toggleCompletion(occurrence) } }
            }
        }
        .frame(height: 46)
        .contentShape(Rectangle())
        .onTapGesture(count: 2) { app.edit(occurrence.reminder) }
        .contextMenu { OccurrenceMenuItems(occurrence: occurrence, now: now) }
    }
}
