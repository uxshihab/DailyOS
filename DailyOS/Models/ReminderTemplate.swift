import Foundation

/// A ready-made reminder a user can add in one click.
struct ReminderTemplate: Identifiable, Hashable {
    let category: ReminderCategory
    let title: String
    let notes: String
    let schedule: ReminderSchedule

    var id: String { category.rawValue + "." + title }

    static func at(_ category: ReminderCategory, _ title: String, _ notes: String,
                   hour: Int, minute: Int = 0, kind: RepeatKind = .daily) -> ReminderTemplate {
        ReminderTemplate(category: category, title: title, notes: notes,
                         schedule: ReminderSchedule(kind: kind, hour: hour, minute: minute))
    }

    static func every(_ category: ReminderCategory, _ title: String, _ notes: String,
                      minutes: Int, from: Int, until: Int, days: Set<Int> = Weekday.all) -> ReminderTemplate {
        ReminderTemplate(category: category, title: title, notes: notes,
                         schedule: ReminderSchedule(kind: .interval, customWeekdays: days, intervalMinutes: minutes,
                                                    windowStartMinutes: from * 60, windowEndMinutes: until * 60))
    }
}

extension ReminderCategory {
    var templates: [ReminderTemplate] {
        switch self {
        case .hydration:
            [.every(self, String(localized: "Drink a glass of water"), String(localized: "Small sips add up — aim for 8 glasses today."), minutes: 60, from: 9, until: 18),
             .at(self, String(localized: "Morning water"), String(localized: "Start the day with a full glass."), hour: 7, minute: 30),
             .at(self, String(localized: "Refill your bottle"), String(localized: "Top up your water bottle for the afternoon."), hour: 13)]
        case .eyeCare:
            [.every(self, String(localized: "20-20-20 eye break"), String(localized: "Look 20 feet away for 20 seconds."), minutes: 60, from: 9, until: 17, days: Weekday.workdays),
             .at(self, String(localized: "Blink and rest your eyes"), String(localized: "Close your eyes for a minute and relax."), hour: 15, kind: .weekdays)]
        case .physicalHealth:
            [.every(self, String(localized: "Stand up and stretch"), String(localized: "Roll your shoulders and stretch your back."), minutes: 90, from: 9, until: 18, days: Weekday.workdays),
             .at(self, String(localized: "Take a short walk"), String(localized: "A 10-minute walk after lunch."), hour: 12, minute: 45),
             .every(self, String(localized: "Posture check"), String(localized: "Feet flat, shoulders relaxed, screen at eye level."), minutes: 120, from: 10, until: 16, days: Weekday.workdays)]
        case .nutrition:
            [.at(self, String(localized: "Breakfast"), String(localized: "Something with protein to start the day."), hour: 8),
             .at(self, String(localized: "Lunch break"), String(localized: "Step away from your desk to eat."), hour: 12, minute: 30),
             .at(self, String(localized: "Healthy snack"), String(localized: "Fruit, nuts or yoghurt."), hour: 16),
             .at(self, String(localized: "Dinner"), String(localized: "A balanced evening meal."), hour: 19)]
        case .sleep:
            [.at(self, String(localized: "Wind down"), String(localized: "Dim the lights and put screens away."), hour: 22),
             .at(self, String(localized: "Lights out"), String(localized: "Time for bed to keep a steady rhythm."), hour: 22, minute: 45)]
        case .personalCare:
            [.at(self, String(localized: "Take vitamins"), String(localized: "With a glass of water."), hour: 8, minute: 30),
             .at(self, String(localized: "Evening skincare"), String(localized: "Cleanse and moisturise."), hour: 21, minute: 30),
             .at(self, String(localized: "Brush and floss"), String(localized: "Two minutes, then floss."), hour: 22, minute: 15)]
        case .productivity:
            [.at(self, String(localized: "Plan your day"), String(localized: "Pick the three things that matter most."), hour: 9, kind: .weekdays),
             .at(self, String(localized: "Deep focus block"), String(localized: "Silence notifications and work on one thing."), hour: 10, kind: .weekdays),
             .at(self, String(localized: "Review and wrap up"), String(localized: "Note what's done and what's next."), hour: 17, minute: 30, kind: .weekdays)]
        case .mentalWellness:
            [.at(self, String(localized: "Mindful breathing"), String(localized: "Five slow breaths: in for 4, out for 6."), hour: 14),
             .at(self, String(localized: "Step outside"), String(localized: "Get some daylight and fresh air."), hour: 11),
             .at(self, String(localized: "Gratitude journal"), String(localized: "Write down three good things from today."), hour: 21)]
        }
    }

    /// A gentle starter set used by "Add recommended reminders".
    static var recommendedTemplates: [ReminderTemplate] {
        [hydration.templates[0], eyeCare.templates[0], physicalHealth.templates[0],
         nutrition.templates[1], mentalWellness.templates[0], sleep.templates[0]]
    }
}
