import Foundation

struct PlannedNotification: Hashable {
    let reminderID: UUID
    let date: Date

    var identifier: String { NotificationPlanner.identifier(for: reminderID, occurrence: date) }
}

/// Decides which upcoming occurrences get a system notification.
///
/// macOS keeps a limited number of pending notifications per app, so Dayglim schedules a
/// rolling window (the soonest `limit` occurrences over `horizonDays`) and re-plans on launch,
/// on day change, on wake and whenever reminders change.
struct NotificationPlanner {
    static let occurrencePrefix = "occ."
    static let snoozePrefix = "snooze."

    var calendar: Calendar = .current
    var horizonDays = 7
    var limit = 60

    static func identifier(for reminderID: UUID, occurrence: Date) -> String {
        occurrencePrefix + OccurrenceKey.make(reminderID, occurrence)
    }

    static func snoozeIdentifier(for reminderID: UUID, occurrence: Date) -> String {
        snoozePrefix + OccurrenceKey.make(reminderID, occurrence)
    }

    /// - Parameter handledKeys: occurrence keys the user already completed, skipped or snoozed.
    /// - Parameter isOff: whether a reminder's friend has that day off.
    func plan(reminders: [ReminderSnapshot], handledKeys: Set<String>, quietHours: QuietHours, now: Date,
              isOff: (ReminderSnapshot, Date) -> Bool = { _, _ in false }) -> [PlannedNotification] {
        guard let end = calendar.date(byAdding: .day, value: horizonDays, to: now) else { return [] }
        let engine = RecurrenceEngine(calendar: calendar)
        var planned: [PlannedNotification] = []
        for reminder in reminders where reminder.isEnabled {
            for date in engine.occurrences(of: reminder.schedule, from: now, to: end) {
                guard date > now, !isOff(reminder, date),
                      !quietHours.contains(date, calendar: calendar),
                      !handledKeys.contains(OccurrenceKey.make(reminder.id, date)) else { continue }
                planned.append(PlannedNotification(reminderID: reminder.id, date: date))
            }
        }
        planned.sort { $0.date == $1.date ? $0.reminderID.uuidString < $1.reminderID.uuidString : $0.date < $1.date }
        return Array(planned.prefix(limit))
    }
}
