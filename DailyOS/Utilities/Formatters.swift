import Foundation

enum Formatters {
    static func time(_ date: Date, calendar: Calendar = .current) -> String {
        date.formatted(Date.FormatStyle(date: .omitted, time: .shortened,
                                        calendar: calendar, timeZone: calendar.timeZone))
    }

    static func time(minuteOfDay: Int, calendar: Calendar = .current) -> String {
        guard let date = calendar.date(on: Date(), minuteOfDay: minuteOfDay) else { return "" }
        return time(date, calendar: calendar)
    }

    static func shortDate(_ date: Date, calendar: Calendar = .current) -> String {
        date.formatted(Date.FormatStyle(calendar: calendar, timeZone: calendar.timeZone)
            .weekday(.abbreviated).month(.abbreviated).day())
    }

    static func hourLabel(_ hour: Int, calendar: Calendar = .current) -> String {
        guard let date = calendar.date(on: Date(), minuteOfDay: hour * 60) else { return "\(hour)" }
        return date.formatted(Date.FormatStyle(calendar: calendar, timeZone: calendar.timeZone).hour())
    }

    static func interval(_ minutes: Int) -> String {
        let hours = minutes / 60
        let rest = minutes % 60
        if hours == 0 { return "Every \(rest) min" }
        if rest == 0 { return hours == 1 ? "Every hour" : "Every \(hours) hours" }
        return "Every \(hours) hr \(rest) min"
    }

    static func duration(minutes: Int) -> String {
        if minutes < 60 { return "\(minutes) min" }
        let hours = minutes / 60
        let rest = minutes % 60
        return rest == 0 ? "\(hours) hr" : "\(hours) hr \(rest) min"
    }

    static func weekdayList(_ days: Set<Int>, calendar: Calendar = .current) -> String {
        if days == Weekday.all { return "Every day" }
        if days == Weekday.workdays { return "Weekdays" }
        if days == Weekday.weekend { return "Weekends" }
        let symbols = calendar.shortWeekdaySymbols
        return calendar.orderedWeekdays.filter(days.contains).map { symbols[$0 - 1] }.joined(separator: ", ")
    }

    /// "in 25 min", "2 hr ago", "now".
    static func relative(from now: Date, to date: Date) -> String {
        let minutes = Int((date.timeIntervalSince(now) / 60).rounded())
        if minutes == 0 { return "now" }
        let text = duration(minutes: abs(minutes) >= 180 ? abs(minutes) / 60 * 60 : abs(minutes))
        return minutes > 0 ? "in \(text)" : "\(text) ago"
    }

    static func number(_ value: Int) -> String { value.formatted() }

    static func percent(_ value: Double) -> String {
        "\(Int((value * 100).rounded()))%"
    }
}
