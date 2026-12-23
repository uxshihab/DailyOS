import XCTest
@testable import DailyOS

final class ReminderDraftTests: XCTestCase {
    private let calendar = TestCalendar.utc
    private let now = TestCalendar.date(2026, 12, 21, 12)

    private func draft(_ configure: (inout ReminderDraft) -> Void) -> ReminderDraft {
        var draft = ReminderDraft()
        draft.title = "Drink water"
        draft.schedule.startDate = calendar.startOfDay(for: now)
        configure(&draft)
        return draft
    }

    func testValidDraftHasNoIssues() {
        XCTAssertEqual(draft { _ in }.validate(now: now, calendar: calendar), [])
    }

    func testTitleRequiredAndTrimmed() {
        XCTAssertEqual(draft { $0.title = "   " }.validate(now: now, calendar: calendar), [.emptyTitle])
    }

    func testTitleLength() {
        let issues = draft { $0.title = String(repeating: "a", count: 81) }.validate(now: now, calendar: calendar)
        XCTAssertEqual(issues, [.titleTooLong])
    }

    func testCustomNeedsDays() {
        let issues = draft { $0.schedule.kind = .custom; $0.schedule.customWeekdays = [] }
            .validate(now: now, calendar: calendar)
        XCTAssertEqual(issues, [.noWeekdays])
    }

    func testIntervalWindowMustBeOrdered() {
        let issues = draft {
            $0.schedule.kind = .interval
            $0.schedule.windowStartMinutes = 600
            $0.schedule.windowEndMinutes = 540
        }.validate(now: now, calendar: calendar)
        XCTAssertEqual(issues, [.invalidWindow])
    }

    func testIntervalTooManyPerDay() {
        let issues = draft {
            $0.schedule.kind = .interval
            $0.schedule.intervalMinutes = 15
            $0.schedule.windowStartMinutes = 0
            $0.schedule.windowEndMinutes = 23 * 60
        }.validate(now: now, calendar: calendar)
        XCTAssertEqual(issues, [.tooManyPerDay])
    }

    func testOnceInPastFlaggedOnlyWhenChecking() {
        let past = draft { $0.schedule.kind = .once; $0.schedule.hour = 8 }
        XCTAssertEqual(past.validate(now: now, calendar: calendar), [.timeInPast])
        XCTAssertEqual(past.validate(now: now, checkPastDate: false, calendar: calendar), [])
    }

    func testApplyTemplateKeepsStartDay() {
        var value = draft { _ in }
        let template = ReminderCategory.sleep.templates[0]
        value.apply(template, calendar: calendar)
        XCTAssertEqual(value.title, template.title)
        XCTAssertEqual(value.category, .sleep)
        XCTAssertEqual(value.schedule.startDate, calendar.startOfDay(for: now))
    }

    func testEveryCategoryHasTemplates() {
        for category in ReminderCategory.allCases {
            XCTAssertFalse(category.templates.isEmpty, "\(category) has no templates")
            for template in category.templates {
                var value = ReminderDraft()
                value.apply(template, calendar: calendar)
                value.schedule.startDate = calendar.startOfDay(for: now)
                XCTAssertEqual(value.validate(now: now, calendar: calendar), [], template.title)
            }
        }
    }

    func testHabitDraftValidation() {
        var habit = HabitDraft()
        XCTAssertEqual(habit.validate(), [.emptyName])
        habit.name = "Read"
        habit.weekdays = []
        habit.targetCount = 0
        XCTAssertEqual(Set(habit.validate()), [.noDays, .invalidTarget])
    }
}
