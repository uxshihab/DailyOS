import AppIntents
import Foundation

// Shortcuts and Siri actions. They run inside Dayglim, against your real reminders and
// habits; if Dayglim isn't running, macOS starts it first.

enum DayglimIntentError: Error, CustomLocalizedStringResourceConvertible {
    case notReady, habitMissing

    var localizedStringResource: LocalizedStringResource {
        switch self {
        case .notReady: "Dayglim isn't ready yet. Try again in a moment."
        case .habitMissing: "That habit no longer exists in Dayglim."
        }
    }
}

@MainActor
private func runningModel() throws -> AppModel {
    guard let app = AppModel.shared else { throw DayglimIntentError.notReady }
    return app
}

struct WhatsNextIntent: AppIntent {
    static var title: LocalizedStringResource = "What's Next"
    static var description = IntentDescription("Tells you your next Dayglim reminder and how today is going.")

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let text = try runningModel().whatsNextText()
        return .result(value: text, dialog: "\(text)")
    }
}

struct CompleteNextReminderIntent: AppIntent {
    static var title: LocalizedStringResource = "Complete Next Reminder"
    static var description = IntentDescription("Marks the Dayglim reminder that's due as done, starting with the earliest. Reminders still ahead are left alone. Choose a category to complete only that kind, for example Hydration after a glass of water.")

    @Parameter(title: "Category") var category: ReminderCategory?

    static var parameterSummary: some ParameterSummary {
        Summary("Complete the next \(\.$category) reminder")
    }

    init() {}

    init(category: ReminderCategory?) {
        self.category = category
    }

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let text = try runningModel().completeNext(category: category)
        return .result(value: text, dialog: "\(text)")
    }
}

struct SnoozeNextReminderIntent: AppIntent {
    static var title: LocalizedStringResource = "Snooze Next Reminder"
    static var description = IntentDescription("Snoozes the Dayglim reminder that's due.")

    @Parameter(title: "Minutes", default: 10) var minutes: Int

    static var parameterSummary: some ParameterSummary {
        Summary("Snooze the next reminder for \(\.$minutes) minutes")
    }

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let text = try runningModel().snoozeNext(minutes: minutes)
        return .result(value: text, dialog: "\(text)")
    }
}

struct PauseRemindersIntent: AppIntent {
    static var title: LocalizedStringResource = "Pause Reminders"
    static var description = IntentDescription("Stops Dayglim reminders for a number of minutes. They start again on their own.")

    @Parameter(title: "Minutes", default: 60, inclusiveRange: (1, 1440)) var minutes: Int

    static var parameterSummary: some ParameterSummary {
        Summary("Pause reminders for \(\.$minutes) minutes")
    }

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let app = try runningModel()
        app.pauseReminders(until: Date().addingTimeInterval(Double(minutes) * 60))
        let text = String(localized: "Reminders are paused \(app.pauseText ?? "").")
        return .result(value: text, dialog: "\(text)")
    }
}

struct ResumeRemindersIntent: AppIntent {
    static var title: LocalizedStringResource = "Resume Reminders"
    static var description = IntentDescription("Ends a pause, so Dayglim reminders pop up again.")

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        try runningModel().resumeReminders()
        return .result(dialog: "Reminders are back on.")
    }
}

struct LogHabitIntent: AppIntent {
    static var title: LocalizedStringResource = "Log Habit"
    static var description = IntentDescription("Adds one check-in to a Dayglim habit for today.")

    @Parameter(title: "Habit") var habit: HabitEntity

    static var parameterSummary: some ParameterSummary {
        Summary("Log \(\.$habit)")
    }

    init() {}

    init(habit: HabitEntity) {
        self.habit = habit
    }

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let text = try runningModel().logHabit(id: habit.id)
        return .result(value: text, dialog: "\(text)")
    }
}

struct TodayProgressIntent: AppIntent {
    static var title: LocalizedStringResource = "Get Today's Progress"
    static var description = IntentDescription("Tells you how many of today's reminders and habits are done. Returns the percentage of reminders done.")

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<Int> & ProvidesDialog {
        let summary = try runningModel().progressSummary()
        return .result(value: summary.percent, dialog: "\(summary.text)")
    }
}

/// Shortcuts people made find this action, and `DailyOSSection`, by these names, so they stay.
struct OpenDailyOSIntent: AppIntent {
    static var title: LocalizedStringResource = "Open Dayglim"
    static var description = IntentDescription("Opens Dayglim to Today, Habits, Schedule, Insights or Settings.")
    static var openAppWhenRun = true

