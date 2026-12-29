import Foundation
@testable import DailyOS

enum TestCalendar {
    static var utc: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        calendar.firstWeekday = 2 // Monday
        calendar.locale = Locale(identifier: "en_US_POSIX")
        return calendar
    }

    /// Builds a UTC date. 2026-12-21 is a Monday.
    static func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 0, _ minute: Int = 0) -> Date {
        utc.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }
}
