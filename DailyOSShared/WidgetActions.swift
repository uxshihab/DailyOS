import AppIntents
import Foundation

/// Applies widget button presses. Inside DailyOS, `handler` applies them at once. In the
/// widget extension there's no handler: the press is shown in the widget straight away,
/// queued in the shared folder, and DailyOS is pinged to apply it. If DailyOS isn't
/// running, it applies queued presses the next time it starts.
enum WidgetActionDispatcher {
    @MainActor static var handler: ((WidgetAction) -> Void)?

    @MainActor
    static func dispatch(_ action: WidgetAction) {
        if let handler {
            handler(action)
            return
        }
        guard let store = WidgetStore.shared else { return }
        if var snapshot = store.readSnapshot() {
            switch action {
            case .complete(let id, let occurrence): snapshot.markDone(reminderID: id, occurrence: occurrence)
            case .logHabit(let id, let day): snapshot.logHabit(id, on: day)
            }
            store.write(snapshot)
        }
        store.enqueue(action)
        store.postActionNotification()
    }
}

/// The Done button on a reminder in a widget. Hidden from Shortcuts, which has
/// "Complete Next Reminder" instead.
struct CompleteReminderFromWidgetIntent: AppIntent {
    static var title: LocalizedStringResource = "Mark Reminder Done"
    static var isDiscoverable = false

    @Parameter(title: "Reminder") var reminderID: String
    @Parameter(title: "Occurrence") var occurrence: Date

    init() {}

    init(reminderID: UUID, occurrence: Date) {
        self.reminderID = reminderID.uuidString
        self.occurrence = occurrence
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        if let id = UUID(uuidString: reminderID) {
            WidgetActionDispatcher.dispatch(.complete(reminderID: id, occurrence: occurrence))
        }
        return .result()
    }
}

/// Tapping a habit in a widget adds one check-in for today.
struct LogHabitFromWidgetIntent: AppIntent {
    static var title: LocalizedStringResource = "Log Habit from Widget"
    static var isDiscoverable = false

    @Parameter(title: "Habit") var habitID: String

    init() {}

    init(habitID: UUID) {
        self.habitID = habitID.uuidString
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        if let id = UUID(uuidString: habitID) {
            WidgetActionDispatcher.dispatch(.logHabit(habitID: id, day: Date()))
        }
        return .result()
    }
}