    @Parameter(title: "Section", default: .today) var section: DailyOSSection

    static var parameterSummary: some ParameterSummary {
        Summary("Open \(\.$section) in Dayglim")
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        try runningModel().open(section.link)
        return .result()
    }
}

// MARK: Parameter types

extension ReminderCategory: AppEnum {
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Category"
    static var caseDisplayRepresentations: [ReminderCategory: DisplayRepresentation] = [
        .hydration: DisplayRepresentation(title: "Hydration", image: .init(systemName: "drop.fill")),
        .eyeCare: DisplayRepresentation(title: "Eye Care", image: .init(systemName: "eye.fill")),
        .physicalHealth: DisplayRepresentation(title: "Physical Health", image: .init(systemName: "figure.walk")),
        .nutrition: DisplayRepresentation(title: "Food & Nutrition", image: .init(systemName: "fork.knife")),
        .sleep: DisplayRepresentation(title: "Sleep & Rest", image: .init(systemName: "moon.zzz.fill")),
        .personalCare: DisplayRepresentation(title: "Personal Care", image: .init(systemName: "sparkles")),
        .productivity: DisplayRepresentation(title: "Work & Productivity", image: .init(systemName: "briefcase.fill")),
        .mentalWellness: DisplayRepresentation(title: "Mental Wellness", image: .init(systemName: "brain.head.profile")),
    ]
}

enum DailyOSSection: String, AppEnum {
    case today, habits, schedule, insights, settings

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Section"
    static var caseDisplayRepresentations: [DailyOSSection: DisplayRepresentation] = [
        .today: DisplayRepresentation(title: "Today", image: .init(systemName: "sun.max")),
        .habits: DisplayRepresentation(title: "Habits", image: .init(systemName: "checkmark.circle")),
        .schedule: DisplayRepresentation(title: "Schedule", image: .init(systemName: "calendar")),
        .insights: DisplayRepresentation(title: "Report", image: .init(systemName: "chart.bar")),
        .settings: DisplayRepresentation(title: "Settings", image: .init(systemName: "gearshape")),
    ]

    var link: DeepLink {
        switch self {
        case .today: .today
        case .habits: .habits
        case .schedule: .schedule
        case .insights: .insights
        case .settings: .settings
        }
    }
}

struct HabitEntity: AppEntity {
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Habit"
    static var defaultQuery = HabitEntityQuery()

    let id: UUID
    let name: String
    let symbolName: String

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(name)", image: .init(systemName: symbolName))
    }
}

struct HabitEntityQuery: EntityQuery {
    @MainActor
    func entities(for identifiers: [UUID]) async throws -> [HabitEntity] {
        try runningModel().habitEntities().filter { identifiers.contains($0.id) }
    }

    @MainActor
    func suggestedEntities() async throws -> [HabitEntity] {
        try runningModel().habitEntities()
    }
}

// MARK: Siri phrases

struct DayglimShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: WhatsNextIntent(),
                    phrases: ["What's next in \(.applicationName)",
                              "What's my next reminder in \(.applicationName)"],
                    shortTitle: "What's Next", systemImageName: "clock")
        AppShortcut(intent: CompleteNextReminderIntent(),
                    phrases: ["Complete my next reminder in \(.applicationName)",
                              "Mark my next \(.applicationName) reminder done",
                              "Log \(\.$category) in \(.applicationName)"],
                    shortTitle: "Complete Next", systemImageName: "checkmark.circle")
        AppShortcut(intent: SnoozeNextReminderIntent(),
                    phrases: ["Snooze my next reminder in \(.applicationName)"],
                    shortTitle: "Snooze Next", systemImageName: "zzz")
        AppShortcut(intent: PauseRemindersIntent(),
                    phrases: ["Pause \(.applicationName)",
                              "Pause my \(.applicationName) reminders"],
                    shortTitle: "Pause Reminders", systemImageName: "pause.circle")
        AppShortcut(intent: LogHabitIntent(),
                    phrases: ["Log \(\.$habit) in \(.applicationName)",
                              "Log a habit in \(.applicationName)"],
                    shortTitle: "Log Habit", systemImageName: "checkmark.seal")
        AppShortcut(intent: TodayProgressIntent(),
                    phrases: ["How am I doing in \(.applicationName)",
                              "Show my progress in \(.applicationName)"],
                    shortTitle: "Today's Progress", systemImageName: "chart.pie")
        AppShortcut(intent: OpenDailyOSIntent(),
                    phrases: ["Show my \(\.$section) in \(.applicationName)"],
                    shortTitle: "Open Dayglim", systemImageName: "sun.max")
    }
}
