import XCTest
@testable import DailyOS

final class WidgetSnapshotTests: XCTestCase {
    private let calendar = TestCalendar.utc
    private let water = UUID(), eyes = UUID(), lunch = UUID(), vitamins = UUID()

    private func at(_ hour: Int, _ minute: Int = 0, dayOffset: Int = 0) -> Date {
        TestCalendar.date(2026, 12, 21 + dayOffset, hour, minute)
    }

    private func item(_ id: UUID, _ title: String, _ category: ReminderCategory, _ date: Date,
                      _ status: WidgetSnapshot.Status = .open, snoozedUntil: Date? = nil) -> WidgetSnapshot.Item {
        WidgetSnapshot.Item(reminderID: id, occurrence: date, title: title, category: category,
                            status: status, snoozedUntil: snoozedUntil)
    }

    private func snapshot() -> WidgetSnapshot {
        WidgetSnapshot(generated: at(9), items: [
            item(water, "Water", .hydration, at(8), .done),
            item(eyes, "Eye break", .eyeCare, at(9)),
            item(water, "Water", .hydration, at(10)),
            item(lunch, "Lunch", .nutrition, at(12, 30)),
            item(vitamins, "Vitamins", .personalCare, at(11), .skipped),
            item(water, "Water", .hydration, at(8), dayOffset: 1),
        ], habits: [
            WidgetSnapshot.HabitItem(id: UUID(), name: "Water", symbolName: "drop.fill", colorRaw: "teal",
                                     count: 3, target: 8, unit: "glasses"),
        ], habitsDay: at(0), hasReminders: true)
    }

    private func item(_ id: UUID, _ title: String, _ category: ReminderCategory, _ date: Date,
                      dayOffset: Int) -> WidgetSnapshot.Item {
        item(id, title, category, date.addingTimeInterval(Double(dayOffset) * 86_400))
    }

    func testDayFocusIsEarliestOverdueThenNextDue() {
        let day = snapshot().day(at: at(9, 30), calendar: calendar)
        XCTAssertEqual(day.items.count, 5, "Tomorrow's item is left out")
        XCTAssertEqual(day.total, 4, "Skipped reminders don't count")
        XCTAssertEqual(day.completed, 1)
        XCTAssertEqual(day.overdue, 1)
        XCTAssertEqual(day.focus?.title, "Eye break")
        XCTAssertEqual(day.later.map(\.title), ["Water", "Lunch"])
        XCTAssertEqual(day.progress, 0.25)
        XCTAssertFalse(day.isAllDone)
    }

    func testSnoozedItemIsDueAtSnoozeEnd() {
        var snap = snapshot()
        snap.items[1].snoozedUntil = at(10, 15)
        let day = snap.day(at: at(9, 30), calendar: calendar)
        XCTAssertEqual(day.overdue, 0)
        XCTAssertEqual(day.focus?.occurrence, at(10))
        XCTAssertEqual(day.later.first?.title, "Eye break")
    }

    func testOnlyRemindersWhoseTimeHasComeCanBeAnswered() {
        let items = snapshot().items
        XCTAssertNil(WidgetSnapshot.actionable(items, at: at(8, 30)), "9:00 is still ahead")
        XCTAssertFalse(items[1].canAct(at: at(8, 59)))
        XCTAssertTrue(items[1].canAct(at: at(9)))
        XCTAssertEqual(WidgetSnapshot.actionable(items, at: at(10, 30))?.title, "Eye break", "The earliest first")
        // Snoozed after it was due: it can still be marked done early.
        var snoozed = items[1]
        snoozed.snoozedUntil = at(9, 40)
        XCTAssertEqual(WidgetSnapshot.actionable([items[2], snoozed], at: at(9, 30)), snoozed)
    }

    func testTomorrowAndAllDone() {
        let tomorrow = snapshot().day(at: at(7, dayOffset: 1), calendar: calendar)
        XCTAssertEqual(tomorrow.total, 1)
        XCTAssertEqual(tomorrow.focus?.title, "Water")

        var snap = snapshot()
        for index in snap.items.indices where snap.items[index].status == .open { snap.items[index].status = .done }
        let day = snap.day(at: at(13), calendar: calendar)
        XCTAssertTrue(day.isAllDone)
        XCTAssertNil(day.focus)
    }

    func testHabitsResetOnANewDay() {
        let snap = snapshot()
        XCTAssertEqual(snap.habits(at: at(15), calendar: calendar).first?.count, 3)
        XCTAssertEqual(snap.habits(at: at(8, dayOffset: 1), calendar: calendar).first?.count, 0)
        XCTAssertEqual(snap.habits.first?.color, .teal)
        XCTAssertEqual(snap.habits.first?.ratio, 3.0 / 8.0)
    }

