import Foundation

extension Calendar {
    /// Weekday numbers (1 = Sunday … 7 = Saturday) ordered from the calendar's first weekday.
    var orderedWeekdays: [Int] {
        (0..<7).map { (firstWeekday - 1 + $0) % 7 + 1 }
    }

    func startOfWeek(for date: Date) -> Date {
        let start = startOfDay(for: date)
        let weekday = component(.weekday, from: start)
        let offset = (weekday - firstWeekday + 7) % 7
        return self.date(byAdding: .day, value: -offset, to: start) ?? start
    }

    func startOfMonth(for date: Date) -> Date {
        self.date(from: dateComponents([.year, .month], from: date)) ?? startOfDay(for: date)
    }

    func endOfDay(for date: Date) -> Date {
        self.date(byAdding: .day, value: 1, to: startOfDay(for: date)) ?? date.addingTimeInterval(86_400)
    }

    func days(startingAt start: Date, count: Int) -> [Date] {
        let first = startOfDay(for: start)
        return (0..<max(count, 0)).compactMap { self.date(byAdding: .day, value: $0, to: first) }
    }

    func minuteOfDay(for date: Date) -> Int {
        let parts = dateComponents([.hour, .minute], from: date)
        return (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
    }

    /// The date on `day` at the given minute of the day, honouring daylight-saving changes.
    func date(on day: Date, minuteOfDay minutes: Int) -> Date? {
        let clamped = min(max(minutes, 0), 24 * 60 - 1)
        return self.date(bySettingHour: clamped / 60, minute: clamped % 60, second: 0, of: startOfDay(for: day))
    }
}
