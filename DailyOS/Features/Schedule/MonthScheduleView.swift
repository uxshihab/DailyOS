import SwiftUI

/// Six-week month grid with category dots and completion for past days.
struct MonthScheduleView: View {
    let month: Date
    let gridStart: Date
    let occurrences: [ReminderOccurrence]
    var onOpenDay: (Date) -> Void

    var body: some View {
        let calendar = Calendar.current
        let days = calendar.days(startingAt: gridStart, count: 42)
        let byDay = Dictionary(grouping: occurrences) { calendar.startOfDay(for: $0.date) }
        let columns = Array(repeating: GridItem(.flexible(), spacing: DS.Spacing.xs), count: 7)

        ScrollView {
            VStack(spacing: DS.Spacing.s) {
                LazyVGrid(columns: columns, spacing: DS.Spacing.xs) {
                    ForEach(calendar.orderedWeekdays, id: \.self) { weekday in
                        Text(calendar.shortWeekdaySymbols[weekday - 1].uppercased())
                            .font(.dsCaption)
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity)
                    }
                }
                LazyVGrid(columns: columns, spacing: DS.Spacing.xs) {
                    ForEach(days, id: \.self) { day in
                        // A button, so the keyboard (Full Keyboard Access) and VoiceOver can open the day.
                        Button { onOpenDay(day) } label: {
                            MonthDayCell(day: day,
                                         isInMonth: calendar.isDate(day, equalTo: month, toGranularity: .month),
                                         occurrences: byDay[day] ?? [])
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(DS.Spacing.l)
        }
    }
}

private struct MonthDayCell: View {
    let day: Date
    let isInMonth: Bool
    let occurrences: [ReminderOccurrence]

    @State private var isHovering = false

    var body: some View {
        let calendar = Calendar.current
        let isToday = calendar.isDateInToday(day)
        let isPast = day < calendar.startOfDay(for: Date())
        let categories = ReminderCategory.allCases.filter { c in occurrences.contains { $0.reminder.category == c } }
        let done = occurrences.filter(\.isDone).count

        VStack(alignment: .leading, spacing: DS.Spacing.xs) {
            Text(day.formatted(.dateTime.day()))
                .font(.system(size: 13, weight: isToday ? .bold : .medium))
                .foregroundStyle(isToday ? Color.white : Color.primary)
                .frame(minWidth: 24, minHeight: 24)
                .background(Circle().fill(isToday ? Color.accentColor : .clear))
            Spacer(minLength: 0)
            if !occurrences.isEmpty {
                HStack(spacing: 3) {
                    ForEach(categories.prefix(6)) { category in
                        Circle().fill(category.color).frame(width: 6, height: 6)
                    }
                }
                Text(isPast || isToday ? String(localized: "\(done)/\(occurrences.count) done") : String(localized: "\(occurrences.count) reminders"))
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                    .lineLimit(1)
            }
        }
        .padding(DS.Spacing.s)
        .frame(maxWidth: .infinity, minHeight: 88, alignment: .topLeading)
        .background(
            RoundedRectangle(cornerRadius: DS.Radius.m, style: .continuous)
                .fill(isInMonth ? Color.dsCard : Color.clear)
        )
        .overlay(
            RoundedRectangle(cornerRadius: DS.Radius.m, style: .continuous)
                .strokeBorder(isHovering ? Color.accentColor.opacity(0.5) : Color.dsCardBorder)
        )
        .opacity(isInMonth ? 1 : 0.45)
        .contentShape(Rectangle())
        .onHover { isHovering = $0 }
        .help("Open \(day.formatted(.dateTime.weekday(.wide).month().day()))")
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(day.formatted(.dateTime.weekday(.wide).month(.wide).day()) + (isToday ? String(localized: ", today") : ""))
        .accessibilityValue(occurrences.isEmpty ? String(localized: "No reminders")
                            : (isPast || isToday ? String(localized: "\(done) of \(occurrences.count) done") : String(localized: "\(occurrences.count) reminders")))
        .accessibilityHint("Opens the day")
    }
}
