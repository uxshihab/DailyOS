import Foundation

/// Expands a `ReminderSchedule` into concrete fire dates.
struct RecurrenceEngine {
    var calendar: Calendar = .current

    func occurs(_ schedule: ReminderSchedule, on day: Date) -> Bool {
        let dayStart = calendar.startOfDay(for: day)
        let firstDay = calendar.startOfDay(for: schedule.startDate)
        guard dayStart >= firstDay else { return false }
        if schedule.kind == .once { return dayStart == firstDay }
        return schedule.activeWeekdays.contains(calendar.component(.weekday, from: dayStart))
    }

    func occurrences(of schedule: ReminderSchedule, on day: Date) -> [Date] {
        guard occurs(schedule, on: day) else { return [] }
        switch schedule.kind {
        case .interval:
            let step = max(schedule.intervalMinutes, ReminderSchedule.minimumInterval)
            let end = min(schedule.windowEndMinutes, 24 * 60 - 1)
            var minute = max(schedule.windowStartMinutes, 0)
            var dates: [Date] = []
            while minute <= end, dates.count < ReminderSchedule.maximumDailyOccurrences {
                if let date = calendar.date(on: day, minuteOfDay: minute) { dates.append(date) }
                minute += step
            }
            return dates
        case .once, .daily, .weekdays, .weekends, .custom:
            return calendar.date(on: day, minuteOfDay: schedule.minuteOfDay).map { [$0] } ?? []
        }
    }

    /// Occurrences in `[start, end)`.
    func occurrences(of schedule: ReminderSchedule, from start: Date, to end: Date) -> [Date] {
        guard start < end else { return [] }
        var dates: [Date] = []
        var day = calendar.startOfDay(for: start)
        while day < end {
            dates += occurrences(of: schedule, on: day).filter { $0 >= start && $0 < end }
            guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
            day = next
        }
        return dates
    }

    /// The first occurrence strictly after `date`, searching up to `horizonDays` ahead.
    func nextOccurrence(of schedule: ReminderSchedule, after date: Date, horizonDays: Int = 14) -> Date? {
        guard let end = calendar.date(byAdding: .day, value: horizonDays, to: date) else { return nil }
        return occurrences(of: schedule, from: date, to: end).first { $0 > date }
    }
}
