import Foundation

/// Calendar weekday numbers as used by `Calendar` (1 = Sunday … 7 = Saturday).
enum Weekday {
    static let all: Set<Int> = [1, 2, 3, 4, 5, 6, 7]
    static let workdays: Set<Int> = [2, 3, 4, 5, 6]
    static let weekend: Set<Int> = [1, 7]
}

enum RepeatKind: String, CaseIterable, Codable, Identifiable {
    case once
    case daily
    case weekdays
    case weekends
    case custom
    case interval

    var id: String { rawValue }

    var title: String {
        switch self {
        case .once: String(localized: "Does not repeat")
        case .daily: String(localized: "Every day")
        case .weekdays: String(localized: "Weekdays")
        case .weekends: String(localized: "Weekends")
        case .custom: String(localized: "Specific days")
        case .interval: String(localized: "At an interval")
        }
    }
}

/// A value description of when a reminder fires. Persisted as flat fields on `Reminder`.
struct ReminderSchedule: Hashable, Codable {
    static let minimumInterval = 15
    static let intervalOptions = [15, 20, 30, 45, 60, 90, 120, 180, 240]
    static let maximumDailyOccurrences = 48

    var kind: RepeatKind = .daily
    /// First day the schedule is active (for `.once`, the only day).
    var startDate: Date = Date()
    var hour: Int = 9
    var minute: Int = 0
    /// Days used by `.custom` and `.interval`.
    var customWeekdays: Set<Int> = Weekday.all
    var intervalMinutes: Int = 60
    var windowStartMinutes: Int = 9 * 60
    var windowEndMinutes: Int = 18 * 60

    var minuteOfDay: Int {
        get { hour * 60 + minute }
        set {
            let clamped = min(max(newValue, 0), 24 * 60 - 1)
            hour = clamped / 60
            minute = clamped % 60
        }
    }

    var activeWeekdays: Set<Int> {
        switch kind {
        case .once, .daily: Weekday.all
        case .weekdays: Weekday.workdays
        case .weekends: Weekday.weekend
        case .custom, .interval: customWeekdays
        }
    }

    var occurrencesPerDay: Int {
        guard kind == .interval else { return 1 }
        guard windowEndMinutes >= windowStartMinutes else { return 0 }
        return (windowEndMinutes - windowStartMinutes) / max(intervalMinutes, Self.minimumInterval) + 1
    }

    /// Every minute of the day this schedule fires.
    var minutesOfDay: [Int] {
        guard kind == .interval else { return [minuteOfDay] }
        let start = max(windowStartMinutes, 0), step = max(intervalMinutes, Self.minimumInterval)
        return (0..<min(max(occurrencesPerDay, 0), Self.maximumDailyOccurrences)).map { start + $0 * step }
    }

    /// Earliest minute of the day this schedule fires; used to sort lists.
    var firstMinuteOfDay: Int { kind == .interval ? windowStartMinutes : minuteOfDay }

    func summary(calendar: Calendar = .current) -> String {
        let time = Formatters.time(minuteOfDay: minuteOfDay, calendar: calendar)
        switch kind {
        case .once:
            return String(localized: "\(Formatters.shortDate(startDate, calendar: calendar)) at \(time)")
        case .daily:
            return String(localized: "Every day at \(time)")
        case .weekdays:
            return String(localized: "Weekdays at \(time)")
        case .weekends:
            return String(localized: "Weekends at \(time)")
        case .custom:
            return String(localized: "\(Formatters.weekdayList(customWeekdays, calendar: calendar)) at \(time)")
        case .interval:
            let from = Formatters.time(minuteOfDay: windowStartMinutes, calendar: calendar)
            let until = Formatters.time(minuteOfDay: windowEndMinutes, calendar: calendar)
            var text = "\(Formatters.interval(intervalMinutes)) · \(from)–\(until)"
            if customWeekdays != Weekday.all {
                text += " · " + Formatters.weekdayList(customWeekdays, calendar: calendar)
            }
            return text
        }
    }
}
