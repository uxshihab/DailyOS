import SwiftUI

/// Hour-by-hour timeline for one day.
struct DayScheduleView: View {
    let day: Date
    let occurrences: [ReminderOccurrence]

    @Environment(AppModel.self) private var app

    var body: some View {
        // Each minute, so a reminder can be marked done as soon as its time comes.
        TimelineView(.everyMinute) { context in content(now: context.date) }
    }

    private func content(now: Date) -> some View {
        let calendar = Calendar.current
        let byHour = Dictionary(grouping: occurrences) { calendar.component(.hour, from: $0.date) }
        let hours = visibleHours(byHour.keys)
        let isToday = calendar.isDateInToday(day)
        let currentHour = calendar.component(.hour, from: now)
        let done = occurrences.filter(\.isDone).count

        return ScrollView {
            VStack(alignment: .leading, spacing: DS.Spacing.l) {
                HStack(spacing: DS.Spacing.l) {
                    Label("\(occurrences.count) reminders", systemImage: "bell")
                    Label("\(done) completed", systemImage: "checkmark.circle")
                    Spacer()
                    HStack(spacing: 4) {
                        ForEach(ReminderCategory.allCases.filter { c in occurrences.contains { $0.reminder.category == c } }) { category in
                            Circle().fill(category.color).frame(width: 7, height: 7).help(category.title)
                        }
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)

                if occurrences.isEmpty {
                    VStack(spacing: DS.Spacing.m) {
                        InlineEmptyState(symbol: "calendar", title: String(localized: "Nothing scheduled"),
                                         message: String(localized: "There are no reminders on this day."))
                        Button("Add Reminder on This Day") { app.newReminder(day: day) }
                    }
                    .cardStyle()
                } else {
                    VStack(spacing: 0) {
                        ForEach(hours, id: \.self) { hour in
                            HStack(alignment: .top, spacing: DS.Spacing.m) {
                                Text(Formatters.hourLabel(hour))
                                    .font(.dsTime)
                                    .foregroundStyle(isToday && hour == currentHour ? Color.red : Color.secondary)
                                    .frame(width: 56, alignment: .trailing)
                                    .padding(.top, DS.Spacing.s)
                                VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                                    ForEach(byHour[hour] ?? []) { occurrence in
                                        EventChip(occurrence: occurrence, style: .full, now: now)
                                    }
                                }
                                .frame(maxWidth: .infinity, minHeight: 34, alignment: .topLeading)
                                .padding(.vertical, DS.Spacing.xs)
                            }
                            .overlay(alignment: .top) {
                                Rectangle().fill(Color.primary.opacity(0.06)).frame(height: 1).padding(.leading, 68)
                            }
                        }
                    }
                    .cardStyle()
                }
            }
            .pageLayout()
        }
    }

    /// Working hours plus any hour that has reminders.
    private func visibleHours<S: Sequence>(_ busy: S) -> [Int] where S.Element == Int {
        let busySet = Set(busy)
        let first = min(busySet.min() ?? 7, 7)
        let last = max(busySet.max() ?? 21, 21)
        return Array(first...last)
    }
}

enum EventChipStyle { case full, compact }

/// A reminder occurrence on the calendar.
struct EventChip: View {
    let occurrence: ReminderOccurrence
    var style: EventChipStyle = .full
    var count: Int = 1
    var doneCount: Int = 0
    var now = Date()

    @Environment(AppModel.self) private var app

    private var category: ReminderCategory { occurrence.reminder.category }
    private var canLog: Bool { occurrence.log != nil || occurrence.canAct(at: now) }

    var body: some View {
        HStack(spacing: style == .full ? DS.Spacing.s : DS.Spacing.xs) {
            if style == .full {
                Text(Formatters.time(occurrence.date))
                    .font(.dsTime)
                    .foregroundStyle(.secondary)
                    .frame(width: 64, alignment: .leading)
                Image(systemName: category.symbolName)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(category.color)
                    .frame(width: 16)
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(occurrence.reminder.title)
                    .font(style == .full ? Font.dsHeadline : Font.system(size: 11, weight: .semibold))
                    .strikethrough(occurrence.isDone && count == 1, color: .secondary)
                    .lineLimit(style == .full ? 1 : 2)
                if style == .compact {
                    // Separate lines so narrow week columns never break the time mid-word.
                    Text(Formatters.time(occurrence.date))
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                    if count > 1 {
                        Text("\(doneCount) of \(count) done")
                            .font(.system(size: 10))
                            .foregroundStyle(.tertiary)
                            .monospacedDigit()
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                    }
                }
            }
            Spacer(minLength: 0)
            if style == .full {
                statusBadge
                if occurrence.isDone || occurrence.canAct(at: now) {
                    CompletionButton(isDone: occurrence.isDone, tint: category.color) {
                        withAnimation(.snappy) { app.toggleCompletion(occurrence) }
                    }
                }
            }
        }
        .padding(.vertical, style == .full ? DS.Spacing.xs : 5)
        .padding(.trailing, DS.Spacing.s)
        .padding(.leading, 3 + (style == .full ? DS.Spacing.s : DS.Spacing.xs))
        // The colour bar is an overlay, not a stack item, so it matches the chip's height
        // without letting the chip stretch to fill a column.
        .overlay(alignment: .leading) {
            RoundedRectangle(cornerRadius: 1.5).fill(category.color).frame(width: 3)
        }
        .overlay(alignment: .topTrailing) {
            // A corner badge instead of a column, so narrow week columns keep room for the title.
            if style == .compact && count == 1 && occurrence.isDone {
                Image(systemName: "checkmark")
                    .font(.system(size: 8, weight: .bold))
                    .foregroundStyle(category.color)
                    .padding(3)
            }
        }
        .background(RoundedRectangle(cornerRadius: DS.Radius.s, style: .continuous).fill(category.color.opacity(style == .full ? 0.07 : 0.1)))
        .clipShape(RoundedRectangle(cornerRadius: DS.Radius.s, style: .continuous))
        .opacity(occurrence.isResolved && count == 1 ? 0.65 : 1)
        .contentShape(Rectangle())
        .onTapGesture(count: 2) { app.edit(occurrence.reminder) }
        .accessibilityAction(named: "Edit Reminder") { app.edit(occurrence.reminder) }
        .contextMenu {
            if canLog { OccurrenceMenuItems(occurrence: occurrence, now: now) } else {
                Button("Edit Reminder…") { app.edit(occurrence.reminder) }
            }
        }
        .help("\(occurrence.reminder.title) — \(occurrence.reminder.schedule.summary())")
    }

    @ViewBuilder private var statusBadge: some View {
        if occurrence.isSkipped {
            Text("Skipped").font(.caption).foregroundStyle(.secondary)
        } else if occurrence.isOverdue(now: now) {
            Text("Missed").font(.caption).foregroundStyle(.orange)
        }
    }
}
