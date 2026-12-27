import SwiftUI

/// A month of days. Everyday reminders would fill every square, so they're only counted; what
/// happens once, or once a week, is written out.
struct MonthScheduleView: View {
    let month: Date
    let gridStart: Date
    let occurrences: [ReminderOccurrence]
    var onOpenDay: (Date) -> Void

    private static let columns = Array(repeating: GridItem(.flexible(), spacing: 0), count: 7)

    /// Four to six weeks, as many as the month touches.
    private var days: [Date] {
        let calendar = Calendar.current
        let next = calendar.date(byAdding: .month, value: 1, to: calendar.startOfMonth(for: month)) ?? month
        let all = calendar.days(startingAt: gridStart, count: 42)
        return all.indices.filter { all[$0 / 7 * 7] < next }.map { all[$0] }
    }

    var body: some View {
        let calendar = Calendar.current
        let byDay = Dictionary(grouping: occurrences) { calendar.startOfDay(for: $0.date) }
        ScrollView {
            VStack(alignment: .leading, spacing: 9) {
                VStack(spacing: 0) {
                    LazyVGrid(columns: Self.columns, spacing: 0) {
                        ForEach(calendar.orderedWeekdays, id: \.self) { weekday in
                            Text(calendar.shortWeekdaySymbols[weekday - 1])
                                .font(.system(size: 12)).foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(11)
                        }
                    }
                    LazyVGrid(columns: Self.columns, spacing: 0) {
                        ForEach(days, id: \.self) { day in
                            // A button, so the keyboard (Full Keyboard Access) and VoiceOver can open the day.
                            Button { onOpenDay(day) } label: {
                                MonthDayCell(day: day, isInMonth: calendar.isDate(day, equalTo: month, toGranularity: .month),
                                             occurrences: byDay[day] ?? [])
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .cardStyle(padding: 0)
                Text("Everyday reminders are only counted here. What happens once, or once a week, is written out.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(DS.Spacing.l)
        }
    }
}

extension ReminderSchedule {
    /// Once, or on a day or two of the week.
    var isRare: Bool { kind == .once || activeWeekdays.count <= 2 }
}

private struct MonthDayCell: View {
    let day: Date
    let isInMonth: Bool
    let occurrences: [ReminderOccurrence]

    var body: some View {
        let isToday = Calendar.current.isDateInToday(day)
        let isPast = day < Calendar.current.startOfDay(for: Date())
        let rare = occurrences.filter(\.reminder.schedule.isRare)
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Text(day.formatted(.dateTime.day()))
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(isToday ? Color.dsWarningText : (isPast ? Color.secondary : Color.primary))
                Spacer(minLength: 0)
                if !occurrences.isEmpty {
                    Text(Formatters.number(occurrences.count)).font(.system(size: 11)).foregroundStyle(.tertiary).monospacedDigit()
                }
            }
            ForEach(rare.prefix(2)) { occurrence in chip(occurrence).opacity(isPast ? 0.5 : 1) }
            if rare.count > 2 { Text("\(rare.count - 2) more").font(.system(size: 11)).foregroundStyle(.secondary) }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, minHeight: 88, alignment: .topLeading)
        .opacity(isInMonth ? 1 : 0.4)
        .background(isToday ? Color.orange.opacity(0.1) : Color.clear)
        .overlay(alignment: .top) { Rectangle().fill(Color.primary.opacity(0.08)).frame(height: 1) }
        .overlay(alignment: .leading) { Rectangle().fill(Color.primary.opacity(0.08)).frame(width: 1) }
        .contentShape(Rectangle())
        .help("Open \(day.formatted(.dateTime.weekday(.wide).month().day()))")
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(day.formatted(.dateTime.weekday(.wide).month(.wide).day()) + (isToday ? String(localized: ", today") : ""))
        .accessibilityValue(occurrences.isEmpty ? String(localized: "No reminders") : String(localized: "\(occurrences.count) reminders"))
        .accessibilityHint("Opens the day")
    }

    private func chip(_ occurrence: ReminderOccurrence) -> some View {
        let friend = occurrence.reminder.friend
        return HStack(spacing: 6) {
            FriendIcon(friend: friend, cell: 1.5)
            VStack(alignment: .leading, spacing: 0) {
                Text(occurrence.reminder.title).font(.system(size: 11, weight: .semibold))
                Text(Formatters.time(occurrence.date)).font(.system(size: 10)).foregroundStyle(.secondary).monospacedDigit()
            }
            .lineLimit(1)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 5)
        .padding(.vertical, 3)
        .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Color(pixel: Sprite.of(friend).body).opacity(0.18)))
    }
}
