import XCTest
@testable import DailyOS

final class AppLanguageTests: XCTestCase {
    private var store: UserDefaults!
    private let suite = "AppLanguageTests"

    override func setUp() {
        store = UserDefaults(suiteName: suite)
        store.removePersistentDomain(forName: suite)
    }

    override func tearDown() {
        store.removePersistentDomain(forName: suite)
    }

    func testFollowsTheMacUntilChosen() {
        XCTAssertEqual(AppLanguage.saved(in: store), .system)
    }

    func testChoosingALanguageTellsMacOS() {
        AppLanguage.bangla.save(in: store)
        XCTAssertEqual(AppLanguage.saved(in: store), .bangla)
        XCTAssertEqual(store.persistentDomain(forName: suite)?["AppleLanguages"] as? [String], ["bn"])
        let locale = Locale(identifier: store.persistentDomain(forName: suite)?["AppleLocale"] as? String ?? "")
        XCTAssertEqual(27.formatted(.number.locale(locale)), "২৭")
    }

    func testGoingBackToTheMacsLanguageRemovesTheOverride() {
        AppLanguage.bangla.save(in: store)
        AppLanguage.system.save(in: store)
        XCTAssertEqual(AppLanguage.saved(in: store), .system)
        XCTAssertNil(store.persistentDomain(forName: suite)?["AppleLanguages"])
        XCTAssertNil(store.persistentDomain(forName: suite)?["AppleLocale"])
    }

    func testUnknownSavedLanguageFallsBack() {
        store.set("xx", forKey: Prefs.language)
        XCTAssertEqual(AppLanguage.saved(in: store), .system)
    }

    func testBanglaTitlesKeepTheirBreaks() {
        XCTAssertNil(BreakGuide.guide(for: .physicalHealth, title: "একটু হাঁটুন"))
        XCTAssertEqual(BreakGuide.guide(for: .physicalHealth, title: "উঠে দাঁড়ান"), .movement)
        XCTAssertEqual(BreakGuide.guide(for: .mentalWellness, title: "গভীর শ্বাস"), .breathing)
    }

    func testTemplatesAreRecognisedInEitherLanguage() {
        let translations = Translations(tables: [["Lunch": "দুপুরের খাবার", "Lunch break": "দুপুরের খাবার", "Dinner": "রাতের খাবার"]])
        XCTAssertFalse(translations.identities(of: "lunch break").isDisjoint(with: translations.identities(of: "দুপুরের খাবার")))
        XCTAssertTrue(translations.identities(of: "Dinner").isDisjoint(with: translations.identities(of: "দুপুরের খাবার")))
        XCTAssertEqual(translations.identities(of: "My own reminder"), ["my own reminder"])
    }

    func testSpreadsheetsKeepOneCategoryName() {
        XCTAssertEqual(ReminderCategory.allCases.map(\.exportName), ReminderCategory.allCases.map(\.title))
    }
}
