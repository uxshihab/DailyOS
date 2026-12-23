import Foundation
import SwiftData
import OSLog

@MainActor
final class HabitStore {
    private let context: ModelContext
    private let logger = Logger(subsystem: "com.dailyos.DailyOS", category: "HabitStore")
    /// Called after every successful save.
    var onChange: (() -> Void)?

    init(context: ModelContext) {
        self.context = context
    }

    func allHabits() -> [Habit] {
        let descriptor = FetchDescriptor<Habit>(sortBy: [SortDescriptor(\.sortOrder), SortDescriptor(\.createdAt)])
        return (try? context.fetch(descriptor)) ?? []
    }

    func habit(with id: UUID) -> Habit? {
        var descriptor = FetchDescriptor<Habit>(predicate: #Predicate { $0.uuid == id })
        descriptor.fetchLimit = 1
        return try? context.fetch(descriptor).first
    }

    @discardableResult
    func save(_ draft: HabitDraft, editing habit: Habit?) -> Habit {
        let target: Habit
        if let habit {
            habit.apply(draft)
            target = habit
        } else {
            target = Habit(draft: draft, sortOrder: nextSortOrder())
            context.insert(target)
        }
        commit()
        return target
    }

    func delete(_ habit: Habit) {
        context.delete(habit)
        commit()
    }

    func setArchived(_ archived: Bool, for habit: Habit) {
        habit.isArchived = archived
        commit()
    }

    func setCount(_ count: Int, for habit: Habit, on day: Date, calendar: Calendar = .current) {
        let value = max(0, min(count, 99))
        if let entry = habit.entry(on: day, calendar: calendar) {
            if value == 0 {
                context.delete(entry)
            } else {
                entry.count = value
            }
        } else if value > 0 {
            let entry = HabitEntry(day: calendar.startOfDay(for: day), count: value)
            context.insert(entry)
            entry.habit = habit
        }
        commit()
    }

    func increment(_ habit: Habit, on day: Date) {
        setCount(habit.progress().count(on: day) + 1, for: habit, on: day)
    }

    func decrement(_ habit: Habit, on day: Date) {
        setCount(habit.progress().count(on: day) - 1, for: habit, on: day)
    }

    /// Marks the day fully complete, or clears it if it already was.
    func toggle(_ habit: Habit, on day: Date) {
        let progress = habit.progress()
        setCount(progress.isComplete(on: day) ? 0 : max(habit.targetCount, 1), for: habit, on: day)
    }

    private func nextSortOrder() -> Int {
        let habits = (try? context.fetch(FetchDescriptor<Habit>())) ?? []
        return (habits.map(\.sortOrder).max() ?? -1) + 1
    }

    private func commit() {
        do {
            try context.save()
            onChange?()
        } catch {
            logger.error("Save failed: \(error.localizedDescription, privacy: .public)")
        }
    }
}
