import Foundation
import SwiftData

@Model
final class Habit {
    var uuid: UUID = UUID()
    var name: String = ""
    var symbolName: String = "checkmark.circle.fill"
    var colorRaw: String = "blue"
    var targetCount: Int = 1
    var unit: String = ""
    var weekdays: [Int] = [1, 2, 3, 4, 5, 6, 7]
    var createdAt: Date = Date()
    var sortOrder: Int = 0
    var isArchived: Bool = false

    @Relationship(deleteRule: .cascade, inverse: \HabitEntry.habit)
    var entries: [HabitEntry]? = []

    init(draft: HabitDraft, sortOrder: Int) {
        self.uuid = UUID()
        self.createdAt = Date()
        self.sortOrder = sortOrder
        self.name = draft.trimmedName
        self.symbolName = draft.symbolName
        self.colorRaw = draft.color.rawValue
        self.targetCount = draft.targetCount
        self.unit = draft.unit.trimmingCharacters(in: .whitespacesAndNewlines)
        self.weekdays = draft.weekdays.sorted()
    }

    func apply(_ draft: HabitDraft) {
        name = draft.trimmedName
        symbolName = draft.symbolName
        colorRaw = draft.color.rawValue
        targetCount = draft.targetCount
        unit = draft.unit.trimmingCharacters(in: .whitespacesAndNewlines)
        weekdays = draft.weekdays.sorted()
    }

    var color: HabitColor { HabitColor(rawValue: colorRaw) ?? .blue }

    var draft: HabitDraft {
        HabitDraft(name: name, symbolName: symbolName, color: color, targetCount: targetCount,
                   unit: unit, weekdays: Set(weekdays))
    }

    var unitLabel: String {
        if !unit.isEmpty { return unit }
        return targetCount == 1 ? String(localized: "time") : String(localized: "times")
    }

    func entry(on day: Date, calendar: Calendar = .current) -> HabitEntry? {
        let start = calendar.startOfDay(for: day)
        return (entries ?? []).first { calendar.isDate($0.day, inSameDayAs: start) }
    }

    func progress(calendar: Calendar = .current) -> HabitProgress {
        var counts: [Date: Int] = [:]
        for entry in entries ?? [] {
            counts[calendar.startOfDay(for: entry.day), default: 0] += entry.count
        }
        return HabitProgress(weekdays: Set(weekdays), target: targetCount, createdAt: createdAt,
                             counts: counts, calendar: calendar)
    }
}

@Model
final class HabitEntry {
    var day: Date = Date()
    var count: Int = 0
    var habit: Habit?

    init(day: Date, count: Int) {
        self.day = day
        self.count = count
    }
}
