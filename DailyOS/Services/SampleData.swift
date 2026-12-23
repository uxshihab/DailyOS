import Foundation
import SwiftData

/// Realistic sample content for SwiftUI previews and development builds only.
@MainActor
enum SampleData {
    static func populate(_ context: ModelContext, now: Date = Date(), calendar: Calendar = .current) {
        let today = calendar.startOfDay(for: now)
        guard let start = calendar.date(byAdding: .day, value: -28, to: today) else { return }
        var random = SeededGenerator(seed: 2026)

        let templates: [ReminderTemplate] = [
            ReminderCategory.hydration.templates[0],
            ReminderCategory.eyeCare.templates[0],
            ReminderCategory.physicalHealth.templates[0],
            ReminderCategory.physicalHealth.templates[1],
            ReminderCategory.nutrition.templates[0],
            ReminderCategory.nutrition.templates[1],
            ReminderCategory.nutrition.templates[3],
            ReminderCategory.sleep.templates[0],
            ReminderCategory.personalCare.templates[0],
            ReminderCategory.productivity.templates[0],
            ReminderCategory.productivity.templates[2],
            ReminderCategory.mentalWellness.templates[0],
            ReminderCategory.mentalWellness.templates[2],
        ]

        let engine = RecurrenceEngine(calendar: calendar)
        for template in templates {
            var draft = ReminderDraft()
            draft.apply(template, calendar: calendar)
            draft.schedule.startDate = start
            draft.sound = ([.glass, .ping, .pop, .purr, .tink] as [ReminderSound]).randomElement(using: &random) ?? .glass
            let reminder = Reminder(draft: draft)
            reminder.createdAt = start
            context.insert(reminder)

            for date in engine.occurrences(of: reminder.schedule, from: start, to: now) {
                let roll = Int.random(in: 0..<100, using: &random)
                let status: LogStatus? = roll < 74 ? .completed : (roll < 86 ? .skipped : nil)
                guard let status else { continue }
                let log = ReminderLog(reminderUUID: reminder.uuid, title: reminder.title,
                                      category: reminder.category, occurrence: date, status: status)
                log.loggedAt = date.addingTimeInterval(Double(Int.random(in: 0...12, using: &random)) * 60)
                context.insert(log)
                log.reminder = reminder
            }
        }

        let habits = [
            HabitDraft(name: String(localized: "Drink 8 glasses"), symbolName: "drop.fill", color: .blue, targetCount: 8, unit: String(localized: "glasses"), weekdays: Weekday.all),
            HabitDraft(name: String(localized: "Morning walk"), symbolName: "figure.walk", color: .green, targetCount: 1, unit: "", weekdays: Weekday.all),
            HabitDraft(name: String(localized: "Read 20 minutes"), symbolName: "book.fill", color: .orange, targetCount: 1, unit: "", weekdays: Weekday.all),
            HabitDraft(name: String(localized: "Meditate"), symbolName: "figure.mind.and.body", color: .purple, targetCount: 1, unit: "", weekdays: Weekday.all),
            HabitDraft(name: String(localized: "Strength training"), symbolName: "dumbbell.fill", color: .red, targetCount: 1, unit: "", weekdays: [2, 4, 6]),
        ]
        for (index, draft) in habits.enumerated() {
            let habit = Habit(draft: draft, sortOrder: index)
            habit.createdAt = start
            context.insert(habit)
            let progress = habit.progress(calendar: calendar)
            for day in calendar.days(startingAt: start, count: 29) where progress.isScheduled(on: day) {
                let isToday = calendar.isDate(day, inSameDayAs: today)
                let roll = Int.random(in: 0..<100, using: &random)
                let count: Int
                if isToday {
                    count = draft.targetCount > 1 ? draft.targetCount / 2 : (roll < 50 ? 1 : 0)
                } else if roll < 80 {
                    count = draft.targetCount
                } else if roll < 90, draft.targetCount > 1 {
                    count = draft.targetCount / 2
                } else {
                    count = 0
                }
                guard count > 0 else { continue }
                let entry = HabitEntry(day: day, count: count)
                context.insert(entry)
                entry.habit = habit
            }
        }
        try? context.save()
    }
}

/// Deterministic generator so previews look the same every time.
struct SeededGenerator: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) { state = seed == 0 ? 0x9E37_79B9_7F4A_7C15 : seed }

    mutating func next() -> UInt64 {
        state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
        return state ^ (state >> 33)
    }
}
