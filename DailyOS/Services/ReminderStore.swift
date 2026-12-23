import Foundation
import SwiftData
import OSLog

/// All reminder and log mutations go through here so persistence and notification
/// rescheduling stay consistent.
@MainActor
final class ReminderStore {
    private let context: ModelContext
    private let logger = Logger(subsystem: "com.dailyos.DailyOS", category: "ReminderStore")
    /// Called after every committed change (used to re-plan notifications).
    var onChange: (() -> Void)?

    init(context: ModelContext) {
        self.context = context
    }

    // MARK: Queries

    func allReminders() -> [Reminder] {
        (try? context.fetch(FetchDescriptor<Reminder>(sortBy: [SortDescriptor(\.createdAt)]))) ?? []
    }

    func reminder(with id: UUID) -> Reminder? {
        var descriptor = FetchDescriptor<Reminder>(predicate: #Predicate { $0.uuid == id })
        descriptor.fetchLimit = 1
        return (try? context.fetch(descriptor))?.first
    }

    func logs(from start: Date, to end: Date) -> [ReminderLog] {
        let descriptor = FetchDescriptor<ReminderLog>(
            predicate: #Predicate { $0.occurrenceDate >= start && $0.occurrenceDate < end })
        return (try? context.fetch(descriptor)) ?? []
    }

    func handledKeys(from start: Date, to end: Date) -> Set<String> {
        Set(logs(from: start, to: end).map(\.key))
    }

    func existingLog(for reminder: Reminder, occurrence: Date) -> ReminderLog? {
        let id = reminder.uuid
        let lower = occurrence.addingTimeInterval(-30)
        let upper = occurrence.addingTimeInterval(30)
        var descriptor = FetchDescriptor<ReminderLog>(predicate: #Predicate {
            $0.reminderUUID == id && $0.occurrenceDate >= lower && $0.occurrenceDate <= upper
        })
        descriptor.fetchLimit = 1
        return (try? context.fetch(descriptor))?.first
    }

    // MARK: Reminders

    @discardableResult
    func save(_ draft: ReminderDraft, editing reminder: Reminder?) -> Reminder {
        let target: Reminder
        if let reminder {
            reminder.apply(draft)
            target = reminder
        } else {
            target = Reminder(draft: draft)
            context.insert(target)
        }
        commit()
        return target
    }

    func delete(_ reminder: Reminder) {
        context.delete(reminder)
        commit()
    }

    func setEnabled(_ isEnabled: Bool, for reminder: Reminder) {
        reminder.isEnabled = isEnabled
        reminder.updatedAt = Date()
        commit()
    }

    @discardableResult
    func duplicate(_ reminder: Reminder) -> Reminder {
        var draft = reminder.draft
        draft.title = String(String(localized: "\(draft.title) copy").prefix(ReminderDraft.titleLimit))
        return save(draft, editing: nil)
    }

    /// Adds the recommended starter reminders that aren't already present. Returns how many were added.
    @discardableResult
    func addRecommended(defaults: ReminderDraft, templates: [ReminderTemplate] = ReminderCategory.recommendedTemplates,
                        calendar: Calendar = .current) -> Int {
        let existing = allReminders().reduce(into: Set<String>()) { $0.formUnion(Translations.bundled.identities(of: $1.title)) }
        var added = 0
        for template in templates where existing.isDisjoint(with: Translations.bundled.identities(of: template.title)) {
            var draft = defaults
            draft.schedule.startDate = calendar.startOfDay(for: Date())
            draft.apply(template, calendar: calendar)
            context.insert(Reminder(draft: draft))
            added += 1
        }
        if added > 0 { commit() }
        return added
    }

    // MARK: Logs

    func log(_ status: LogStatus, reminder: Reminder, occurrence: Date, snoozedUntil: Date? = nil) {
        let log: ReminderLog
        if let existing = existingLog(for: reminder, occurrence: occurrence) {
            log = existing
            log.status = status
            log.loggedAt = Date()
        } else {
            log = ReminderLog(reminderUUID: reminder.uuid, title: reminder.title, category: reminder.category,
                              occurrence: occurrence, status: status)
            context.insert(log)
            log.reminder = reminder
        }
        log.snoozedUntil = status == .snoozed ? snoozedUntil : nil
        commit()
    }

    func clearLog(for reminder: Reminder, occurrence: Date) {
        guard let log = existingLog(for: reminder, occurrence: occurrence) else { return }
        context.delete(log)
        commit()
    }

    // MARK: Maintenance

    func eraseAll() {
        do {
            try context.delete(model: ReminderLog.self)
            try context.delete(model: Reminder.self)
            try context.delete(model: HabitEntry.self)
            try context.delete(model: Habit.self)
        } catch {
            logger.error("Erase failed: \(error.localizedDescription, privacy: .public)")
        }
        commit()
    }

    private func commit() {
        do {
            try context.save()
        } catch {
            logger.error("Save failed: \(error.localizedDescription, privacy: .public)")
        }
        onChange?()
    }
}
