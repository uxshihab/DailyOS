import XCTest
@testable import DailyOS

final class WeeklySummaryTests: XCTestCase {
    private let calendar = TestCalendar.utc
    private let water = UUID(), walk = UUID()

    private func reminder(_ id: UUID, _ title: String, hour: Int) -> ReminderSnapshot {
        var schedule = ReminderSchedule(kind: .daily, hour: hour)
        schedule.startDate = TestCalendar.date(2026, 12, 1)
        return ReminderSnapshot(id: id, title: title, category: .hydration, schedule: schedule, isEnabled: true)
    }

    private func log(_ id: UUID, _ day: Int, _ hour: Int, _ status: LogStatus = .completed) -> LogSnapshot {
        LogSnapshot(reminderID: id, category: .hydration, occurrence: TestCalendar.date(2026, 12, day, hour), status: status)
    }

    func testSumsUpTheLastSevenDays() {
        // Sunday at 6 PM: water at 9 is due, the walk at 20 isn't yet.
        let now = TestCalendar.date(2026, 12, 27, 18)
        let logs = (21...27).map { log(water, $0, 9) } + [log(walk, 21, 20), log(walk, 22, 20, .skipped)]
            + (14...17).map { log(water, $0, 9) }
        let summary = WeeklySummary.make(reminders: [reminder(water, "Water", hour: 9), reminder(walk, "Walk", hour: 20)],
                                         logs: logs,
                                         streaks: [.init(habit: "Read", days: 5), .init(habit: "Stretch", days: 9), .init(habit: "New", days: 1)],
                                         now: now, calendar: calendar)
        XCTAssertEqual(summary.total, 13)
        XCTAssertEqual(summary.completed, 8)
        XCTAssertEqual(summary.days.map(\.rate), [1, 0.5, 0.5, 0.5, 0.5, 0.5, 1])
        XCTAssertEqual(summary.previousRate ?? 0, 4.0 / 13, accuracy: 0.001)
        XCTAssertEqual(summary.change, 31)
        XCTAssertEqual(summary.streak, .init(habit: "Stretch", days: 9))
        XCTAssertEqual(summary.missedMost, .init(title: "Walk", count: 4))
        XCTAssertFalse(summary.isEmpty)
    }

    func testNothingToCompareOrTell() {
        let now = TestCalendar.date(2026, 12, 27, 18)
        let first = WeeklySummary.make(reminders: [reminder(water, "Water", hour: 9)], logs: [log(water, 27, 9)],
                                       streaks: [], now: now, calendar: calendar)
        XCTAssertNil(first.previousRate)
        XCTAssertNil(first.comparison)
        let empty = WeeklySummary.make(reminders: [], logs: [], streaks: [.init(habit: "New", days: 1)], now: now, calendar: calendar)
        XCTAssertTrue(empty.isEmpty)
        XCTAssertEqual(empty.text, "")
    }

    func testShowsOnceAWeek() {
        let schedule = WeeklySummarySchedule()
        let sunday = TestCalendar.date(2026, 12, 27, 18)
        let lastWeek = TestCalendar.date(2026, 12, 20, 18)
        func next(_ now: Date, _ last: Date, _ quiet: QuietHours = .disabled) -> Date? {
            schedule.nextFire(after: now, lastShown: last, quietHours: quiet, calendar: calendar)
        }
        XCTAssertEqual(next(TestCalendar.date(2026, 12, 23, 10), lastWeek), sunday)
        // Shown: wait for next week.
        XCTAssertEqual(next(sunday.addingTimeInterval(5), sunday.addingTimeInterval(1)), TestCalendar.date(2027, 1, 3, 18))
        // The Mac was off: show it on Monday morning, but not on Tuesday.
        let monday = TestCalendar.date(2026, 12, 28, 9)
        XCTAssertEqual(next(monday, lastWeek), monday)
        XCTAssertEqual(next(TestCalendar.date(2026, 12, 29, 9), lastWeek), TestCalendar.date(2027, 1, 3, 18))
        // Back during quiet hours: wait until they end.
        let quiet = QuietHours(isEnabled: true, startMinutes: 22 * 60, endMinutes: 7 * 60)
        XCTAssertEqual(next(TestCalendar.date(2026, 12, 27, 23), lastWeek, quiet), TestCalendar.date(2026, 12, 28, 7))
    }

    func testWeeklyCardDoesNotReplaceACatchUp() {
        let now = TestCalendar.date(2026, 12, 27, 18)
        let summary = WeeklySummary.make(reminders: [], logs: [], streaks: [], now: now, calendar: calendar)
        var cards = [PopupCard(occurrence: now, title: "Missed", body: "", category: .hydration)]
        XCTAssertTrue(cards.present(PopupCard(occurrence: now, title: "Week", body: "", category: .hydration, weekly: summary)))
        XCTAssertEqual(cards.map(\.title), ["Missed", "Week"])
    }
}
