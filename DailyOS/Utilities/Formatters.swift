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
        if hours == 0 { return String(localized: "Every \(rest) min") }
        if rest == 0 { return hours == 1 ? String(localized: "Every hour") : String(localized: "Every \(hours) hours") }
        return String(localized: "Every \(hours) hr \(rest) min")
    }

    static func duration(minutes: Int) -> String {
        if minutes < 60 { return String(localized: "\(minutes) min") }
        let hours = minutes / 60
        let rest = minutes % 60
        return rest == 0 ? String(localized: "\(hours) hr") : String(localized: "\(hours) hr \(rest) min")
    }

    static func weekdayList(_ days: Set<Int>, calendar: Calendar = .current) -> String {
        if days == Weekday.all { return String(localized: "Every day") }
        if days == Weekday.workdays { return String(localized: "Weekdays") }
        if days == Weekday.weekend { return String(localized: "Weekends") }
        let symbols = calendar.shortWeekdaySymbols
        return calendar.orderedWeekdays.filter(days.contains).map { symbols[$0 - 1] }.joined(separator: ", ")
    }

    /// "in 25 min", "2 hr ago", "now".
    static func relative(from now: Date, to date: Date) -> String {
        let minutes = Int((date.timeIntervalSince(now) / 60).rounded())
        if minutes == 0 { return String(localized: "now") }
        let text = duration(minutes: abs(minutes) >= 180 ? abs(minutes) / 60 * 60 : abs(minutes))
        return minutes > 0 ? String(localized: "in \(text)") : String(localized: "\(text) ago")
    }

    /// "in 12 min": counts whole minutes as a clock does, down to "in 1 min".
    static func countdown(from now: Date, to date: Date) -> String {
        let minutes = max(Int((date.timeIntervalSince(now) / 60).rounded(.up)), 1)
        return String(localized: "in \(duration(minutes: minutes))")
    }

    /// "21 minutes", or "1 hr 15 min", counted as a clock does.
    static func until(_ date: Date, from now: Date) -> String {
        let minutes = max(Int((date.timeIntervalSince(now) / 60).rounded(.up)), 1)
        return minutes < 60 ? String(localized: "\(minutes) minutes") : duration(minutes: minutes)
    }

    /// "21m" or "1h", for the menu bar.
    static func short(from now: Date, to date: Date) -> String {
        let minutes = max(Int((date.timeIntervalSince(now) / 60).rounded(.up)), 1)
        return minutes < 60 ? String(localized: "\(minutes)m") : String(localized: "\(minutes / 60)h")
    }

    static func number(_ value: Int) -> String { value.formatted() }

    static func percent(_ value: Double) -> String {
        Int((value * 100).rounded()).formatted(.percent)
    }
}
