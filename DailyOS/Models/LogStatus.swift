import Foundation

/// What the user did with one occurrence of a reminder.
enum LogStatus: String, Codable, CaseIterable {
    case completed
    case skipped
    case snoozed
}

/// Stable key for one occurrence of a reminder (reminder id + minute).
enum OccurrenceKey {
    static func make(_ reminderID: UUID, _ date: Date) -> String {
        "\(reminderID.uuidString)|\(Int((date.timeIntervalSince1970 / 60).rounded()))"
    }
}

/// UI-free copies of persisted models, used by calculators and the notification planner.
struct ReminderSnapshot: Hashable {
    let id: UUID
    var title: String
    var category: ReminderCategory
    var schedule: ReminderSchedule
    var isEnabled: Bool
}

struct LogSnapshot: Hashable {
    let reminderID: UUID
    var category: ReminderCategory
    var occurrence: Date
    var status: LogStatus

    var key: String { OccurrenceKey.make(reminderID, occurrence) }
}