    func testTimelineDatesCoverDueTimesAndMidnights() {
        let dates = snapshot().timelineDates(from: at(9, 30), calendar: calendar)
        XCTAssertEqual(dates.first, at(9, 30))
        XCTAssertEqual(Array(dates.dropFirst()), [at(10), at(12, 30), at(0, dayOffset: 1), at(8, dayOffset: 1), at(0, dayOffset: 2)])
    }

    func testOptimisticUpdates() {
        var snap = snapshot()
        snap.markDone(reminderID: water, occurrence: at(10).addingTimeInterval(20))
        XCTAssertEqual(snap.items[2].status, .done, "Matches the occurrence to the minute")
        snap.logHabit(snap.habits[0].id, on: at(16), calendar: calendar)
        XCTAssertEqual(snap.habits[0].count, 4)
        snap.logHabit(snap.habits[0].id, on: at(16, dayOffset: 1), calendar: calendar)
        XCTAssertEqual(snap.habits[0].count, 4, "A stale snapshot isn't changed for another day")
    }

    func testCodableRoundTripAndVersion() throws {
        let snap = snapshot()
        let data = try snap.encoded()
        XCTAssertEqual(WidgetSnapshot.decode(data), snap)
        var old = snap
        old.version = 0
        XCTAssertNil(WidgetSnapshot.decode(try old.encoded()))

        let action = WidgetAction.complete(reminderID: water, occurrence: at(10))
        let encoded = try JSONEncoder().encode(action)
        XCTAssertEqual(try JSONDecoder().decode(WidgetAction.self, from: encoded), action)
    }

    func testSummaryText() {
        let time: (Date) -> String = { date in
            let parts = TestCalendar.utc.dateComponents([.hour, .minute], from: date)
            return String(format: "%d:%02d", parts.hour ?? 0, parts.minute ?? 0)
        }
        let snap = snapshot()
        XCTAssertEqual(WidgetSnapshot.summary(of: snap.day(at: at(9, 30), calendar: calendar), now: at(9, 30), timeFormatter: time),
                       "Eye break is overdue. 1 of 4 done today.")
        XCTAssertEqual(WidgetSnapshot.summary(of: snap.day(at: at(8, 30), calendar: calendar), now: at(8, 30), timeFormatter: time),
                       "Next: Eye break at 9:00. 1 of 4 done today.")
        let empty = WidgetSnapshot(generated: at(9), items: [], habits: [], habitsDay: at(0), hasReminders: true)
        XCTAssertEqual(WidgetSnapshot.summary(of: empty.day(at: at(9), calendar: calendar), now: at(9), timeFormatter: time),
                       "Nothing is scheduled for today.")
    }

    func testGallerySampleIsSixItemsAndFourHabits() {
        let sample = WidgetSnapshot.gallerySample(now: at(11), calendar: calendar)
        XCTAssertEqual(sample.day(at: at(11), calendar: calendar).total, 6)
        XCTAssertEqual(sample.habits.count, 4)
    }
}

final class AppGroupAndDeepLinkTests: XCTestCase {
    func testTeamPrefixedGroups() {
        XCTAssertTrue(AppGroup.isTeamPrefixed("ABCDE12345.com.dailyos.DailyOS"))
        XCTAssertFalse(AppGroup.isTeamPrefixed("com.dailyos.DailyOS"), "Ad-hoc builds have no team prefix")
        XCTAssertFalse(AppGroup.isTeamPrefixed("group.com.dailyos.DailyOS"))
        XCTAssertFalse(AppGroup.isTeamPrefixed("abcde12345.com.dailyos.DailyOS"))
        XCTAssertFalse(AppGroup.isTeamPrefixed("ABCDE12345.com.example.Other"))
    }

    func testDeepLinks() {
        XCTAssertEqual(DeepLink(url: URL(string: "dayglim://habits")!), .habits)
        // From when the app was called DailyOS.
        XCTAssertEqual(DeepLink(url: URL(string: "dailyos://habits")!), .habits)
        XCTAssertEqual(DeepLink(url: URL(string: "DailyOS://Today")!), .today)
        XCTAssertEqual(DeepLink(url: URL(string: "dailyos:///insights")!), .insights)
        XCTAssertEqual(DeepLink(url: URL(string: "dailyos://new-reminder")!), .newReminder)
        XCTAssertNil(DeepLink(url: URL(string: "dailyos://nowhere")!))
        XCTAssertNil(DeepLink(url: URL(string: "https://habits")!))
        for link in DeepLink.allCases { XCTAssertEqual(DeepLink(url: link.url), link) }
    }
}
