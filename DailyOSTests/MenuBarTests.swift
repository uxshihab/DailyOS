import XCTest
@testable import DailyOS

final class MenuBarStatusTests: XCTestCase {
    private let calendar = TestCalendar.utc
    private let now = TestCalendar.date(2026, 12, 21, 12, 0)

    private func state(_ hour: Int, _ minute: Int = 0, done: Bool = false, skipped: Bool = false,
                       snoozedUntil: Date? = nil) -> OccurrenceState {
        OccurrenceState(date: TestCalendar.date(2026, 12, 21, hour, minute), isDone: done,
                        isResolved: done || skipped, snoozedUntil: snoozedUntil)
    }

    func testCountsAndProgress() {
        let status = MenuBarStatus(states: [state(8, done: true), state(9, skipped: true), state(11), state(15)], now: now)
        XCTAssertEqual(status.total, 4)
        XCTAssertEqual(status.completed, 1)
        XCTAssertEqual(status.remaining, 2)
        XCTAssertEqual(status.overdue, 1)
        XCTAssertEqual(status.nextDue, TestCalendar.date(2026, 12, 21, 15))
        XCTAssertEqual(status.progress, 0.25, accuracy: 0.0001)
        XCTAssertFalse(status.isAllDone)
    }

    func testSnoozedOccurrenceIsDueAtSnoozeEnd() {
        let later = TestCalendar.date(2026, 12, 21, 12, 10)
        let status = MenuBarStatus(states: [state(11, snoozedUntil: later), state(16)], now: now)
        XCTAssertEqual(status.overdue, 0)
        XCTAssertEqual(status.nextDue, later)

        let expired = MenuBarStatus(states: [state(11, snoozedUntil: TestCalendar.date(2026, 12, 21, 11, 30))], now: now)
        XCTAssertEqual(expired.overdue, 1)
        XCTAssertNil(expired.nextDue)
    }

    func testLabels() {
        let busy = MenuBarStatus(states: [state(8, done: true), state(11), state(15)], now: now)
        XCTAssertNil(busy.label(style: .iconOnly, calendar: calendar))
        XCTAssertEqual(busy.label(style: .nextReminder, calendar: calendar), "1 due")
        XCTAssertEqual(busy.label(style: .progress, calendar: calendar), "1/3")
        XCTAssertEqual(busy.label(style: .remaining, calendar: calendar), "2 left")

        let upcoming = MenuBarStatus(states: [state(15)], now: now)
        XCTAssertEqual(upcoming.label(style: .nextReminder, calendar: calendar),
                       Formatters.time(TestCalendar.date(2026, 12, 21, 15), calendar: calendar))
    }

    func testAllDoneAndEmpty() {
        let done = MenuBarStatus(states: [state(8, done: true), state(9, skipped: true)], now: now)
        XCTAssertTrue(done.isAllDone)
        XCTAssertNil(done.nextDue)
        XCTAssertNil(done.label(style: .nextReminder, calendar: calendar))
        XCTAssertEqual(done.label(style: .remaining, calendar: calendar), "Done")

        let empty = MenuBarStatus(states: [], now: now)
        XCTAssertEqual(empty, .empty)
        XCTAssertFalse(empty.isAllDone)
        XCTAssertEqual(empty.progress, 0)
        XCTAssertNil(empty.label(style: .progress, calendar: calendar))
        XCTAssertNil(empty.label(style: .remaining, calendar: calendar))
        XCTAssertEqual(empty.accessibilityDescription(calendar: calendar), "DailyOS, nothing scheduled today")
    }

    func testAccessibilityDescription() {
        let status = MenuBarStatus(states: [state(8, done: true), state(11), state(15)], now: now)
        let text = status.accessibilityDescription(calendar: calendar)
        XCTAssertTrue(text.hasPrefix("DailyOS, 1 of 3 done, 1 overdue, next at "), text)
    }
}

final class KeyComboTests: XCTestCase {
    func testDisplayStringUsesStandardModifierOrder() {
        let all = KeyCombo(keyCode: 2, modifiers: KeyCombo.command | KeyCombo.shift | KeyCombo.option | KeyCombo.control, key: "D")
        XCTAssertEqual(all.displayString, "⌃⌥⇧⌘D")
        XCTAssertEqual(KeyCombo.standard.displayString, "⌃⌥D")
    }

    func testValidityRequiresANonShiftModifier() {
        XCTAssertTrue(KeyCombo.standard.isValid)
        XCTAssertFalse(KeyCombo(keyCode: 2, modifiers: 0, key: "D").isValid)
        XCTAssertFalse(KeyCombo(keyCode: 2, modifiers: KeyCombo.shift, key: "D").isValid)
        XCTAssertTrue(KeyCombo(keyCode: 49, modifiers: KeyCombo.shift | KeyCombo.command, key: "Space").isValid)
        XCTAssertFalse(KeyCombo(keyCode: 2, modifiers: KeyCombo.command, key: "").isValid)
    }

    func testStorageRoundTrip() {
        let combo = KeyCombo(keyCode: 49, modifiers: KeyCombo.control | KeyCombo.option, key: "Space")
        XCTAssertEqual(KeyCombo(storageValue: combo.storageValue), combo)
        XCTAssertNil(KeyCombo(storageValue: ""))
        XCTAssertNil(KeyCombo(storageValue: "not json"))
    }

    func testPrefsShortcutHonoursToggle() {
        let store = UserDefaults(suiteName: "KeyComboTests-\(UUID().uuidString)")!
        Prefs.register(in: store)
        XCTAssertEqual(Prefs.shortcut(from: store), KeyCombo.standard)
        store.set(false, forKey: Prefs.globalShortcutEnabled)
        XCTAssertNil(Prefs.shortcut(from: store))
        store.set(true, forKey: Prefs.globalShortcutEnabled)
        store.set(KeyCombo(keyCode: 2, modifiers: KeyCombo.shift, key: "D").storageValue, forKey: Prefs.globalShortcut)
        XCTAssertNil(Prefs.shortcut(from: store), "An invalid saved shortcut must not be registered")
    }

    func testKeyNames() {
        XCTAssertEqual(KeyCombo.keyName(forKeyCode: 49), "Space")
        XCTAssertEqual(KeyCombo.keyName(forKeyCode: 122), "F1")
        XCTAssertNil(KeyCombo.keyName(forKeyCode: 2))
    }
}
