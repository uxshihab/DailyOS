import SwiftUI
import XCTest
@testable import DailyOS

@MainActor
final class FriendTests: XCTestCase {
    private let calendar = TestCalendar.utc
    private let now = TestCalendar.date(2026, 12, 21, 12, 0)
    /// Reminders need a store to belong to.
    private let container = Persistence.makeContainer(inMemory: true).container

    private func reminder(_ category: ReminderCategory, _ schedule: ReminderSchedule) -> Reminder {
        var draft = ReminderDraft()
        draft.title = "Test"
        draft.category = category
        draft.schedule = schedule
        draft.schedule.startDate = TestCalendar.date(2026, 12, 1)
        let made = Reminder(draft: draft)
        container.mainContext.insert(made)
        return made
    }

    private func hourly() -> Reminder {
        reminder(.hydration, ReminderSchedule(kind: .interval, intervalMinutes: 60, windowStartMinutes: 9 * 60, windowEndMinutes: 18 * 60))
    }

    func testEveryCategoryHasItsFriend() {
        XCTAssertEqual(ReminderCategory.allCases.map { Friend($0) }, [.water, .eyes, .stretch, .meals, .sleep, .other, .other, .calm])
        for friend in Friend.allCases {
            XCTAssertEqual(Friend(friend.category), friend)
            XCTAssertEqual(Friend(name: friend.name), friend)
            XCTAssertFalse(friend.ideas.isEmpty)
        }
        XCTAssertEqual(Set(ReminderCategory.recommendedTemplates.map { Friend($0.category) }), Set(Friend.allCases).subtracting([.other]))
    }

    func testTheSeventhJoinsWhenItHasSomethingToBring() {
        XCTAssertEqual(FriendDay.all(reminders: [hourly()], today: [], off: []).count, 6)
        XCTAssertEqual(FriendDay.all(reminders: [reminder(.productivity, ReminderSchedule())], today: [], off: []).count, 7)
    }

    func testADayKnowsWhatCameAndWhatIsNext() {
        let water = hourly()
        let today = OccurrenceBuilder.occurrences(on: now, reminders: [water], logs: [], calendar: calendar)
        let day = FriendDay.all(reminders: [water], today: today, off: [])[0]
        XCTAssertEqual(day.came(by: now, quietHours: .disabled), 4)
        XCTAssertEqual(day.next(after: now, quietHours: .disabled)?.dueDate, TestCalendar.date(2026, 12, 21, 13))
        XCTAssertEqual(day.next(after: TestCalendar.date(2026, 12, 21, 14), quietHours: .disabled)?.dueDate, TestCalendar.date(2026, 12, 21, 15), "After a pause")
        XCTAssertNil(FriendDay.all(reminders: [water], today: today, off: [.water])[0].next(after: now, quietHours: .disabled))
        XCTAssertEqual(day.summary, "Every hour")
    }

    func testADayOffLastsOneDay() {
        let tomorrow = TestCalendar.date(2026, 12, 22, 8)
        let note = DayNote.write(off: [.sleep, .water], on: now, calendar: calendar)
        XCTAssertEqual(note, "2026-12-21|water,sleep")
        XCTAssertEqual(DayNote.off(note, on: now, calendar: calendar), [.water, .sleep])
        XCTAssertTrue(DayNote.off(note, on: tomorrow, calendar: calendar).isEmpty)
        XCTAssertTrue(DayNote.off("", on: now, calendar: calendar).isEmpty)
        let breaks = DayNote.write("3", on: now, calendar: calendar)
        XCTAssertEqual(DayNote.breaks(breaks, on: now, calendar: calendar), 3)
        XCTAssertEqual(DayNote.breaks(breaks, on: tomorrow, calendar: calendar), 0)
    }

    func testNothingIsPlannedOnADayOff() {
        let water = hourly()
        let planner = NotificationPlanner(calendar: calendar)
        let plan = planner.plan(reminders: [water.snapshot], handledKeys: [], quietHours: .disabled, now: now) { _, date in
            self.calendar.isDate(date, inSameDayAs: self.now)
        }
        XCTAssertEqual(plan.first?.date, TestCalendar.date(2026, 12, 22, 9))
    }

