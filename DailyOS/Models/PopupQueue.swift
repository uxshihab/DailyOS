import Foundation

// Dayglim's own reminder popups: what's waiting, what's due and how cards stack. Plain
// Foundation so the rules can be unit tested; `ReminderPopupCenter` shows them on screen.

/// How reminders reach the user.
enum ReminderDelivery: String, CaseIterable, Identifiable {
    /// Dayglim's own floating popup. Needs no permission, but Dayglim has to be running.
    case popup
    /// A macOS notification. Needs permission; arrives even after Dayglim has quit.
    case system

    var id: String { rawValue }
    var title: String {
        switch self {
        case .popup: String(localized: "Dayglim popup")
        case .system: String(localized: "macOS notification")
        }
    }
}

/// Something waiting to pop up.
struct PopupItem: Equatable {
    var identifier: String
    /// `nil` for a catch-up or weekly summary.
    var reminderID: UUID?
    var occurrence: Date
    var fireDate: Date
    /// Text of a catch-up summary. Reminders are read again when they pop up.
    var title = ""
    var body = ""
}

/// The popups still to come, keyed by the same identifiers as macOS notifications.
struct PopupQueue {
    private(set) var pending: [String: PopupItem] = [:]

    var nextFire: Date? { pending.values.map(\.fireDate).min() }
    /// The next reminder, leaving out summaries.
    var nextReminder: PopupItem? {
        pending.values.filter { $0.reminderID != nil }.min { ($0.fireDate, $0.identifier) < ($1.fireDate, $1.identifier) }
    }

    mutating func add(_ item: PopupItem) { pending[item.identifier] = item }

    /// Drops everything due after `now`, and keeps what's already waiting to be shown.
    mutating func removeUpcoming(after now: Date) {
        pending = pending.filter { $0.value.fireDate <= now }
    }

    /// Replaces planned occurrences; snoozes and catch-ups are left alone. So is anything
    /// already due by `now` and waiting for you to stop typing, which a new plan leaves out.
    mutating func replaceOccurrences(with items: [PopupItem], now: Date = .distantPast) {
        pending = pending.filter { !$0.key.hasPrefix(NotificationPlanner.occurrencePrefix) || $0.value.fireDate <= now }
        items.forEach { add($0) }
    }

    mutating func remove(reminderID: UUID, occurrence: Date) {
        pending[NotificationPlanner.identifier(for: reminderID, occurrence: occurrence)] = nil
        pending[NotificationPlanner.snoozeIdentifier(for: reminderID, occurrence: occurrence)] = nil
    }

    mutating func removeAll(for reminderID: UUID) {
        pending = pending.filter { $0.value.reminderID != reminderID }
    }

    mutating func removePending(prefix: String) {
        pending = pending.filter { !$0.key.hasPrefix(prefix) }
    }

    mutating func removeAll() { pending = [:] }

    /// Takes out everything due by `now`, oldest first. After sleep several times of one
    /// reminder can be due together; only its latest is returned.
    mutating func takeDue(now: Date) -> [PopupItem] {
        let due = pending.values.filter { $0.fireDate <= now }
            .sorted { ($0.fireDate, $0.identifier) < ($1.fireDate, $1.identifier) }
        for item in due { pending[item.identifier] = nil }
        return due.enumerated().filter { index, item in
            item.reminderID == nil || !due[(index + 1)...].contains { $0.reminderID == item.reminderID }
        }.map(\.element)
    }
}

/// One popup. It holds plain values, so deleting the reminder can't pull the
/// data out from under it.
struct PopupCard: Identifiable, Equatable {
    var id = UUID()
    /// `nil` for a catch-up summary.
    var reminderID: UUID?
    var occurrence: Date
    var title: String
    var body: String
    var category: ReminderCategory
    var snoozeMinutes = 10
    var animation = AlertAnimation.gentle
    var isPreview = false
    var waitsForAnswer = false
    /// Set on the weekly summary's card.
    var weekly: WeeklySummary?
    /// Played when the card first shows.
    var sound: ReminderSound?

    /// A reminder that waits for its answer stays, and so does the weekly summary, which is there to be read.
    var leavesByItself: Bool { !waitsForAnswer && weekly == nil }
}

extension Array where Element == PopupCard {
    /// One card shows at a time, and this is the order they take turns in: a sample someone asked for, then
    /// those that leave by themselves, first come first served. One that waits for its answer can wait, so it
    /// lets them go first.
    var inTurn: [PopupCard] {
        filter(\.isPreview) + filter { !$0.isPreview && $0.leavesByItself } + filter { !$0.isPreview && !$0.leavesByItself }
    }

    /// Adds a card. A reminder never has two: a newer time takes the older one's place, and
    /// the same time again changes nothing. Returns whether there is anything new to show.
    mutating func present(_ card: PopupCard) -> Bool {
        guard let index = firstIndex(where: { $0.reminderID == card.reminderID && $0.isPreview == card.isPreview
            && ($0.weekly == nil) == (card.weekly == nil) }) else {
            append(card)
            return true
        }
        if !card.isPreview, self[index].reminderID != nil, self[index].occurrence == card.occurrence { return false }
        self[index] = card
        return true
    }
}
