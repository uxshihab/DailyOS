import Foundation
import SwiftData
import OSLog

/// Turns the SwiftData store into a `BackupArchive` and applies `RestorePlan`s to it.
@MainActor
final class BackupService {
    private let context: ModelContext
    private let logger = Logger(subsystem: "com.dailyos.DailyOS", category: "Backup")

    init(context: ModelContext) {
        self.context = context
    }

    private func fetch<T: PersistentModel>(_ type: T.Type) -> [T] {
        (try? context.fetch(FetchDescriptor<T>())) ?? []
    }

    // MARK: Backup

    func makeArchive(preferences: [String: PreferenceValue], now: Date = Date()) -> BackupArchive {
        let reminders = fetch(Reminder.self)
            .sorted { $0.createdAt == $1.createdAt ? $0.uuid.uuidString < $1.uuid.uuidString : $0.createdAt < $1.createdAt }
            .map { reminder in
                ReminderRecord(uuid: reminder.uuid, title: reminder.title, notes: reminder.notes,
                               category: reminder.categoryRaw, repeatKind: reminder.repeatRaw,
                               startDate: reminder.startDate, hour: reminder.hour, minute: reminder.minute,
                               weekdays: reminder.weekdays.sorted(), intervalMinutes: reminder.intervalMinutes,
                               windowStartMinutes: reminder.windowStartMinutes, windowEndMinutes: reminder.windowEndMinutes,
                               isEnabled: reminder.isEnabled, snoozeMinutes: reminder.snoozeMinutes,
                               sound: reminder.soundRaw, animation: reminder.animationRaw,
                               createdAt: reminder.createdAt, updatedAt: reminder.updatedAt,
                               waitsForAnswer: reminder.waitsForAnswer)
            }
        let logs = fetch(ReminderLog.self)
            .sorted { $0.occurrenceDate == $1.occurrenceDate ? $0.uuid.uuidString < $1.uuid.uuidString : $0.occurrenceDate < $1.occurrenceDate }
            .map { log in
                LogRecord(uuid: log.uuid, reminderUUID: log.reminderUUID, title: log.title, category: log.categoryRaw,
                          occurrence: log.occurrenceDate, status: log.statusRaw, loggedAt: log.loggedAt,
                          snoozedUntil: log.snoozedUntil)
            }
        let habits = fetch(Habit.self).sorted { $0.sortOrder == $1.sortOrder ? $0.createdAt < $1.createdAt : $0.sortOrder < $1.sortOrder }
        let habitRecords = habits.map { habit in
            HabitRecord(uuid: habit.uuid, name: habit.name, symbolName: habit.symbolName, color: habit.colorRaw,
                        targetCount: habit.targetCount, unit: habit.unit, weekdays: habit.weekdays.sorted(),
                        createdAt: habit.createdAt, sortOrder: habit.sortOrder, isArchived: habit.isArchived)
        }
        let entries = habits.flatMap { habit in
            (habit.entries ?? []).filter { $0.count > 0 }.sorted { $0.day < $1.day }.map {
                HabitEntryRecord(habitUUID: habit.uuid, day: $0.day, count: $0.count)
            }
        }
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        return BackupArchive(created: now, appVersion: version, reminders: reminders, logs: logs,
                             habits: habitRecords, habitEntries: entries, preferences: preferences)
    }

    func existingKeys(calendar: Calendar = .current) -> ExistingKeys {
        ExistingKeys(reminderIDs: Set(fetch(Reminder.self).map(\.uuid)),
                     habitIDs: Set(fetch(Habit.self).map(\.uuid)),
                     logKeys: Set(fetch(ReminderLog.self).map(\.key)),
                     entryKeys: Set(fetch(HabitEntry.self).compactMap { entry in
                         entry.habit.map { HabitEntryRecord(habitUUID: $0.uuid, day: entry.day, count: entry.count).key(calendar: calendar) }
                     }))
    }

    var hasData: Bool {
        !fetch(Reminder.self).isEmpty || !fetch(Habit.self).isEmpty
    }

    // MARK: Restore

    /// Writes the plan in one save. Settings in the plan are applied by the caller.
    func apply(_ plan: RestorePlan, calendar: Calendar = .current) throws {
        if plan.erasesExisting {
            try context.delete(model: ReminderLog.self)
            try context.delete(model: Reminder.self)
            try context.delete(model: HabitEntry.self)
            try context.delete(model: Habit.self)
        }

        for record in plan.reminders {
            let reminder = Reminder(draft: ReminderDraft())
            reminder.uuid = record.uuid
            reminder.title = record.title
            reminder.notes = record.notes
            reminder.categoryRaw = ReminderCategory(rawValue: record.category)?.rawValue ?? ReminderCategory.hydration.rawValue
            reminder.repeatRaw = RepeatKind(rawValue: record.repeatKind)?.rawValue ?? RepeatKind.daily.rawValue
            reminder.startDate = record.startDate
            reminder.hour = min(max(record.hour, 0), 23)
            reminder.minute = min(max(record.minute, 0), 59)
            reminder.weekdays = record.weekdays.filter { (1...7).contains($0) }
            reminder.intervalMinutes = max(record.intervalMinutes, 1)
            reminder.windowStartMinutes = record.windowStartMinutes
            reminder.windowEndMinutes = record.windowEndMinutes
            reminder.isEnabled = record.isEnabled
            reminder.snoozeMinutes = max(record.snoozeMinutes, 1)
            reminder.soundRaw = record.sound
            reminder.animationRaw = record.animation
            reminder.waitsForAnswer = record.waitsForAnswer ?? false
            reminder.createdAt = record.createdAt
            reminder.updatedAt = record.updatedAt
            context.insert(reminder)
        }

        for record in plan.habits {
            let habit = Habit(draft: HabitDraft(), sortOrder: record.sortOrder)
            habit.uuid = record.uuid
            habit.name = record.name
            habit.symbolName = record.symbolName
            habit.colorRaw = HabitColor(rawValue: record.color)?.rawValue ?? HabitColor.blue.rawValue
            habit.targetCount = max(record.targetCount, 1)
            habit.unit = record.unit
            habit.weekdays = record.weekdays.filter { (1...7).contains($0) }
            habit.createdAt = record.createdAt
            habit.isArchived = record.isArchived
            context.insert(habit)
        }

        if !plan.logs.isEmpty {
            let reminders = Dictionary(fetch(Reminder.self).map { ($0.uuid, $0) }, uniquingKeysWith: { first, _ in first })
            for record in plan.logs {
                let status = LogStatus(rawValue: record.status) ?? .completed
                let category = ReminderCategory(rawValue: record.category) ?? .hydration
                let log = ReminderLog(reminderUUID: record.reminderUUID, title: record.title, category: category,
                                      occurrence: record.occurrence, status: status)
                log.uuid = record.uuid
                log.loggedAt = record.loggedAt
                log.snoozedUntil = record.snoozedUntil
                context.insert(log)
                log.reminder = reminders[record.reminderUUID]
            }
        }

        if !plan.entries.isEmpty {
            let habits = Dictionary(fetch(Habit.self).map { ($0.uuid, $0) }, uniquingKeysWith: { first, _ in first })
            for record in plan.entries {
                guard let habit = habits[record.habitUUID] else { continue }
                let entry = HabitEntry(day: calendar.startOfDay(for: record.day), count: min(record.count, 99))
                context.insert(entry)
                entry.habit = habit
            }
        }

        do {
            try context.save()
        } catch {
            logger.error("Restore failed: \(error.localizedDescription, privacy: .public)")
            context.rollback()
            throw error
        }
    }
}
