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
            [.every(self, "Drink a glass of water", "Small sips add up — aim for 8 glasses today.", minutes: 60, from: 9, until: 18),
             .at(self, "Morning water", "Start the day with a full glass.", hour: 7, minute: 30),
             .at(self, "Refill your bottle", "Top up your water bottle for the afternoon.", hour: 13)]
        case .eyeCare:
            [.every(self, "20-20-20 eye break", "Look 20 feet away for 20 seconds.", minutes: 60, from: 9, until: 17, days: Weekday.workdays),
             .at(self, "Blink and rest your eyes", "Close your eyes for a minute and relax.", hour: 15, kind: .weekdays)]
        case .physicalHealth:
            [.every(self, "Stand up and stretch", "Roll your shoulders and stretch your back.", minutes: 90, from: 9, until: 18, days: Weekday.workdays),
             .at(self, "Take a short walk", "A 10-minute walk after lunch.", hour: 12, minute: 45),
             .every(self, "Posture check", "Feet flat, shoulders relaxed, screen at eye level.", minutes: 120, from: 10, until: 16, days: Weekday.workdays)]
        case .nutrition:
            [.at(self, "Breakfast", "Something with protein to start the day.", hour: 8),
             .at(self, "Lunch break", "Step away from your desk to eat.", hour: 12, minute: 30),
             .at(self, "Healthy snack", "Fruit, nuts or yoghurt.", hour: 16),
             .at(self, "Dinner", "A balanced evening meal.", hour: 19)]
        case .sleep:
            [.at(self, "Wind down", "Dim the lights and put screens away.", hour: 22),
             .at(self, "Lights out", "Time for bed to keep a steady rhythm.", hour: 22, minute: 45)]
        case .personalCare:
            [.at(self, "Take vitamins", "With a glass of water.", hour: 8, minute: 30),
             .at(self, "Evening skincare", "Cleanse and moisturise.", hour: 21, minute: 30),
             .at(self, "Brush and floss", "Two minutes, then floss.", hour: 22, minute: 15)]
        case .productivity:
            [.at(self, "Plan your day", "Pick the three things that matter most.", hour: 9, kind: .weekdays),
             .at(self, "Deep focus block", "Silence notifications and work on one thing.", hour: 10, kind: .weekdays),
             .at(self, "Review and wrap up", "Note what's done and what's next.", hour: 17, minute: 30, kind: .weekdays)]
        case .mentalWellness:
            [.at(self, "Mindful breathing", "Five slow breaths: in for 4, out for 6.", hour: 14),
             .at(self, "Step outside", "Get some daylight and fresh air.", hour: 11),
             .at(self, "Gratitude journal", "Write down three good things from today.", hour: 21)]
        }
    }

    /// A gentle starter set used by "Add recommended reminders".
    static var recommendedTemplates: [ReminderTemplate] {
        [hydration.templates[0], eyeCare.templates[0], physicalHealth.templates[0],
         nutrition.templates[1], mentalWellness.templates[0], sleep.templates[0]]
    }
}
