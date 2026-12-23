import XCTest
@testable import DailyOS

final class HabitProgressTests: XCTestCase {
    private let calendar = TestCalendar.utc

    private func progress(days: [Date], target: Int = 1, weekdays: Set<Int> = Weekday.all) -> HabitProgress {
        let counts = Dictionary(days.map { (calendar.startOfDay(for: $0), target) }, uniquingKeysWith: +)
        return HabitProgress(weekdays: weekdays, target: target, createdAt: TestCalendar.date(2026, 12, 1),
                             counts: counts, calendar: calendar)
    }

    func testStreakCountsBackFromToday() {
        let p = progress(days: [TestCalendar.date(2026, 12, 19), TestCalendar.date(2026, 12, 20), TestCalendar.date(2026, 12, 21)])
        XCTAssertEqual(p.currentStreak(asOf: TestCalendar.date(2026, 12, 21, 15)), 3)
    }

    func testUnfinishedTodayDoesNotBreakStreak() {
        let p = progress(days: [TestCalendar.date(2026, 12, 19), TestCalendar.date(2026, 12, 20)])
        XCTAssertEqual(p.currentStreak(asOf: TestCalendar.date(2026, 12, 21, 9)), 2)
    }

    func testMissedDayBreaksStreak() {
        let p = progress(days: [TestCalendar.date(2026, 12, 18), TestCalendar.date(2026, 12, 20)])
        XCTAssertEqual(p.currentStreak(asOf: TestCalendar.date(2026, 12, 21)), 1)
    }

    func testUnscheduledDaysAreSkipped() {
        // Weekdays only: Fri 18 and Mon 21 completed, weekend in between is a rest.
        let p = progress(days: [TestCalendar.date(2026, 12, 18), TestCalendar.date(2026, 12, 21)], weekdays: Weekday.workdays)
        XCTAssertEqual(p.currentStreak(asOf: TestCalendar.date(2026, 12, 21)), 2)
    }

    func testLongestStreak() {
        let days = [1, 2, 3, 5, 6].map { TestCalendar.date(2026, 12, $0) }
        XCTAssertEqual(progress(days: days).longestStreak(through: TestCalendar.date(2026, 12, 10)), 3)
    }

    func testTargetCounts() {
        let day = TestCalendar.date(2026, 12, 21)
        let p = HabitProgress(weekdays: Weekday.all, target: 8, createdAt: day,
                              counts: [day: 4], calendar: calendar)
        XCTAssertFalse(p.isComplete(on: day))
        XCTAssertEqual(p.ratio(on: day), 0.5, accuracy: 0.001)
    }

    func testCompletionRateIgnoresDaysBeforeCreation() {
        let created = TestCalendar.date(2026, 12, 20)
        let p = HabitProgress(weekdays: Weekday.all, target: 1, createdAt: created,
                              counts: [created: 1], calendar: calendar)
        XCTAssertEqual(p.completionRate(days: 7, endingOn: TestCalendar.date(2026, 12, 21)), 0.5, accuracy: 0.001)
    }
}
