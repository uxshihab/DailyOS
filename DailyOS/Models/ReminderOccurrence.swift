import Foundation

/// A single scheduled instance of a reminder on a specific date, with its log (if any).
struct ReminderOccurrence: Identifiable, Hashable {
    let reminder: Reminder
    let date: Date
    let log: ReminderLog?

    var id: String { OccurrenceKey.make(reminder.uuid, date) }

    static func == (lhs: ReminderOccurrence, rhs: ReminderOccurrence) -> Bool {
        lhs.id == rhs.id && lhs.log?.statusRaw == rhs.log?.statusRaw
    }

    func hash(into hasher: inout Hasher) { hasher.combine(id) }

    var status: LogStatus? { log?.status }
    var isDone: Bool { status == .completed }
    var isSkipped: Bool { status == .skipped }
    var isResolved: Bool { isDone || isSkipped }
    var snoozedUntil: Date? { status == .snoozed ? log?.snoozedUntil : nil }

    /// Done, Snooze and Skip start at its time, never before.
    func canAct(at now: Date) -> Bool { date <= now }

    /// Due in quiet hours, so it's listed but doesn't pop up. A snooze was asked for, so it does.
    func isSilenced(by quietHours: QuietHours) -> Bool { snoozedUntil == nil && quietHours.contains(date) }

    func isOverdue(now: Date) -> Bool {
        guard !isResolved, date < now else { return false }
        if let snoozedUntil { return snoozedUntil < now }
        return true
    }
}
