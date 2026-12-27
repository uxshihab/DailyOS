import SwiftUI

/// Seven days by the hour, with a friend at each time something is due.
struct WeekScheduleView: View {
    let start: Date
    let occurrences: [ReminderOccurrence]
    var onOpenDay: (Date) -> Void

    @Environment(AppModel.self) private var app
    @AppStorage(Prefs.offToday) private var offNote = ""
    @AppStorage(Prefs.keepReport) private var keepsReport = false
    @AppStorage(Prefs.quietHoursEnabled) private var quietOn = false
    @AppStorage(Prefs.quietStart) private var quietStart = QuietHours.disabled.startMinutes
    @AppStorage(Prefs.quietEnd) private var quietEnd = QuietHours.disabled.endMinutes

    private static let hourHeight: CGFloat = 37
    private static let axis: CGFloat = 58

    var body: some View {
        TimelineView(.everyMinute) { context in content(now: context.date) }
    }

    private func content(now: Date) -> some View {
        let calendar = Calendar.current
        let quiet = QuietHours(isEnabled: quietOn, startMinutes: quietStart, endMinutes: quietEnd)
        let status = FriendStatus(now: now, awake: app.awake(at: now), quietHours: quiet, keepsReport: keepsReport)
        let hours = occurrences.map { Double(calendar.minuteOfDay(for: $0.date)) / 60 }
        let scale = WeekScale(first: min(7, (hours.min() ?? 7).rounded(.down)),
                              last: min(max(23, ((hours.max() ?? 23) + 0.4).rounded(.up)), 24), hourHeight: Self.hourHeight)
        let byDay = Dictionary(grouping: occurrences) { calendar.startOfDay(for: $0.date) }
        let off = DayNote.off(offNote, on: now)

        return ScrollView {
            VStack(alignment: .leading, spacing: 9) {
                HStack(alignment: .bottom, spacing: 0) {
                    axis(scale)
                    ForEach(calendar.days(startingAt: start, count: 7), id: \.self) { day in
                        WeekDayColumn(day: day, visits: byDay[day] ?? [], scale: scale, status: status, off: off, onOpen: { onOpenDay(day) })
                            .overlay(alignment: .leading) { Rectangle().fill(Color.primary.opacity(0.08)).frame(width: 1) }
                    }
                }
                .cardStyle(padding: 0)
                if quiet.isEnabled {
                    Text("The grey part is your quiet hours, \(Formatters.time(minuteOfDay: quietStart) + " – " + Formatters.time(minuteOfDay: quietEnd)). Nothing pops up then.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(DS.Spacing.l)
        }
    }

    private func axis(_ scale: WeekScale) -> some View {
        ZStack(alignment: .topTrailing) {
            ForEach(scale.labels, id: \.self) { hour in
                Text(Formatters.hourLabel(hour % 24))
                    .font(.system(size: 11)).foregroundStyle(.secondary).monospacedDigit()
                    .fixedSize()
                    .frame(height: 16)
                    .offset(x: -9, y: scale.y(Double(hour)) - 8)
            }
        }
        .frame(width: Self.axis, height: scale.height, alignment: .topTrailing)
    }
}

/// Places the hours of a day down a column.
private struct WeekScale {
    let first, last: Double
    let hourHeight: CGFloat

    var height: CGFloat { CGFloat(last - first) * hourHeight + 18 }
    func y(_ hour: Double) -> CGFloat { 14 + CGFloat(hour - first) * hourHeight }
    var labels: [Int] { (0...24).filter { $0 % 2 == 0 && Double($0) >= first && Double($0) <= last } }
}

private struct WeekDayColumn: View {
    let day: Date
    let visits: [ReminderOccurrence]
    let scale: WeekScale
    let status: FriendStatus
    let off: Set<Friend>
    let onOpen: () -> Void

    private func hour(_ date: Date) -> Double { Double(Calendar.current.minuteOfDay(for: date)) / 60 }

    var body: some View {
        let isToday = Calendar.current.isDate(day, inSameDayAs: status.now)
        VStack(spacing: 0) {
            Button(action: onOpen) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(day.formatted(.dateTime.weekday(.abbreviated)))
                        .font(.system(size: 12))
                        .foregroundStyle(isToday ? Color.dsWarningText : Color.secondary)
                    Text(day.formatted(.dateTime.day()))
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(isToday ? Color.dsWarningText : (day < status.now ? Color.secondary : Color.primary))
                }
                .lineLimit(1)
                .frame(maxWidth: .infinity)
                .frame(height: 46)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Open day view")
            Divider()
            GeometryReader { space in hours(width: space.size.width, isToday: isToday) }
                .frame(height: scale.height)
                .clipped()
        }
        .background(isToday ? Color.orange.opacity(0.1) : Color.clear)
    }

    private func hours(width: CGFloat, isToday: Bool) -> some View {
        let sorted = visits.sorted { ($0.date, $0.reminder.friend.rawValue) < ($1.date, $1.reminder.friend.rawValue) }
        let (lanes, count) = Self.lanes(sorted.map { scale.y(hour($0.date)) })
        // Side by side, closer together where there are many.
        let step = min(28, (width - 36) / CGFloat(max(count - 1, 1)))
        return ZStack(alignment: .topLeading) {
            ForEach(Array(status.quietHours.bands.enumerated()), id: \.offset) { _, band in
                let top = Double(band.lowerBound) / 60 <= scale.first ? 0 : scale.y(Double(band.lowerBound) / 60)
                let bottom = min(max(scale.y(Double(band.upperBound) / 60), 0), scale.height)
                if bottom > top { Rectangle().fill(Color.dsSubtleFill).frame(height: bottom - top).offset(y: top) }
            }
            ForEach(scale.labels, id: \.self) { Rectangle().fill(Color.primary.opacity(0.05)).frame(height: 1).offset(y: scale.y(Double($0))) }
            ForEach(Array(sorted.enumerated()), id: \.element.id) { index, occurrence in
                ScheduleMark(occurrence: occurrence, status: status, isOff: isToday && off.contains(occurrence.reminder.friend))
                    .offset(x: 5 + CGFloat(lanes[index]) * step, y: scale.y(hour(occurrence.date)) - 14)
            }
            if isToday {
                let y = scale.y(hour(status.now))
                Rectangle().fill(Color.dsNow).frame(height: 2).offset(y: y - 1)
                Rectangle().fill(Color.dsNow).frame(width: 8, height: 8).offset(y: y - 4)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private static func lanes(_ places: [CGFloat]) -> (lanes: [Int], count: Int) {
        var ends: [CGFloat] = []
        let lanes = places.map { y -> Int in
            if let free = ends.firstIndex(where: { y - $0 >= 28 }) {
                ends[free] = y
                return free
            }
            ends.append(y)
            return ends.count - 1
        }
        return (lanes, ends.count)
    }
}

/// One occurrence as its friend, faded once it's over. Clicking it offers what can be done.
struct ScheduleMark: View {
    let occurrence: ReminderOccurrence
    let status: FriendStatus
    var isOff = false

    private var isFaint: Bool {
        if status.keepsReport, occurrence.isDone { return false }
        return occurrence.dueDate <= status.awake || occurrence.isSkipped || isOff || occurrence.isSilenced(by: status.quietHours)
    }

    private var when: String {
        occurrence.date.formatted(.dateTime.weekday(.wide)) + ", " + Formatters.time(occurrence.date)
    }

    var body: some View {
        Menu {
            Section("\(occurrence.reminder.title), \(Formatters.time(occurrence.date))") {
                OccurrenceMenuItems(occurrence: occurrence, now: status.now)
            }
        } label: {
            FriendIcon(friend: occurrence.reminder.friend)
                .opacity(isFaint ? 0.3 : 1)
                .frame(width: 26, height: 28)
                .contentShape(Rectangle())
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("\(occurrence.reminder.title)\n\(when)")
        .accessibilityLabel("\(occurrence.reminder.title), \(when)")
    }
}
