import Foundation

/// What the menu bar item shows next to its icon.
enum MenuBarLabelStyle: String, CaseIterable, Identifiable {
    case iconOnly, nextReminder, progress, remaining

    var id: String { rawValue }

    var title: String {
        switch self {
        case .iconOnly: "Icon only"
        case .nextReminder: "Next reminder time"
        case .progress: "Completed today"
        case .remaining: "Reminders left"
        }
    }
}

/// The state of one of today's occurrences, reduced to what the menu bar needs.
struct OccurrenceState: Equatable {
    var date: Date
    var isDone: Bool
    var isResolved: Bool
    var snoozedUntil: Date?

    /// When the occurrence is next due: its snooze end if snoozed, otherwise its scheduled time.
    var dueDate: Date { snoozedUntil ?? date }
}

/// Today's progress at a glance, for the menu bar icon, its label and the panel header.
struct MenuBarStatus: Equatable {
    var total: Int
    var completed: Int
    var remaining: Int
    var overdue: Int
    var nextDue: Date?

    static let empty = MenuBarStatus(total: 0, completed: 0, remaining: 0, overdue: 0, nextDue: nil)

    init(total: Int, completed: Int, remaining: Int, overdue: Int, nextDue: Date?) {
        self.total = total
        self.completed = completed
        self.remaining = remaining
        self.overdue = overdue
        self.nextDue = nextDue
    }

    init(states: [OccurrenceState], now: Date) {
        let open = states.filter { !$0.isResolved }
        total = states.count
        completed = states.filter(\.isDone).count
        remaining = open.count
        overdue = open.filter { $0.dueDate <= now }.count
        nextDue = open.map(\.dueDate).filter { $0 > now }.min()
    }

    var progress: Double { total == 0 ? 0 : Double(completed) / Double(total) }
    var isAllDone: Bool { total > 0 && remaining == 0 }

    /// Text shown beside the icon, or `nil` for the icon alone.
    func label(style: MenuBarLabelStyle, calendar: Calendar = .current) -> String? {
        switch style {
        case .iconOnly:
            return nil
        case .nextReminder:
            if overdue > 0 { return "\(overdue) due" }
            return nextDue.map { Formatters.time($0, calendar: calendar) }
        case .progress:
            return total == 0 ? nil : "\(completed)/\(total)"
        case .remaining:
            guard total > 0 else { return nil }
            return remaining == 0 ? "Done" : "\(remaining) left"
        }
    }

    /// Spoken description of the menu bar item for VoiceOver.
    func accessibilityDescription(calendar: Calendar = .current) -> String {
        guard total > 0 else { return "DailyOS, nothing scheduled today" }
        var parts = ["DailyOS, \(completed) of \(total) done"]
        if overdue > 0 { parts.append("\(overdue) overdue") }
        if let nextDue { parts.append("next at \(Formatters.time(nextDue, calendar: calendar))") }
        return parts.joined(separator: ", ")
    }
}
