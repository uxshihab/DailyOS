import Foundation
import SwiftData

/// One user action (done / skipped / snoozed) on one occurrence of a reminder.
@Model
final class ReminderLog {
    var uuid: UUID = UUID()
    /// Copied from the reminder so history survives deletion.
    var reminderUUID: UUID = UUID()
    var title: String = ""
    var categoryRaw: String = "hydration"
    var occurrenceDate: Date = Date()
    var statusRaw: String = "completed"
    var loggedAt: Date = Date()
    var snoozedUntil: Date?
    var reminder: Reminder?

    init(reminderUUID: UUID, title: String, category: ReminderCategory, occurrence: Date, status: LogStatus) {
        self.uuid = UUID()
        self.reminderUUID = reminderUUID
        self.title = title
        self.categoryRaw = category.rawValue
        self.occurrenceDate = occurrence
        self.statusRaw = status.rawValue
        self.loggedAt = Date()
    }

    var status: LogStatus {
        get { LogStatus(rawValue: statusRaw) ?? .completed }
        set { statusRaw = newValue.rawValue }
    }

    var category: ReminderCategory { ReminderCategory(rawValue: categoryRaw) ?? .hydration }

    var key: String { OccurrenceKey.make(reminderUUID, occurrenceDate) }

    var snapshot: LogSnapshot {
        LogSnapshot(reminderID: reminderUUID, category: category, occurrence: occurrenceDate, status: status)
    }
}
