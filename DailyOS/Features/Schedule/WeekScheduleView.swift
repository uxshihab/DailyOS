import SwiftUI

/// Seven columns; repeating reminders on the same day collapse into one chip with a count.
struct WeekScheduleView: View {
    let start: Date
    let occurrences: [ReminderOccurrence]
    var onOpenDay: (Date) -> Void

    var body: some View {
        let calendar = Calendar.current
        let days = calendar.days(startingAt: start, count: 7)
        let byDay = Dictionary(grouping: occurrences) { calendar.startOfDay(for: $0.date) }

        ScrollView {
            HStack(alignment: .top, spacing: DS.Spacing.s) {
                ForEach(days, id: \.self) { day in
                    WeekDayColumn(day: day, occurrences: byDay[day] ?? [], onOpenDay: onOpenDay)
                }
            }
            .padding(DS.Spacing.l)
        }
    }
}

private struct WeekDayColumn: View {
    let day: Date
    let occurrences: [ReminderOccurrence]
    var onOpenDay: (Date) -> Void

    var body: some View {
        let calendar = Calendar.current
        let isToday = calendar.isDateInToday(day)
        let isPast = day < calendar.startOfDay(for: Date())
        let groups = grouped()
        let done = occurrences.filter(\.isDone).count

        VStack(alignment: .leading, spacing: DS.Spacing.s) {
            Button { onOpenDay(day) } label: {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(day.formatted(.dateTime.weekday(.abbreviated)).uppercased())
                        .lineLimit(1).minimumScaleFactor(0.6)
                        .font(.dsCaption)
                        .foregroundStyle(isToday ? Color.accentColor : Color.secondary)
                    Text(day.formatted(.dateTime.day()))
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(isToday ? Color.white : Color.primary)
                        .frame(minWidth: 26, minHeight: 26)
                        .background(Circle().fill(isToday ? Color.accentColor : .clear))
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Open day view")

            if !occurrences.isEmpty && (isPast || isToday) {
                ProgressView(value: Double(done), total: Double(occurrences.count))
                    .progressViewStyle(.linear)
                    .tint(.green)
                    .controlSize(.small)
            }

            if groups.isEmpty {
                Text("No reminders")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                    .padding(.top, DS.Spacing.xs)
            } else {
                ForEach(groups, id: \.first.id) { group in
                    EventChip(occurrence: group.first, style: .compact, count: group.count, doneCount: group.done)
                }
            }
        }
        .padding(DS.Spacing.s)
        .frame(maxWidth: .infinity, minHeight: 320, alignment: .topLeading)
        .background(
            RoundedRectangle(cornerRadius: DS.Radius.m, style: .continuous)
                .fill(isToday ? Color.accentColor.opacity(0.06) : Color.dsCard)
        )
        .overlay(
            RoundedRectangle(cornerRadius: DS.Radius.m, style: .continuous)
                .strokeBorder(isToday ? Color.accentColor.opacity(0.35) : Color.dsCardBorder)
        )
    }

    private struct ChipGroup {
        let first: ReminderOccurrence
        let count: Int
        let done: Int
    }

    private func grouped() -> [ChipGroup] {
        var order: [UUID] = []
        var buckets: [UUID: [ReminderOccurrence]] = [:]
        for occurrence in occurrences {
            let id = occurrence.reminder.uuid
            if buckets[id] == nil { order.append(id) }
            buckets[id, default: []].append(occurrence)
        }
        return order.compactMap { id in
            guard let items = buckets[id], let first = items.first else { return nil }
            return ChipGroup(first: first, count: items.count, done: items.filter(\.isDone).count)
        }
    }
}
