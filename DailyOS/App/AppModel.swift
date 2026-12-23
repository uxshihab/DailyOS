import SwiftUI
import SwiftData
import AppKit

struct ReminderEditorRequest: Identifiable {
    let id = UUID()
    let reminder: Reminder?
    let draft: ReminderDraft
}

struct HabitEditorRequest: Identifiable {
    let id = UUID()
    let habit: Habit?
    let draft: HabitDraft
}

/// An in-app alert shown while DailyOS is frontmost.
struct ReminderAlert: Identifiable, Equatable {
    let id = UUID()
    let reminder: Reminder
    let occurrence: Date
    let animation: AlertAnimation
    let isPreview: Bool

    static func == (lhs: ReminderAlert, rhs: ReminderAlert) -> Bool { lhs.id == rhs.id }
}

/// App-wide state and the single entry point for user actions. Views stay declarative and
/// call into this model; persistence lives in the stores, scheduling in the services.
@MainActor
@Observable
final class AppModel {
    var selection: SidebarItem? = .today
    var reminderEditor: ReminderEditorRequest?
    var habitEditor: HabitEditorRequest?
    var activeAlert: ReminderAlert?
    var toast: String?
    var storageError: String?

    let container: ModelContainer
    let notifications: NotificationService
    let reminderStore: ReminderStore
    let habitStore: HabitStore
    let isPreview: Bool

    @ObservationIgnored private var refreshTask: Task<Void, Never>?
    @ObservationIgnored private var toastTask: Task<Void, Never>?
    @ObservationIgnored private var observers: [NSObjectProtocol] = []
    @ObservationIgnored private var hasStarted = false

    init(container: ModelContainer? = nil, isPreview: Bool = false) {
        Prefs.register()
        let made: (container: ModelContainer, error: String?) = container.map { ($0, nil) } ?? Persistence.makeContainer()
        self.container = made.container
        self.isPreview = isPreview
        self.notifications = NotificationService(isEnabled: !isPreview)
        self.reminderStore = ReminderStore(context: made.container.mainContext)
        self.habitStore = HabitStore(context: made.container.mainContext)
        self.storageError = made.error

        reminderStore.onChange = { [weak self] in self?.scheduleNotificationRefresh() }
        notifications.onAction = { [weak self] action in self?.handle(action) }
        notifications.onPresent = { [weak self] id, occurrence in
            self?.presentInApp(reminderID: id, occurrence: occurrence) ?? false
        }
    }

    private var defaults: UserDefaults { .standard }

    // MARK: Lifecycle

