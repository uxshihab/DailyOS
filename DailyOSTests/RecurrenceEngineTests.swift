import XCTest
@testable import DailyOS

final class RecurrenceEngineTests: XCTestCase {
    private let calendar = TestCalendar.utc
    private var engine: RecurrenceEngine { RecurrenceEngine(calendar: calendar) }
    private let monday = TestCalendar.date(2026, 12, 21)

    func testDailyFiresOnceAtTime() {
        let schedule = ReminderSchedule(kind: .daily, startDate: monday, hour: 9, minute: 30)
        XCTAssertEqual(engine.occurrences(of: schedule, on: monday), [TestCalendar.date(2026, 12, 21, 9, 30)])
    }

    func testNothingBeforeStartDate() {
        let schedule = ReminderSchedule(kind: .daily, startDate: monday, hour: 9)
        XCTAssertTrue(engine.occurrences(of: schedule, on: TestCalendar.date(2026, 12, 20)).isEmpty)
    }

    func testOnceOnlyOnItsDay() {
        let schedule = ReminderSchedule(kind: .once, startDate: monday, hour: 14)
        XCTAssertEqual(engine.occurrences(of: schedule, on: monday).count, 1)
        XCTAssertTrue(engine.occurrences(of: schedule, on: TestCalendar.date(2026, 12, 22)).isEmpty)
    }

    func testWeekdaysSkipWeekend() {
        let schedule = ReminderSchedule(kind: .weekdays, startDate: monday, hour: 9)
        let week = engine.occurrences(of: schedule, from: monday, to: TestCalendar.date(2026, 12, 28))
        XCTAssertEqual(week.count, 5)
    }

    func testWeekendsOnly() {
        let schedule = ReminderSchedule(kind: .weekends, startDate: monday, hour: 10)
        let week = engine.occurrences(of: schedule, from: monday, to: TestCalendar.date(2026, 12, 28))
        XCTAssertEqual(week.map { calendar.component(.weekday, from: $0) }, [7, 1])
    }

    func testCustomDays() {
        let schedule = ReminderSchedule(kind: .custom, startDate: monday, hour: 8, customWeekdays: [2, 4, 6])
        let week = engine.occurrences(of: schedule, from: monday, to: TestCalendar.date(2026, 12, 28))
        XCTAssertEqual(week.count, 3)
    }

    func testIntervalExpandsWindowInclusive() {
        let schedule = ReminderSchedule(kind: .interval, startDate: monday, intervalMinutes: 60,
                                        windowStartMinutes: 9 * 60, windowEndMinutes: 18 * 60)
        let dates = engine.occurrences(of: schedule, on: monday)
        XCTAssertEqual(dates.count, 10)
        XCTAssertEqual(dates.first, TestCalendar.date(2026, 12, 21, 9))
        XCTAssertEqual(dates.last, TestCalendar.date(2026, 12, 21, 18))
        XCTAssertEqual(schedule.occurrencesPerDay, 10)
    }

    func testIntervalRespectsDays() {
        let schedule = ReminderSchedule(kind: .interval, startDate: monday, customWeekdays: Weekday.workdays,
                                        intervalMinutes: 120, windowStartMinutes: 600, windowEndMinutes: 960)
        XCTAssertTrue(engine.occurrences(of: schedule, on: TestCalendar.date(2026, 12, 26)).isEmpty) // Saturday
        XCTAssertEqual(engine.occurrences(of: schedule, on: monday).count, 4)
    }

    func testRangeIsHalfOpen() {
        let schedule = ReminderSchedule(kind: .daily, startDate: monday, hour: 9)
        let start = TestCalendar.date(2026, 12, 21, 9)
        let dates = engine.occurrences(of: schedule, from: start, to: TestCalendar.date(2026, 12, 23, 9))
        XCTAssertEqual(dates, [start, TestCalendar.date(2026, 12, 22, 9)])
    }

    func testNextOccurrence() {
        let schedule = ReminderSchedule(kind: .weekdays, startDate: monday, hour: 9)
        let fridayEvening = TestCalendar.date(2026, 12, 25, 18)
        XCTAssertEqual(engine.nextOccurrence(of: schedule, after: fridayEvening), TestCalendar.date(2026, 12, 28, 9))
    }

    func testMinuteOfDaySetterClamps() {
        var schedule = ReminderSchedule()
        schedule.minuteOfDay = 25 * 60
        XCTAssertEqual(schedule.hour, 23)
        XCTAssertEqual(schedule.minute, 59)
    }
}