    func testCardsLeaveUnlessTheyWait() {
        var card = PopupCard(occurrence: now, title: "", body: "", category: .hydration)
        XCTAssertTrue(card.leavesByItself)
        card.waitsForAnswer = true
        XCTAssertFalse(card.leavesByItself)
        XCTAssertEqual(CardStay.seconds(5), 5)
        XCTAssertEqual(CardStay.seconds(0), 2)
    }

    /// Without a display server to click in, time is passed by hand.
    func testCardsDueTogetherComeOneByOne() {
        let center = ReminderPopupCenter { _ in AnyView(EmptyView()) }
        var sounds: [String] = []
        center.onShow = { sounds.append($0.title) }
        let seconds = CardStay.seconds(UserDefaults.standard.integer(forKey: Prefs.cardSeconds))
        func named(_ title: String, waits: Bool = false) -> PopupCard {
            PopupCard(reminderID: UUID(), occurrence: now, title: title, body: "", category: .hydration, waitsForAnswer: waits)
        }
        for title in ["First", "Second"] { center.present(named(title)) }
        center.present(named("Medicine", waits: true))
        XCTAssertEqual(center.cards.count, 3)
        XCTAssertEqual(center.shown?.title, "First")
        center.pass(seconds * 0.5)
        XCTAssertEqual(center.shown.flatMap { center.dots[$0.id] }, 3)
        center.pass(seconds)
        XCTAssertNil(center.shown, "a moment between two cards")
        center.pass(0.1)
        XCTAssertNil(center.shown)
        center.pass(ReminderPopupCenter.pauseBetween)
        XCTAssertEqual(center.shown?.title, "Second")
        center.pass(seconds * 2)
        center.pass(1)
        XCTAssertEqual(center.shown?.title, "Medicine")
        center.pass(seconds * 20)
        XCTAssertEqual(center.shown?.title, "Medicine", "it waits for its answer")

        // It lets another one go first, and comes back without a second sound.
        center.present(named("Third"))
        center.pass(0.1)
        XCTAssertNil(center.shown)
        center.pass(1)
        XCTAssertEqual(center.shown?.title, "Third")
        center.pass(seconds * 2)
        center.pass(1)
        XCTAssertEqual(center.shown?.title, "Medicine")
        XCTAssertEqual(sounds, ["First", "Second", "Medicine", "Third"])
        center.dismissAll()
        XCTAssertNil(center.shown)
        XCTAssertTrue(center.cards.isEmpty)
    }

    func testAnOlderBackupDoesNotKnowAboutWaiting() throws {
        let record = ReminderRecord(uuid: UUID(), title: "Medicine", notes: "", category: "personalCare", repeatKind: "daily", startDate: now, hour: 8, minute: 0,
                                    weekdays: [1, 2, 3, 4, 5, 6, 7], intervalMinutes: 60, windowStartMinutes: 540, windowEndMinutes: 1080, isEnabled: true,
                                    snoozeMinutes: 10, sound: "glass", animation: "gentle", createdAt: now, updatedAt: now)
        let data = try JSONEncoder().encode(record)
        XCTAssertFalse(String(decoding: data, as: UTF8.self).contains("waitsForAnswer"))
        XCTAssertNil(try JSONDecoder().decode(ReminderRecord.self, from: data).waitsForAnswer)
    }

    func testTheMenuBarLabelIsShort() {
        XCTAssertEqual(Formatters.short(from: now, to: now.addingTimeInterval(21 * 60)), "21m")
        XCTAssertEqual(Formatters.short(from: now, to: now.addingTimeInterval(75 * 60)), "1h")
        XCTAssertEqual(Formatters.until(now.addingTimeInterval(60), from: now), "1 minute")
        XCTAssertEqual(Formatters.until(now.addingTimeInterval(75 * 60), from: now), "1 hr 15 min")
    }
}
