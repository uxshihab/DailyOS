import XCTest
@testable import DailyOS

final class SoundTests: XCTestCase {
    func testTheWaterDropsAreInTheApp() throws {
        let sound = try XCTUnwrap(SoundService.shared.load(.drops))
        XCTAssertEqual(sound.duration, 1.5, accuracy: 0.05)
        XCTAssertNotNil(SoundService.shared.notificationSound(for: .drops))
        XCTAssertEqual(ReminderSound(rawValue: "drops"), .drops)
    }

    func testOnlyWaterHasItsOwnSound() {
        XCTAssertEqual(ReminderDraft(category: .hydration, sound: .ping).sound, .drops)
        XCTAssertEqual(ReminderDraft(category: .eyeCare, sound: .ping).sound, .ping)
        XCTAssertEqual(ReminderDraft(category: .hydration, sound: .none).sound, .none, "Someone who chose no sound")
    }

    func testTheSoundGoesAlongWithTheFriend() {
        var draft = ReminderDraft(category: .hydration, sound: .ping)
        draft.category = .sleep
        XCTAssertEqual(draft.sound, .ping)
        draft.category = .hydration
        XCTAssertEqual(draft.sound, .drops)
        draft.sound = .hero
        draft.category = .eyeCare
        XCTAssertEqual(draft.sound, .hero, "One you picked stays")
        for template in ReminderCategory.recommendedTemplates {
            var starter = ReminderDraft(category: .hydration, sound: .tink)
            starter.apply(template)
            XCTAssertEqual(starter.sound, template.category == .hydration ? .drops : .tink)
        }
    }

    @MainActor
    func testRemindersYouAlreadyHaveKeepTheirSound() {
        var draft = ReminderDraft(category: .hydration, sound: .glass)
        draft.title = "Water"
        draft.sound = .glass
        XCTAssertEqual(Reminder(draft: draft).draft.sound, .glass)
    }
}
