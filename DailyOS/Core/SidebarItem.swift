import Foundation

enum SidebarItem: Hashable, Identifiable {
    case today
    case habits
    case schedule
    case insights
    case settings
    case allReminders
    case category(ReminderCategory)

    static let primary: [SidebarItem] = [.today, .habits, .schedule, .insights, .settings]

    var id: String {
        switch self {
        case .today: "today"
        case .habits: "habits"
        case .schedule: "schedule"
        case .insights: "insights"
        case .settings: "settings"
        case .allReminders: "allReminders"
        case .category(let category): "category.\(category.rawValue)"
        }
    }

    var title: String {
        switch self {
        case .today: String(localized: "Today")
        case .habits: String(localized: "Habits")
        case .schedule: String(localized: "Schedule")
        case .insights: String(localized: "Insights")
        case .settings: String(localized: "Settings")
        case .allReminders: String(localized: "All Reminders")
        case .category(let category): category.title
        }
    }

    var symbolName: String {
        switch self {
        case .today: "sun.max.fill"
        case .habits: "checkmark"
        case .schedule: "calendar"
        case .insights: "chart.bar.fill"
        case .settings: "gearshape.fill"
        case .allReminders: "tray.full.fill"
        case .category(let category): category.symbolName
        }
    }
}