    func start() {
        guard !hasStarted, !isPreview else { return }
        hasStarted = true
        applyAppearance()
        SoundService.shared.installNotificationSounds()

        Task {
            await notifications.refreshAuthorization()
            if !reminderStore.allReminders().isEmpty { await requestAuthorizationIfNeeded() }
            await rescheduleNow()
        }

        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: .NSCalendarDayChanged, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.scheduleNotificationRefresh() }
        })
        observers.append(center.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in
                await self?.notifications.refreshAuthorization()
                self?.scheduleNotificationRefresh()
            }
        })
        observers.append(NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.scheduleNotificationRefresh() }
        })
    }

    func applyAppearance() {
        let mode = AppearanceMode(rawValue: defaults.string(forKey: Prefs.appearance) ?? "") ?? .system
        switch mode {
        case .system: NSApp.appearance = nil
        case .light: NSApp.appearance = NSAppearance(named: .aqua)
        case .dark: NSApp.appearance = NSAppearance(named: .darkAqua)
        }
    }

    func showToast(_ message: String) {
        toastTask?.cancel()
        withAnimation(.snappy) { toast = message }
        toastTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2.5))
            guard !Task.isCancelled else { return }
            withAnimation(.snappy) { self?.toast = nil }
        }
    }

    // MARK: Notifications

    func requestAuthorizationIfNeeded() async {
        guard defaults.bool(forKey: Prefs.notificationsEnabled),
              notifications.authorizationStatus == .notDetermined else { return }
        await notifications.requestAuthorization()
    }

    /// Debounced re-plan of the rolling notification window.
    func scheduleNotificationRefresh() {
        guard !isPreview else { return }
        refreshTask?.cancel()
        refreshTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(350))
            guard !Task.isCancelled else { return }
            await self?.rescheduleNow()
        }
    }

    func rescheduleNow() async {
        guard !isPreview else { return }
        guard defaults.bool(forKey: Prefs.notificationsEnabled) else {
            await notifications.removeAllPending()
            return
        }
        let now = Date()
        let planner = NotificationPlanner()
        let reminders = reminderStore.allReminders()
        let horizonEnd = Calendar.current.date(byAdding: .day, value: planner.horizonDays + 1, to: now) ?? now
        let handled = reminderStore.handledKeys(from: now.addingTimeInterval(-86_400), to: horizonEnd)
        let plan = planner.plan(reminders: reminders.map(\.snapshot), handledKeys: handled,
                                quietHours: Prefs.quietHours(from: defaults), now: now)
        let byID = Dictionary(reminders.map { ($0.uuid, $0) }, uniquingKeysWith: { first, _ in first })
        let specs = plan.compactMap { planned -> NotificationRequestSpec? in
            guard let reminder = byID[planned.reminderID] else { return nil }
            return spec(for: reminder, identifier: planned.identifier, occurrence: planned.date, fireDate: planned.date)
        }
        await notifications.replaceScheduled(with: specs)
    }

    private func spec(for reminder: Reminder, identifier: String, occurrence: Date, fireDate: Date) -> NotificationRequestSpec {
        NotificationRequestSpec(identifier: identifier, reminderID: reminder.uuid, occurrence: occurrence,
                                fireDate: fireDate, title: reminder.title, body: reminder.notificationBody,
                                category: reminder.category,
                                sound: defaults.bool(forKey: Prefs.soundsEnabled) ? reminder.sound : nil)
    }

    private func handle(_ action: NotificationAction) {
        switch action {
        case let .complete(id, occurrence):
            if let reminder = reminderStore.reminder(with: id) { complete(reminder, occurrence: occurrence) }
        case let .snooze(id, occurrence):
            if let reminder = reminderStore.reminder(with: id) { snooze(reminder, occurrence: occurrence) }
        case .open:
            selection = .today
            NSApp.activate()
        }
    }

    private func presentInApp(reminderID: UUID, occurrence: Date) -> Bool {
        guard defaults.bool(forKey: Prefs.inAppAlerts), NSApp.isActive,
              let reminder = reminderStore.reminder(with: reminderID) else { return false }
        showAlert(for: reminder, occurrence: occurrence)
        return true
    }

    func showAlert(for reminder: Reminder, occurrence: Date, isPreview: Bool = false, animation: AlertAnimation? = nil) {
        let style = defaults.bool(forKey: Prefs.animationsEnabled) ? (animation ?? reminder.animation) : .none
        activeAlert = ReminderAlert(reminder: reminder, occurrence: occurrence, animation: style, isPreview: isPreview)
        if defaults.bool(forKey: Prefs.soundsEnabled) {
            SoundService.shared.play(reminder.sound, volume: defaults.double(forKey: Prefs.soundVolume))
        }
    }

    /// Shows a sample in-app alert using the given animation (Settings → Animation).
    func previewAlert(animation: AlertAnimation) {
        var draft = ReminderDraft(category: .hydration)
        draft.title = "Drink a glass of water"
        draft.notes = "This is a preview of how reminders appear while DailyOS is open."
        draft.sound = ReminderSound(rawValue: defaults.string(forKey: Prefs.defaultSound) ?? "") ?? .glass
        activeAlert = nil
        showAlert(for: Reminder(draft: draft), occurrence: Date(), isPreview: true, animation: animation)
    }

    func dismissAlert() {
        activeAlert = nil
    }

    func sendTestNotification() async {
        if notifications.authorizationStatus == .notDetermined { await notifications.requestAuthorization() }
        let sound = defaults.bool(forKey: Prefs.soundsEnabled)
            ? (ReminderSound(rawValue: defaults.string(forKey: Prefs.defaultSound) ?? "") ?? .system) : nil
        await notifications.sendTestNotification(sound: sound)
    }

    // MARK: Reminders

    private func baseDraft(category: ReminderCategory? = nil, day: Date = Date()) -> ReminderDraft {
        let fallback = ReminderCategory(rawValue: defaults.string(forKey: Prefs.defaultCategory) ?? "") ?? .hydration
        return ReminderDraft(category: category ?? fallback, day: day,
                             snoozeMinutes: max(defaults.integer(forKey: Prefs.defaultSnooze), 1),
                             sound: ReminderSound(rawValue: defaults.string(forKey: Prefs.defaultSound) ?? "") ?? .glass,
                             alertAnimation: AlertAnimation(rawValue: defaults.string(forKey: Prefs.defaultAnimation) ?? "") ?? .gentle)
    }

    func newReminder(category: ReminderCategory? = nil, day: Date = Date(), template: ReminderTemplate? = nil) {
        var draft = baseDraft(category: category ?? template?.category, day: day)
        if let template { draft.apply(template) }
        reminderEditor = ReminderEditorRequest(reminder: nil, draft: draft)
    }

    func edit(_ reminder: Reminder) {
        reminderEditor = ReminderEditorRequest(reminder: reminder, draft: reminder.draft)
    }

    func saveReminder(_ draft: ReminderDraft, editing reminder: Reminder?) {
        reminderStore.save(draft, editing: reminder)
        showToast(reminder == nil ? "Reminder added" : "Reminder updated")
        Task { await requestAuthorizationIfNeeded() }
    }

    func deleteReminder(_ reminder: Reminder) {
        let id = reminder.uuid
        reminderStore.delete(reminder)
        Task { await notifications.removeAll(for: id) }
        showToast("Reminder deleted")
    }

    func setEnabled(_ enabled: Bool, for reminder: Reminder) {
        reminderStore.setEnabled(enabled, for: reminder)
    }

    func duplicate(_ reminder: Reminder) {
        reminderStore.duplicate(reminder)
        showToast("Reminder duplicated")
    }

    func addRecommendedReminders() {
        let added = reminderStore.addRecommended(defaults: baseDraft())
        showToast(added == 0 ? "Recommended reminders are already added" : "Added \(added) reminders")
        Task { await requestAuthorizationIfNeeded() }
    }

    // MARK: Occurrence actions

    func complete(_ reminder: Reminder, occurrence: Date) {
        reminderStore.log(.completed, reminder: reminder, occurrence: occurrence)
        notifications.removeNotifications(reminderID: reminder.uuid, occurrence: occurrence)
    }

    func skip(_ reminder: Reminder, occurrence: Date) {
        reminderStore.log(.skipped, reminder: reminder, occurrence: occurrence)
        notifications.removeNotifications(reminderID: reminder.uuid, occurrence: occurrence)
    }

    func snooze(_ reminder: Reminder, occurrence: Date, minutes: Int? = nil) {
        let duration = max(minutes ?? reminder.snoozeMinutes, 1)
        let until = Date().addingTimeInterval(Double(duration) * 60)
        reminderStore.log(.snoozed, reminder: reminder, occurrence: occurrence, snoozedUntil: until)
        notifications.removeNotifications(reminderID: reminder.uuid, occurrence: occurrence)
        guard defaults.bool(forKey: Prefs.notificationsEnabled) else { return }
        let request = spec(for: reminder,
                           identifier: NotificationPlanner.snoozeIdentifier(for: reminder.uuid, occurrence: occurrence),
                           occurrence: occurrence, fireDate: until)
        Task { await notifications.scheduleOneOff(request) }
        showToast("Snoozed for \(Formatters.duration(minutes: duration))")
    }

    func undo(_ reminder: Reminder, occurrence: Date) {
        reminderStore.clearLog(for: reminder, occurrence: occurrence)
        notifications.removeNotifications(reminderID: reminder.uuid, occurrence: occurrence)
    }

    func toggleCompletion(_ occurrence: ReminderOccurrence) {
        if occurrence.isDone {
            undo(occurrence.reminder, occurrence: occurrence.date)
        } else {
            complete(occurrence.reminder, occurrence: occurrence.date)
        }
    }

    // MARK: Habits

    func newHabit() {
        habitEditor = HabitEditorRequest(habit: nil, draft: HabitDraft())
    }

    func edit(_ habit: Habit) {
        habitEditor = HabitEditorRequest(habit: habit, draft: habit.draft)
    }

    func saveHabit(_ draft: HabitDraft, editing habit: Habit?) {
        habitStore.save(draft, editing: habit)
        showToast(habit == nil ? "Habit added" : "Habit updated")
    }

    func deleteHabit(_ habit: Habit) {
        habitStore.delete(habit)
        showToast("Habit deleted")
    }

    // MARK: Data

    func eraseAllData() {
        reminderStore.eraseAll()
        Task { await notifications.removeAllPending() }
        showToast("All data erased")
    }

    func loadSampleData() {
        SampleData.populate(container.mainContext)
        scheduleNotificationRefresh()
        showToast("Sample data loaded")
    }
}

extension AppModel {
    /// Shared in-memory model with sample data for SwiftUI previews.
    static let preview: AppModel = {
        let container = Persistence.makeContainer(inMemory: true).container
        SampleData.populate(container.mainContext)
        return AppModel(container: container, isPreview: true)
    }()
}

extension View {
    @MainActor
    func previewEnvironment() -> some View {
        environment(AppModel.preview)
            .modelContainer(AppModel.preview.container)
    }
}
