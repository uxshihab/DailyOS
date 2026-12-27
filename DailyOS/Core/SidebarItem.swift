import Foundation

enum SidebarItem: Hashable, Identifiable {
    case today
    case reminders
    case schedule
    case habits
    /// The report. Links and Shortcuts have always called it "insights".
    case insights
    case settings
    /// One friend's reminders, inside Reminders.
    case friend(Friend)

    /// The report is only there for those who keep one.
    static func primary(withReport: Bool) -> [SidebarItem] {
        withReport ? [.today, .reminders, .schedule, .habits, .insights, .settings] : [.today, .reminders, .schedule, .habits, .settings]
    }

    var id: String {
        switch self {
        case .today: "today"
        case .reminders: "reminders"
        case .schedule: "schedule"
        case .habits: "habits"
        case .insights: "insights"
        case .settings: "settings"
        case .friend(let friend): "friend.\(friend.name)"
        }
    }

    var title: String {
        switch self {
        case .today: String(localized: "Today")
        case .reminders: String(localized: "Reminders")
        case .schedule: String(localized: "Schedule")
        case .habits: String(localized: "Habits")
        case .insights: String(localized: "Report")
        case .settings: String(localized: "Settings")
        case .friend(let friend): friend.title
        }
    }

    var symbolName: String {
        switch self {
        case .today: "sun.max.fill"
        case .reminders, .friend: "bell.fill"
        case .schedule: "calendar"
        // A bare tick looks thin beside the others, which are solid.
        case .habits: "checkmark.circle.fill"
        case .insights: "chart.bar.fill"
        case .settings: "gearshape.fill"
        }
    }
}
