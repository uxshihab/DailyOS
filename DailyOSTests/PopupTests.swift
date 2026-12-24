import XCTest
@testable import DailyOS

final class PopupTests: XCTestCase {
    private let start = Date(timeIntervalSince1970: 1_800_000_000)
    private let water = UUID(), walk = UUID()

    private func item(_ id: UUID, _ minutes: Double, snooze: Bool = false) -> PopupItem {
        let date = start.addingTimeInterval(minutes * 60)
        let key = snooze ? NotificationPlanner.snoozeIdentifier(for: id, occurrence: date)
                         : NotificationPlanner.identifier(for: id, occurrence: date)
        return PopupItem(identifier: key, reminderID: id, occurrence: date, fireDate: date)
    }

    private func card(_ id: UUID?, _ minutes: Double, preview: Bool = false) -> PopupCard {
        PopupCard(reminderID: id, occurrence: start.addingTimeInterval(minutes * 60), title: "", body: "",
                  category: .hydration, isPreview: preview)
    }

    func testTakesOnlyWhatIsDueInOrder() {
        var queue = PopupQueue()
        queue.replaceOccurrences(with: [item(walk, 10), item(water, 5), item(water, 65)])
        XCTAssertEqual(queue.nextFire, start.addingTimeInterval(300))
        XCTAssertTrue(queue.takeDue(now: start).isEmpty)
        XCTAssertEqual(queue.takeDue(now: start.addingTimeInterval(600)).map(\.reminderID), [water, walk])
        XCTAssertEqual(queue.pending.count, 1)
        XCTAssertTrue(queue.takeDue(now: start.addingTimeInterval(600)).isEmpty)
    }

    func testNextReminderLeavesOutSummaries() {
        var queue = PopupQueue()
        XCTAssertNil(queue.nextReminder)
        queue.add(PopupItem(identifier: "weekly.summary", reminderID: nil, occurrence: start, fireDate: start))
        XCTAssertNil(queue.nextReminder)
        queue.replaceOccurrences(with: [item(walk, 10), item(water, 5)])
        XCTAssertEqual(queue.nextReminder?.reminderID, water)
        XCTAssertEqual(queue.nextFire, start)
    }

    func testAfterSleepEachReminderAppearsOnceWithItsLatestTime() {
        var queue = PopupQueue()
        queue.replaceOccurrences(with: [item(water, 0), item(water, 20), item(walk, 30), item(water, 40)])
        let due = queue.takeDue(now: start.addingTimeInterval(3600))
        XCTAssertEqual(due.map(\.reminderID), [walk, water])
        XCTAssertEqual(due.last?.occurrence, start.addingTimeInterval(2400))
        XCTAssertNil(queue.nextFire)
    }

    func testReplanningKeepsSnoozesAndAnswersRemoveBoth() {
        var queue = PopupQueue()
        queue.add(item(water, 5, snooze: true))
        queue.replaceOccurrences(with: [item(water, 5), item(walk, 9)])
        queue.replaceOccurrences(with: [item(water, 5)])
        XCTAssertEqual(queue.pending.count, 2)
        queue.remove(reminderID: water, occurrence: start.addingTimeInterval(300))
        XCTAssertTrue(queue.pending.isEmpty)
    }

    func testDeletingAReminderRemovesItsPopups() {
        var queue = PopupQueue()
        queue.replaceOccurrences(with: [item(water, 5), item(walk, 9)])
        queue.add(item(water, 7, snooze: true))
        queue.removeAll(for: water)
        XCTAssertEqual(queue.pending.values.map(\.reminderID), [walk])
    }

    func testEachReminderHasOneCard() {
        var cards: [PopupCard] = []
        XCTAssertTrue(cards.present(card(water, 0)))
        XCTAssertTrue(cards.present(card(walk, 0)))
        XCTAssertFalse(cards.present(card(water, 0)), "the same time again is already on screen")
        XCTAssertTrue(cards.present(card(water, 20)), "a newer time takes its place")
        XCTAssertEqual(cards.map(\.reminderID), [water, walk])
        XCTAssertEqual(cards[0].occurrence, start.addingTimeInterval(1200))
    }

    func testPreviewsAndSummariesDoNotReplaceReminders() {
        var cards = [card(water, 0)]
        XCTAssertTrue(cards.present(card(nil, 0, preview: true)))
        XCTAssertTrue(cards.present(card(nil, 0)))
        XCTAssertEqual(cards.count, 3)
        XCTAssertTrue(cards.present(card(nil, 0)), "a new summary replaces the old one")
        XCTAssertEqual(cards.count, 3)
    }

    func testPopupsAreTheDefault() {
        let store = UserDefaults(suiteName: "PopupTests")!
        store.removePersistentDomain(forName: "PopupTests")
        XCTAssertEqual(Prefs.delivery(from: store), .popup)
        store.set("system", forKey: Prefs.reminderDelivery)
        XCTAssertEqual(Prefs.delivery(from: store), .system)
        store.set("unknown", forKey: Prefs.reminderDelivery)
        XCTAssertEqual(Prefs.delivery(from: store), .popup)
    }
}

final class PopupLayoutTests: XCTestCase {
    func testCornersTouchTheUsableScreen() {
        // Beside a second display, with a menu bar and Dock.
        let area = CGRect(x: 1440, y: 80, width: 1000, height: 700)
        let size = CGSize(width: 400, height: 200)
        XCTAssertEqual(PopupCorner.topRight.frame(for: size, in: area), CGRect(x: 2040, y: 580, width: 400, height: 200))
        XCTAssertEqual(PopupCorner.topLeft.frame(for: size, in: area), CGRect(x: 1440, y: 580, width: 400, height: 200))
        XCTAssertEqual(PopupCorner.bottomRight.frame(for: size, in: area), CGRect(x: 2040, y: 80, width: 400, height: 200))
        XCTAssertEqual(PopupCorner.bottomLeft.frame(for: size, in: area), CGRect(x: 1440, y: 80, width: 400, height: 200))
        // Never taller than the screen.
        XCTAssertEqual(PopupCorner.bottomLeft.frame(for: CGSize(width: 400, height: 9_999), in: area).height, 700)
    }

    func testUnknownLayoutFallsBack() {
        let store = UserDefaults(suiteName: "popup-layout-tests")!
        defer { store.removePersistentDomain(forName: "popup-layout-tests") }
        store.set("middle", forKey: Prefs.popupCorner)
        store.set("compact", forKey: Prefs.popupSize)
        XCTAssertEqual(Prefs.popupLayout(from: store), PopupLayout(corner: .topRight, size: .compact))
    }
}
