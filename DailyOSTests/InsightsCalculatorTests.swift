import XCTest
@testable import DailyOS

final class InsightsCalculatorTests: XCTestCase {
    private let calendar = TestCalendar.utc
    private let id = UUID()

    private var reminder: ReminderSnapshot {
        ReminderSnapshot(id: id, title: "Water", category: .hydration,
                         schedule: ReminderSchedule(kind: .daily, startDate: TestCalendar.date(2026, 12, 1), hour: 9),
                         isEnabled: true)
    }

    private func log(_ day: Int, _ status: LogStatus) -> LogSnapshot {
        LogSnapshot(reminderID: id, category: .hydration, occurrence: TestCalendar.date(2026, 12, day, 9), status: status)
    }

    func testDailySummary() {
        let calc = InsightsCalculator(reminders: [reminder], logs: [log(20, .completed)], calendar: calendar)
        let summaries = calc.dailySummaries(days: 2, endingOn: TestCalendar.date(2026, 12, 21))
        XCTAssertEqual(summaries.map(\.completed), [1, 0])
        XCTAssertEqual(summaries.map(\.scheduled), [1, 1])
        XCTAssertEqual(summaries.first?.rate, 1)
    }

    func testOutcomesCountMissed() {
        let logs = [log(19, .completed), log(20, .skipped)]
        let calc = InsightsCalculator(reminders: [reminder], logs: logs, calendar: calendar)
        let totals = calc.outcomes(days: 3, now: TestCalendar.date(2026, 12, 21, 12))
        XCTAssertEqual(totals, OutcomeTotals(completed: 1, skipped: 1, missed: 1))
    }

    func testFutureOccurrencesAreNotMissed() {
        let calc = InsightsCalculator(reminders: [reminder], logs: [], calendar: calendar)
        XCTAssertEqual(calc.outcomes(days: 1, now: TestCalendar.date(2026, 12, 21, 8)).missed, 0)
    }

    func testCategoryPerformance() {
        let calc = InsightsCalculator(reminders: [reminder], logs: [log(20, .completed), log(21, .completed)], calendar: calendar)
        let stats = calc.categoryPerformance(days: 4, endingOn: TestCalendar.date(2026, 12, 21))
        XCTAssertEqual(stats.count, 1)
        XCTAssertEqual(stats[0].rate, 0.5, accuracy: 0.001)
    }

    func testWeeklyConsistencyHasRequestedWeeks() {
        let calc = InsightsCalculator(reminders: [reminder], logs: [log(21, .completed)], calendar: calendar)
        let weeks = calc.weeklyConsistency(weeks: 4, endingOn: TestCalendar.date(2026, 12, 21))
        XCTAssertEqual(weeks.count, 4)
        XCTAssertEqual(weeks.last?.weekStart, TestCalendar.date(2026, 12, 21))
        XCTAssertEqual(weeks.last?.rate, 1)
    }

    func testFormattersWeekdayList() {
        XCTAssertEqual(Formatters.weekdayList(Weekday.workdays, calendar: calendar), "Weekdays")
        XCTAssertEqual(Formatters.weekdayList([2, 4], calendar: calendar), "Mon, Wed")
        XCTAssertEqual(Formatters.interval(90), "Every 1 hr 30 min")
        XCTAssertEqual(Formatters.relative(from: TestCalendar.date(2026, 12, 21, 9), to: TestCalendar.date(2026, 12, 21, 9, 25)), "in 25 min")
    }
}
