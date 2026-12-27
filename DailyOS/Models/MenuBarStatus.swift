import Foundation

/// What the menu bar item shows next to its icon.
enum MenuBarLabelStyle: String, CaseIterable, Identifiable {
    case iconOnly, nextReminder, progress, remaining

    var id: String { rawValue }

    /// Counting what's done only means something with a report.
    var needsReport: Bool { self == .progress || self == .remaining }

    var title: String {
        switch self {
        case .iconOnly: String(localized: "Icon only")
        case .nextReminder: String(localized: "Time until the next reminder")
        case .progress: String(localized: "Completed today")
        case .remaining: String(localized: "Reminders left")
        }
    }
}

/// The state of one of today's occurrences, reduced to what the menu bar needs.
struct OccurrenceState: Equatable {
    var date: Date
    var isDone: Bool
    var isResolved: Bool
    var snoozedUntil: Date?
    /// Due in quiet hours, so nothing pops up.
    var isSilenced = false

    /// When the occurrence is next due: its snooze end if snoozed, otherwise its scheduled time.
    var dueDate: Date { snoozedUntil ?? date }
}

/// Today's progress at a glance, for the menu bar icon, its label and the panel header.
struct MenuBarStatus: Equatable {
    var total: Int
    var completed: Int
    var remaining: Int
    /// The next one that will pop up. Missed ones wait on Today instead of piling up here, and
    /// those in quiet hours aren't counted down to.
    var nextDue: Date?

    static let empty = MenuBarStatus(total: 0, completed: 0, remaining: 0, nextDue: nil)

    init(total: Int, completed: Int, remaining: Int, nextDue: Date?) {
        self.total = total
        self.completed = completed
        self.remaining = remaining
        self.nextDue = nextDue
    }

    init(states: [OccurrenceState], now: Date) {
        let open = states.filter { !$0.isResolved }
        total = states.count
        completed = states.filter(\.isDone).count
        remaining = open.count
        nextDue = open.filter { !$0.isSilenced }.map(\.dueDate).filter { $0 > now }.min()
    }

    var progress: Double { total == 0 ? 0 : Double(completed) / Double(total) }
    var isAllDone: Bool { total > 0 && remaining == 0 }

    /// Text shown beside the icon, or `nil` for the icon alone.
    func label(style: MenuBarLabelStyle, now: Date) -> String? {
        switch style {
        case .iconOnly:
            return nil
        case .nextReminder:
            return nextDue.map { Formatters.short(from: now, to: $0) }
        case .progress:
            return total == 0 ? nil : "\(Formatters.number(completed))/\(Formatters.number(total))"
        case .remaining:
            guard total > 0 else { return nil }
            return remaining == 0 ? String(localized: "Done") : String(localized: "\(remaining) left")
        }
    }

    /// Spoken description of the menu bar item for VoiceOver.
    func accessibilityDescription(now: Date) -> String {
        guard total > 0 else { return String(localized: "DailyOS, nothing scheduled today") }
        var parts = [String(localized: "DailyOS, \(completed) of \(total) done")]
        if let nextDue { parts.append(String(localized: "next one \(Formatters.countdown(from: now, to: nextDue))")) }
        return parts.joined(separator: ", ")
    }
}
