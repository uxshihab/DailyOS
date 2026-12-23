import Foundation

/// Joins reminders with their logs into `ReminderOccurrence`s for a date range.
enum OccurrenceBuilder {
    static func occurrences(from start: Date, to end: Date, reminders: [Reminder], logs: [ReminderLog],
                            includeDisabled: Bool = false, calendar: Calendar = .current) -> [ReminderOccurrence] {
        let engine = RecurrenceEngine(calendar: calendar)
        var index: [String: ReminderLog] = [:]
        for log in logs { index[log.key] = log }

        var result: [ReminderOccurrence] = []
        for reminder in reminders where includeDisabled || reminder.isEnabled {
            for date in engine.occurrences(of: reminder.schedule, from: start, to: end) {
                result.append(ReminderOccurrence(reminder: reminder, date: date,
                                                 log: index[OccurrenceKey.make(reminder.uuid, date)]))
            }
        }
        return result.sorted {
            $0.date == $1.date ? $0.reminder.title < $1.reminder.title : $0.date < $1.date
        }
    }

    static func occurrences(on day: Date, reminders: [Reminder], logs: [ReminderLog],
                            calendar: Calendar = .current) -> [ReminderOccurrence] {
        let start = calendar.startOfDay(for: day)
        return occurrences(from: start, to: calendar.endOfDay(for: start), reminders: reminders,
                           logs: logs, calendar: calendar)
    }
}
