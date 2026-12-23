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
