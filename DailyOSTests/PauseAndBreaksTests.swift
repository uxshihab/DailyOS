import XCTest
@testable import DailyOS

final class PauseAndBreaksTests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }

    func testPauseEnds() {
        let now = Date(timeIntervalSince1970: 1_800_000_000) // 08:00 UTC
        XCTAssertEqual(PauseOption.halfHour.end(from: now), now.addingTimeInterval(1800))
        XCTAssertEqual(PauseOption.hour.end(from: now), now.addingTimeInterval(3600))
        let tomorrow = PauseOption.untilTomorrow.end(from: now, calendar: calendar)
        XCTAssertEqual(tomorrow, now.addingTimeInterval(16 * 3600))
        // Just before midnight it still means the coming midnight.
        XCTAssertEqual(PauseOption.untilTomorrow.end(from: tomorrow.addingTimeInterval(-60), calendar: calendar), tomorrow)
    }

    func testPopupsWaitForAGapInTypingButNotForever() {
        XCTAssertTrue(TypingPause.shouldWait(sinceLastKey: 0.5, overdueBy: 0))
        XCTAssertFalse(TypingPause.shouldWait(sinceLastKey: 3, overdueBy: 0))
        XCTAssertFalse(TypingPause.shouldWait(sinceLastKey: 0.5, overdueBy: 60))
    }

    func testReplanningKeepsAPopupThatIsWaiting() {
        let now = Date(timeIntervalSince1970: 1_800_000_000), id = UUID()
        func item(_ offset: TimeInterval) -> PopupItem {
            let date = now.addingTimeInterval(offset)
            return PopupItem(identifier: NotificationPlanner.identifier(for: id, occurrence: date), reminderID: id,
                             occurrence: date, fireDate: date)
        }
        var queue = PopupQueue()
        queue.replaceOccurrences(with: [item(-10), item(600)], now: now.addingTimeInterval(-60))
        queue.replaceOccurrences(with: [item(1200)], now: now)
        XCTAssertEqual(queue.pending.values.map(\.fireDate).sorted(), [now.addingTimeInterval(-10), now.addingTimeInterval(1200)])
        // Locking the Mac withdraws what's next, but not the one that was already due.
        queue.removeUpcoming(after: now)
        XCTAssertEqual(queue.pending.values.map(\.fireDate), [now.addingTimeInterval(-10)])
    }

    func testOnlyBreaksAreGuided() {
        XCTAssertEqual(BreakGuide.guide(for: .eyeCare, title: "20-20-20 eye break"), .eyes)
        XCTAssertEqual(BreakGuide.guide(for: .physicalHealth, title: "Stand up and stretch"), .movement)
        XCTAssertNil(BreakGuide.guide(for: .physicalHealth, title: "Take a short walk"))
        XCTAssertEqual(BreakGuide.guide(for: .mentalWellness, title: "Mindful breathing"), .breathing)
        XCTAssertNil(BreakGuide.guide(for: .mentalWellness, title: "Gratitude journal"))
        XCTAssertNil(BreakGuide.guide(for: .hydration, title: "Drink a glass of water"))
    }

    func testStepsShareTheTimeAndBreathingRepeats() {
        let eyes = BreakGuide.eyes
        XCTAssertEqual(eyes.step(at: 0, of: 20), eyes.steps[0])
        XCTAssertEqual(eyes.step(at: 10, of: 20), eyes.steps[1])
        XCTAssertEqual(eyes.step(at: 20, of: 20), eyes.steps[1])
        XCTAssertEqual(BreakGuide.breathing.step(at: 3.9, of: 50), "Breathe in")
        XCTAssertEqual(BreakGuide.breathing.step(at: 4, of: 50), "Breathe out")
        XCTAssertEqual(BreakGuide.breathing.step(at: 10, of: 50), "Breathe in")
        XCTAssertEqual(BreakGuide.breath(at: 0), 0, accuracy: 0.001)
        XCTAssertEqual(BreakGuide.breath(at: 4), 1, accuracy: 0.001)
        XCTAssertEqual(BreakGuide.breath(at: 10), 0, accuracy: 0.001)
    }

    func testCountdownText() {
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        let card = PopupCard(occurrence: start, title: "", body: "", category: .eyeCare)
        var session = BreakSession(card: card, guide: .eyes, start: start, duration: 20)
        XCTAssertEqual(session.remainingText(at: start), "0:20")
        XCTAssertEqual(session.remainingText(at: start.addingTimeInterval(19.5)), "0:01")
        XCTAssertEqual(session.remainingText(at: start.addingTimeInterval(25)), "0:00")
        session.duration = 120
        XCTAssertEqual(session.remainingText(at: start.addingTimeInterval(55)), "1:05")
    }
}
