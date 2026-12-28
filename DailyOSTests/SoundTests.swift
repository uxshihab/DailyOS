import XCTest
@testable import DailyOS

final class SoundTests: XCTestCase {
    /// Version 1.3.0 had a sound of water drops, which reminders, settings and backups can still name.
    @MainActor
    func testTheWaterDropsOfAnOlderVersionBecomeBottle() throws {
        XCTAssertNil(ReminderSound(rawValue: "drops"))
        XCTAssertEqual(ReminderSound.saved("drops"), .bottle)
        XCTAssertEqual(ReminderSound.saved("tink"), .tink)
        XCTAssertNil(ReminderSound.saved("something new"))
        XCTAssertNil(ReminderSound.saved(nil))
        XCTAssertNotNil(SoundService.shared.load(.bottle), "It comes with macOS")
        let old = Reminder(draft: ReminderDraft(category: .hydration, sound: .glass))
        old.soundRaw = "drops"
        XCTAssertEqual(old.sound, .bottle)
        XCTAssertEqual(old.draft.sound, .bottle)

        let store = try XCTUnwrap(UserDefaults(suiteName: "sound-tests"))
        defer { store.removePersistentDomain(forName: "sound-tests") }
        store.set("drops", forKey: Prefs.defaultSound)
        Prefs.register(in: store)
        XCTAssertEqual(store.string(forKey: Prefs.defaultSound), "bottle")
        XCTAssertEqual(Prefs.apply([Prefs.defaultSound: .string("drops")], to: store), 1)
        XCTAssertEqual(store.string(forKey: Prefs.defaultSound), "bottle")
    }

    func testOnlyWaterHasItsOwnSound() {
        XCTAssertEqual(ReminderDraft(category: .hydration, sound: .ping).sound, .bottle)
        XCTAssertEqual(ReminderDraft(category: .eyeCare, sound: .ping).sound, .ping)
        XCTAssertEqual(ReminderDraft(category: .hydration, sound: .none).sound, .none, "Someone who chose no sound")
    }

    func testTheSoundGoesAlongWithTheFriend() {
        var draft = ReminderDraft(category: .hydration, sound: .ping)
        draft.category = .sleep
        XCTAssertEqual(draft.sound, .ping)
        draft.category = .hydration
        XCTAssertEqual(draft.sound, .bottle)
        draft.sound = .hero
        draft.category = .eyeCare
        XCTAssertEqual(draft.sound, .hero, "One you picked stays")
        for template in ReminderCategory.recommendedTemplates {
            var starter = ReminderDraft(category: .hydration, sound: .tink)
            starter.apply(template)
            XCTAssertEqual(starter.sound, template.category == .hydration ? .bottle : .tink)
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
