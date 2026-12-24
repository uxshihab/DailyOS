import XCTest
@testable import DailyOS

final class NotificationPlannerTests: XCTestCase {
    private let calendar = TestCalendar.utc
    private let now = TestCalendar.date(2026, 12, 21, 12)

    private func reminder(_ schedule: ReminderSchedule, enabled: Bool = true) -> ReminderSnapshot {
        ReminderSnapshot(id: UUID(), title: "Test", category: .hydration, schedule: schedule, isEnabled: enabled)
    }

    private var planner: NotificationPlanner { NotificationPlanner(calendar: calendar, horizonDays: 7, limit: 60) }

    func testPlansOnlyFutureOccurrences() {
        let daily = reminder(ReminderSchedule(kind: .daily, startDate: TestCalendar.date(2026, 12, 1), hour: 9))
        let plan = planner.plan(reminders: [daily], handledKeys: [], quietHours: .disabled, now: now)
        XCTAssertEqual(plan.count, 7)
        XCTAssertEqual(plan.first?.date, TestCalendar.date(2026, 12, 22, 9))
    }

    func testSkipsDisabledAndHandled() {
        let schedule = ReminderSchedule(kind: .daily, startDate: TestCalendar.date(2026, 12, 1), hour: 18)
        let active = reminder(schedule)
        let disabled = reminder(schedule, enabled: false)
        let handled: Set<String> = [OccurrenceKey.make(active.id, TestCalendar.date(2026, 12, 21, 18))]
        let plan = planner.plan(reminders: [active, disabled], handledKeys: handled, quietHours: .disabled, now: now)
        XCTAssertEqual(plan.count, 6)
        XCTAssertTrue(plan.allSatisfy { $0.reminderID == active.id })
    }

    func testQuietHoursAcrossMidnight() {
        let quiet = QuietHours(isEnabled: true, startMinutes: 22 * 60, endMinutes: 7 * 60)
        XCTAssertTrue(quiet.contains(TestCalendar.date(2026, 12, 21, 23), calendar: calendar))
        XCTAssertTrue(quiet.contains(TestCalendar.date(2026, 12, 21, 6, 59), calendar: calendar))
        XCTAssertFalse(quiet.contains(TestCalendar.date(2026, 12, 21, 7), calendar: calendar))

        let late = reminder(ReminderSchedule(kind: .daily, startDate: TestCalendar.date(2026, 12, 1), hour: 23))
        XCTAssertTrue(planner.plan(reminders: [late], handledKeys: [], quietHours: quiet, now: now).isEmpty)
    }

    func testQuietHoursSayWhenTheyEnd() {
        let night = QuietHours(isEnabled: true, startMinutes: 22 * 60, endMinutes: 7 * 60)
        XCTAssertEqual(night.end(after: TestCalendar.date(2026, 12, 21, 23), calendar: calendar), TestCalendar.date(2026, 12, 22, 7))
        XCTAssertEqual(night.end(after: TestCalendar.date(2026, 12, 21, 6, 59), calendar: calendar), TestCalendar.date(2026, 12, 21, 7))
        XCTAssertNil(night.end(after: now, calendar: calendar))
        // Set for the day by mistake.
        let day = QuietHours(isEnabled: true, startMinutes: 10 * 60, endMinutes: 19 * 60)
        XCTAssertEqual(day.end(after: now, calendar: calendar), TestCalendar.date(2026, 12, 21, 19))
        XCTAssertNil(QuietHours(isEnabled: false, startMinutes: 10 * 60, endMinutes: 19 * 60).end(after: now, calendar: calendar))
    }

    func testQuietHoursCoverageOfASchedule() {
        let quiet = QuietHours(isEnabled: true, startMinutes: 22 * 60, endMinutes: 7 * 60)
        XCTAssertEqual(quiet.coverage(of: ReminderSchedule(kind: .daily, hour: 23)), .all)
        XCTAssertEqual(quiet.coverage(of: ReminderSchedule(kind: .daily, hour: 7)), .none)
        let early = ReminderSchedule(kind: .interval, intervalMinutes: 60, windowStartMinutes: 6 * 60, windowEndMinutes: 9 * 60)
        XCTAssertEqual(early.minutesOfDay, [360, 420, 480, 540])
        XCTAssertEqual(quiet.coverage(of: early), .some)
        XCTAssertEqual(QuietHours.disabled.coverage(of: early), .none)
        // The same times the reminder is planned for.
        let day = TestCalendar.date(2026, 12, 21)
        var schedule = early
        schedule.startDate = day
        let planned = RecurrenceEngine(calendar: calendar).occurrences(of: schedule, on: day)
        XCTAssertEqual(planned.map { calendar.minuteOfDay(for: $0) }, early.minutesOfDay)
    }

    func testLimitKeepsSoonest() {
        let hourly = reminder(ReminderSchedule(kind: .interval, startDate: TestCalendar.date(2026, 12, 1),
                                               intervalMinutes: 30, windowStartMinutes: 0, windowEndMinutes: 23 * 60))
        var limited = planner
        limited.limit = 5
        let plan = limited.plan(reminders: [hourly], handledKeys: [], quietHours: .disabled, now: now)
        XCTAssertEqual(plan.count, 5)
        XCTAssertEqual(plan.first?.date, TestCalendar.date(2026, 12, 21, 12, 30))
        XCTAssertEqual(plan, plan.sorted { $0.date < $1.date })
    }
}
