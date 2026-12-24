import XCTest
@testable import DailyOS

final class MenuBarStatusTests: XCTestCase {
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
        XCTAssertEqual(status.nextDue, TestCalendar.date(2026, 12, 21, 15))
        XCTAssertEqual(status.progress, 0.25, accuracy: 0.0001)
        XCTAssertFalse(status.isAllDone)
    }

    func testSnoozedOccurrenceIsDueAtSnoozeEnd() {
        let later = TestCalendar.date(2026, 12, 21, 12, 10)
        let status = MenuBarStatus(states: [state(11, snoozedUntil: later), state(16)], now: now)
        XCTAssertEqual(status.nextDue, later)
        XCTAssertEqual(status.label(style: .nextReminder, now: now), "in 10 min")

        let expired = MenuBarStatus(states: [state(11, snoozedUntil: TestCalendar.date(2026, 12, 21, 11, 30))], now: now)
        XCTAssertNil(expired.nextDue)
    }

    func testLabels() {
        let busy = MenuBarStatus(states: [state(8, done: true), state(11), state(15)], now: now)
        XCTAssertNil(busy.label(style: .iconOnly, now: now))
        XCTAssertEqual(busy.label(style: .nextReminder, now: now), "in 3 hr", "A missed one doesn't get in the way")
        XCTAssertEqual(busy.label(style: .progress, now: now), "1/3")
        XCTAssertEqual(busy.label(style: .remaining, now: now), "2 left")

        let missed = MenuBarStatus(states: [state(10), state(11)], now: now)
        XCTAssertNil(missed.label(style: .nextReminder, now: now), "Nothing more to come today")
        XCTAssertFalse(missed.isAllDone)
    }

    func testCountsDownToTheNextOneThatPopsUp() {
        var quiet = state(13)
        quiet.isSilenced = true
        let status = MenuBarStatus(states: [quiet, state(15)], now: now)
        XCTAssertEqual(status.label(style: .nextReminder, now: now), "in 3 hr", "13:00 is in quiet hours")
        XCTAssertEqual(status.remaining, 2, "It's still on the list")
    }

    func testCountdownFollowsTheClock() {
        let due = TestCalendar.date(2026, 12, 21, 12, 12)
        func text(_ minute: Int, _ second: Double) -> String {
            Formatters.countdown(from: TestCalendar.date(2026, 12, 21, 12, minute).addingTimeInterval(second), to: due)
        }
        XCTAssertEqual(text(0, 0), "in 12 min")
        XCTAssertEqual(text(0, 1), "in 12 min")
        XCTAssertEqual(text(0, 59), "in 12 min", "The same all through 12:00")
        XCTAssertEqual(text(1, 0), "in 11 min")
        XCTAssertEqual(text(11, 59), "in 1 min", "Never 0 while it's still to come")
        XCTAssertEqual(Formatters.countdown(from: now, to: TestCalendar.date(2026, 12, 21, 13, 5)), "in 1 hr 5 min")
    }

    func testAllDoneAndEmpty() {
        let done = MenuBarStatus(states: [state(8, done: true), state(9, skipped: true)], now: now)
        XCTAssertTrue(done.isAllDone)
        XCTAssertNil(done.nextDue)
        XCTAssertNil(done.label(style: .nextReminder, now: now))
        XCTAssertEqual(done.label(style: .remaining, now: now), "Done")

        let empty = MenuBarStatus(states: [], now: now)
        XCTAssertEqual(empty, .empty)
        XCTAssertFalse(empty.isAllDone)
        XCTAssertEqual(empty.progress, 0)
        XCTAssertNil(empty.label(style: .progress, now: now))
        XCTAssertNil(empty.label(style: .remaining, now: now))
        XCTAssertEqual(empty.accessibilityDescription(now: now), "DailyOS, nothing scheduled today")
    }

    func testAccessibilityDescription() {
        let status = MenuBarStatus(states: [state(8, done: true), state(11), state(15)], now: now)
        XCTAssertEqual(status.accessibilityDescription(now: now), "DailyOS, 1 of 3 done, next one in 3 hr")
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
