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

/// Lets the popup center build its views with the app model that owns it.
@MainActor
private final class PopupHost {
    weak var app: AppModel?
}

/// The buttons on a reminder popup.
enum PopupAnswer {
    case done, skip
    /// `nil` means the reminder's own snooze time.
    case snooze(Int?)
}

/// App-wide state and the single entry point for user actions. Views stay declarative and
/// call into this model; persistence lives in the stores, scheduling in the services.
@MainActor
@Observable
final class AppModel {
    var selection: SidebarItem? = .today
    var reminderEditor: ReminderEditorRequest?
    var habitEditor: HabitEditorRequest?
    var restoreRequest: RestoreRequest?
    var welcome: WelcomeRequest?
    @ObservationIgnored var aboutWindow: NSWindow?
    /// A newer release than this one, once a check has found it.
    var availableUpdate: ReleaseInfo?
    var isCheckingForUpdates = false
    @ObservationIgnored var updateWindow: NSWindow?
    @ObservationIgnored var updateTask: Task<Void, Never>?
    var toast: String?
    var storageError: String?

    let container: ModelContainer
    let notifications: NotificationService
    /// Dayglim's own reminder popups.
    let popups: ReminderPopupCenter
    let reminderStore: ReminderStore
    let habitStore: HabitStore
    let isPreview: Bool
    /// Debug-only demo run with in-memory sample data and no system notifications.
    let isDemo: Bool

    /// The menu bar companion, while it's turned on.
    @ObservationIgnored private(set) var menuBar: MenuBarController?
    @ObservationIgnored let hotKeys = HotKeyService()
    /// Whether macOS accepted the global shortcut (`false` if another app owns it).
    var shortcutRegistrationFailed = false
    /// The main window, while it's open. Registered by `RootView`.
    @ObservationIgnored private(set) weak var mainWindow: NSWindow?
    /// Opens a new main window; captured from SwiftUI's environment by `RootView`.
    @ObservationIgnored var openMainWindowAction: (() -> Void)?
    @ObservationIgnored private var closeObserver: NSObjectProtocol?

    /// Smart timing: why reminders are held right now, if they are.
    var holdReason: HoldReason?
    /// Reminders are paused until then, if you paused them.
    var pausedUntil: Date?
    @ObservationIgnored var pauseTask: Task<Void, Never>?
    /// The guided break on screen, if there is one.
    var breakSession: BreakSession?
    @ObservationIgnored var breakTask: Task<Void, Never>?
    @ObservationIgnored let breakScreen = BreakScreen()
    /// When the current stretch at the Mac began (since the last real break).
    var activeSince: Date?
    @ObservationIgnored private(set) var presence: PresenceMonitor?
    /// Publishes data for widgets and applies widget button presses.
    @ObservationIgnored private(set) var widgets: WidgetBridge?

    /// The running app's model, for Shortcuts and Siri actions (App Intents).
    static var shared: AppModel?
    /// Snoozes to schedule again from history: after a hold withdrew them, after changing how
    /// reminders are delivered, and at launch (popups aren't kept when Dayglim quits).
    @ObservationIgnored private var snoozesWithdrawn = true
    /// Missed reminders on their way after a hold.
    @ObservationIgnored private var pendingCatchUp: PendingCatchUp?
    @ObservationIgnored private var hidesFirstWindow = false
    /// The app under its old name, while it's still on this Mac.
    var oldCopy: URL?

    @ObservationIgnored private var refreshTask: Task<Void, Never>?
    @ObservationIgnored private var toastTask: Task<Void, Never>?
    @ObservationIgnored private var observers: [NSObjectProtocol] = []
    @ObservationIgnored private var hasStarted = false

    init(container: ModelContainer? = nil, isPreview: Bool = false, isDemo: Bool = false) {
        Prefs.register()
        let made: (container: ModelContainer, error: String?) = container.map { ($0, nil) } ?? Persistence.makeContainer()
        self.container = made.container
        self.isPreview = isPreview
        self.isDemo = isDemo
        self.notifications = NotificationService(isEnabled: !isPreview && !isDemo)
        let popupHost = PopupHost()
        self.popups = ReminderPopupCenter { center in
            guard let app = popupHost.app else { return AnyView(EmptyView()) }
            return AnyView(ReminderPopupStack(center: center).environment(app))
        }
        self.reminderStore = ReminderStore(context: made.container.mainContext)
        self.habitStore = HabitStore(context: made.container.mainContext)
        self.storageError = made.error

        reminderStore.onChange = { [weak self] in
            self?.scheduleNotificationRefresh()
            self?.menuBar?.refresh()
            self?.widgets?.scheduleRefresh()
        }
        habitStore.onChange = { [weak self] in
            self?.widgets?.scheduleRefresh()
            self?.habitsChanged()
        }
        hotKeys.onPress = { [weak self] in self?.shortcutPressed() }
        notifications.onAction = { [weak self] action in self?.handle(action) }
        notifications.onPresent = { [weak self] id, occurrence in
            self?.presentInApp(reminderID: id, occurrence: occurrence) ?? false
        }
        widgets = WidgetBridge(app: self)
        popups.shouldWait = { [weak self] late in self?.shouldPopupWait(overdueBy: late) ?? false }
        popups.onLook = { [weak self] in self?.clearLeftoverNotifications() }
        popups.onDue = { [weak self] items in
            self?.popUp(items)
            // One from macOS would come this very moment, and not always before the look above.
            for seconds in [1.0, 3] {
                DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { self?.clearLeftoverNotifications() }
            }
        }
        notifications.showsOwnCards = { [weak self] in self?.usesPopups ?? false }
        popups.onShow = { [weak self] card in if let sound = card.sound { self?.play(sound) } }
        popupHost.app = self
    }

    private var defaults: UserDefaults { .standard }

    // MARK: Lifecycle

    func start() {
        guard !hasStarted, !isPreview else { return }
        hasStarted = true
        if !isDemo { chooseHowToRemind() }
        applyAppearance()
        restorePause()
        applyMenuBarSettings()
        applyShortcut()
        startPresenceMonitoring()
        widgets?.start(writes: !isDemo)
        guard !isDemo else { return }
        lookForOldCopy()
        SoundService.shared.installNotificationSounds()
        runAutomaticBackupIfDue()
        showWelcomeIfNeeded()
        startAutomaticUpdateChecks()

        Task {
            // Popups first: they need nothing from macOS, so they never wait for its answer.
            if usesPopups { await rescheduleNow() }
            await notifications.refreshAuthorization()
            guard !usesPopups else { return }
            if !reminderStore.allReminders().isEmpty { await requestAuthorizationIfNeeded() }
            await rescheduleNow()
        }

        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: .NSCalendarDayChanged, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in
                self?.runAutomaticBackupIfDue()
                self?.scheduleNotificationRefresh()
                self?.menuBar?.refresh()
                self?.widgets?.scheduleRefresh()
            }
        })
        observers.append(center.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in
                self?.lookForOldCopy()
                self?.widgets?.processInbox()
                self?.scheduleNotificationRefresh()
                self?.checkForUpdatesOnOpening()
                await self?.notifications.refreshAuthorization()
            }
        })
        observers.append(NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didLaunchApplicationNotification, object: nil, queue: .main) { [weak self] note in
            let opened = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            guard opened?.bundleIdentifier == Bundle.main.bundleIdentifier else { return }
            Task { @MainActor in
                OldCopy.quitOlder()
                self?.scheduleNotificationRefresh()
            }
        })
        observers.append(NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in
                self?.scheduleNotificationRefresh()
                self?.menuBar?.refresh()
                self?.widgets?.scheduleRefresh()
            }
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

    // MARK: Menu bar, Dock and windows

    /// The Dock icon can only be hidden while the menu bar item is shown; otherwise Dayglim
    /// would have no visible way back in.
    private var showsDockIcon: Bool {
        defaults.bool(forKey: Prefs.showInDock) || !defaults.bool(forKey: Prefs.showMenuBarItem)
    }

    /// Called before launch finishes, so a menu-bar-only Dayglim never shows a Dock icon. Its
    /// main window is still created (Open Dayglim needs it) but kept hidden.
    func prepareForLaunch() {
        hidesFirstWindow = !showsDockIcon
        NSApp.setActivationPolicy(showsDockIcon ? .regular : .accessory)
    }

    /// Applies the menu bar and Dock preferences. Safe to call repeatedly.
    func applyMenuBarSettings() {
        guard !isPreview else { return }
        if defaults.bool(forKey: Prefs.showMenuBarItem) {
            if menuBar == nil { menuBar = MenuBarController(app: self) } else { menuBar?.redraw() }
        } else {
            menuBar?.invalidate()
            menuBar = nil
        }
        applyActivationPolicy()
    }

    private func applyActivationPolicy() {
        let policy: NSApplication.ActivationPolicy = showsDockIcon ? .regular : .accessory
        guard NSApp.activationPolicy() != policy else { return }
        let bringWindowBack = isMainWindowVisible
        NSApp.setActivationPolicy(policy)
        // Changing the policy deactivates the app; bring back the window that made the change.
        if bringWindowBack {
            DispatchQueue.main.async { [weak self] in
                NSApp.activate()
                self?.mainWindow?.makeKeyAndOrderFront(nil)
            }
        }
    }

    /// Registers the saved global shortcut, or removes it when turned off.
    func applyShortcut() {
        guard !isPreview else { return }
        let combo = Prefs.shortcut(from: defaults)
        shortcutRegistrationFailed = !hotKeys.register(combo)
    }

    /// Lets the shortcut recorder see the current combination instead of the hot key firing.
    func suspendShortcut() {
        hotKeys.unregister()
    }

    private func shortcutPressed() {
        if let menuBar {
            menuBar.togglePanel()
        } else if NSApp.isActive, mainWindow?.isKeyWindow == true {
            NSApp.hide(nil)
        } else {
            showMainWindow()
        }
    }

    /// Brings the main window forward, opening it if it was closed.
    func showMainWindow(selecting item: SidebarItem? = nil) {
        if let item { selection = item }
        menuBar?.closePanel()
        NSApp.activate()
        if let window = mainWindow {
            window.alphaValue = 1
            if window.isMiniaturized { window.deminiaturize(nil) }
            window.makeKeyAndOrderFront(nil)
        } else {
            openMainWindowAction?()
        }
    }

    /// Called by `RootView` once its window exists.
    func registerMainWindow(_ window: NSWindow) {
        guard mainWindow !== window else { return }
        mainWindow = window
        if let closeObserver { NotificationCenter.default.removeObserver(closeObserver) }
        closeObserver = NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: window,
                                                               queue: .main) { [weak self] _ in
            Task { @MainActor in self?.mainWindow = nil }
        }
        if hidesFirstWindow {
            // Keep the window but out of sight, so "Open Dayglim" can show it instantly.
            hidesFirstWindow = false
            window.alphaValue = 0
            DispatchQueue.main.async { window.orderOut(nil) }
            // SwiftUI may order the window in again while launch finishes; hide it again
            // unless it has been shown on purpose since (which restores full opacity).
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
                if window.alphaValue == 0 { window.orderOut(nil) }
            }
        }
    }

    private var isMainWindowVisible: Bool {
        guard let window = mainWindow else { return false }
        return window.isVisible && !window.isMiniaturized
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
        guard !usesPopups, defaults.bool(forKey: Prefs.notificationsEnabled),
              notifications.authorizationStatus == .notDetermined else { return }
        await notifications.requestAuthorization()
    }

    /// Dayglim's own popups, which need nothing from macOS.
    private var usesPopups: Bool { Prefs.delivery(from: defaults) == .popup }

    private func clearLeftoverNotifications() {
        guard usesPopups else { return }
        Task { [weak self] in
            // Settings may have switched to macOS notifications in the meantime.
            guard let self, usesPopups else { return }
            await notifications.clearLeftovers()
        }
    }

    /// Called when Settings switches between Dayglim popups and macOS notifications.
    func deliveryChanged() async {
        snoozesWithdrawn = true
        await requestAuthorizationIfNeeded()
        await rescheduleNow()
    }

    /// Asks macOS for permission, then plans notifications straight away.
    func allowNotifications() async {
        if notifications.authorizationStatus == .notDetermined {
            await notifications.requestAuthorization()
        }
        await rescheduleNow()
    }

    /// The button on the notification setup card.
    func fixNotifications(_ health: NotificationHealth) async {
        switch health {
        case .notAsked:
            await allowNotifications()
        case .offInApp:
            defaults.set(true, forKey: Prefs.notificationsEnabled)
            await rescheduleNow()
        case .denied, .silenced, .banners:
            NotificationService.openSystemSettings()
        case .ready:
            break
        }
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
            popups.removeAllPending()
            await notifications.removeAllPending()
            return
        }
        // Only one of the two ever has anything waiting. Popups are planned without waiting for
        // macOS, which can take its time to answer about notifications, or never answer.
        if usesPopups {
            planPopups()
            await notifications.clearLeftovers()
            return
        }
        popups.removeAllPending()
        if holdReason != nil {
            // Held: withdraw everything still waiting. It's planned again when the hold ends.
            snoozesWithdrawn = true
            await notifications.replaceScheduled(with: [])
            await notifications.removePending(prefix: NotificationPlanner.snoozePrefix)
            await notifications.removePending(prefix: NotificationService.catchUpPrefix)
            return
        }
        let plan = makePlan()
        await notifications.replaceScheduled(with: plan.occurrences)
        planWeeklySummary(from: plan.start)
        for snooze in takeWithdrawnSnoozes(from: plan.start) { await deliver(snooze) }
    }

    /// The same for Dayglim's own popups, all in one go.
    private func planPopups() {
        guard holdReason == nil else {
            // Held: take back everything except a reminder that was due before the hold and is
            // still waiting for a gap in typing.
            popups.removeUpcoming()
            snoozesWithdrawn = true
            return
        }
        let plan = makePlan()
        popups.replaceOccurrences(with: plan.occurrences.map(\.popupItem))
        planWeeklySummary(from: plan.start)
        for snooze in takeWithdrawnSnoozes(from: plan.start) { popups.add(snooze.popupItem) }
    }

    /// The coming week's reminders, from now or from when the pause ends.
    private func makePlan() -> (start: Date, occurrences: [NotificationRequestSpec]) {
        let now = Date()
        let planner = NotificationPlanner()
        let reminders = reminderStore.allReminders()
        let horizonEnd = Calendar.current.date(byAdding: .day, value: planner.horizonDays + 1, to: now) ?? now
        let handled = reminderStore.handledKeys(from: now.addingTimeInterval(-86_400), to: horizonEnd)
        // While paused, plan from the moment the pause ends.
        let start = max(now, pausedUntil ?? now)
        let plan = planner.plan(reminders: reminders.map(\.snapshot), handledKeys: handled,
                                quietHours: Prefs.quietHours(from: defaults), now: start,
                                isOff: { [off = offToday] in off.contains(Friend($0.category)) && Calendar.current.isDateInToday($1) })
        let byID = Dictionary(reminders.map { ($0.uuid, $0) }, uniquingKeysWith: { first, _ in first })
        return (start, plan.compactMap { planned in
            guard let reminder = byID[planned.reminderID] else { return nil }
            return spec(for: reminder, identifier: planned.identifier, occurrence: planned.date, fireDate: planned.date)
        })
    }

    /// Snoozes that were taken back and have to be scheduled again, from history.
    private func takeWithdrawnSnoozes(from start: Date) -> [NotificationRequestSpec] {
        guard snoozesWithdrawn else { return [] }
        snoozesWithdrawn = false
        let now = Date()
        return reminderStore.logs(from: now.addingTimeInterval(-86_400), to: now.addingTimeInterval(8 * 86_400)).compactMap { log in
            guard log.status == .snoozed, let until = log.snoozedUntil, until > start,
                  let reminder = log.reminder ?? reminderStore.reminder(with: log.reminderUUID) else { return nil }
            return spec(for: reminder,
                        identifier: NotificationPlanner.snoozeIdentifier(for: reminder.uuid, occurrence: log.occurrenceDate),
                        occurrence: log.occurrenceDate, fireDate: until)
        }
    }

    /// What popups are doing right now: the next one, or why there are none.
    var popupStatus: String {
        if let pauseText { return String(localized: "Reminders paused \(pauseText)") }
        if let holdReason { return String(localized: "Reminders on hold \(holdReason.phrase)") }
        if let quietText { return quietText }
        guard let next = popups.nextReminder, let reminder = next.reminderID.flatMap({ reminderStore.reminder(with: $0) }) else {
            return String(localized: "No popups in the next 7 days")
        }
        let time = Formatters.time(next.fireDate)
        let when = Calendar.current.isDateInToday(next.fireDate) ? time : "\(Formatters.shortDate(next.fireDate)), \(time)"
        return String(localized: "Next popup: \(reminder.title), \(when)")
    }

    /// Takes back every snooze and catch-up that's waiting, then plans again from history.
    /// Used when a pause starts or ends.
    func withdrawSnoozes() {
        popups.removeAllPending()
        snoozesWithdrawn = true
        Task {
            await notifications.removePending(prefix: NotificationPlanner.snoozePrefix)
            await notifications.removePending(prefix: NotificationService.catchUpPrefix)
            await rescheduleNow()
        }
    }

    // MARK: Smart timing

    private func startPresenceMonitoring() {
        guard presence == nil else { return }
        let monitor = PresenceMonitor(settings: Prefs.smartTiming(from: defaults))
        monitor.onEvents = { [weak self] events in self?.handlePresence(events) }
        monitor.onUpdate = { [weak self] in self?.syncPresence() }
        presence = monitor
        monitor.start()
    }

    /// Re-reads the Smart Timing settings (called from Settings).
    func applySmartTimingSettings() {
        presence?.update(settings: Prefs.smartTiming(from: defaults))
    }

    private func syncPresence() {
        guard let tracker = presence?.tracker else { return }
        if holdReason != tracker.holdReason { holdReason = tracker.holdReason }
        if activeSince != tracker.activeSince { activeSince = tracker.activeSince }
    }

    private func handlePresence(_ events: [PresenceEvent]) {
        syncPresence()
        var endedHold: HoldPeriod?
        var endedBreak: BreakPeriod?
        var holdStateChanged = false
        for event in events {
            switch event {
            case .holdStarted, .holdChanged:
                holdStateChanged = true
            case .holdEnded(let period):
                endedHold = period
                holdStateChanged = true
            case .breakEnded(let period):
                endedBreak = period
            }
        }
        if endedBreak != nil { countBreak() }
        if endedHold != nil || endedBreak != nil { catchUp(after: endedHold, breakPeriod: endedBreak) }
        if holdStateChanged {
            menuBar?.redraw()
            updatePopupVisibility()
            scheduleNotificationRefresh()
        }
    }

    /// After a hold or a break: log break reminders that the time away satisfied, and send
    /// a notification for each other reminder that came due (or one summary, if chosen),
    /// a minute after you're back.
    private func catchUp(after ended: HoldPeriod?, breakPeriod: BreakPeriod?) {
        // Coming back for less than a minute shows nothing, so cover the hold before it too.
        let hold = ended.map { pendingCatchUp?.extending($0) ?? $0 }
        if hold != nil { pendingCatchUp = nil }
        guard let earliest = [hold?.start, breakPeriod?.start].compactMap({ $0 }).min() else { return }
        let settings = Prefs.smartTiming(from: defaults)
        let now = Date()
        // Reach back far enough to see snoozes that came due, and forward for break reminders
        // due again too soon after the break.
        let from = max(earliest, now.addingTimeInterval(-86_400)).addingTimeInterval(-2 * 3600)
        let to = now.addingTimeInterval(4 * 3600)
        let occurrences = OccurrenceBuilder.occurrences(from: from, to: to, reminders: reminderStore.allReminders(),
                                                        logs: reminderStore.logs(from: from, to: to))
        let candidates = occurrences.map { occurrence in
            let schedule = occurrence.reminder.schedule
            return CatchUpCandidate(key: occurrence.id, reminderID: occurrence.reminder.uuid,
                                    title: occurrence.reminder.title, category: occurrence.reminder.category,
                                    intervalMinutes: schedule.kind == .interval ? schedule.intervalMinutes : nil,
                                    date: occurrence.date, snoozedUntil: occurrence.snoozedUntil,
                                    isResolved: occurrence.isResolved)
        }
        let plan = CatchUpPlanner.plan(candidates: candidates, hold: hold, breakPeriod: breakPeriod, settings: settings)
        let byKey = Dictionary(occurrences.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        for candidate in plan.autoComplete {
            guard let occurrence = byKey[candidate.key] else { continue }
            if keepsReport {
                complete(occurrence.reminder, occurrence: occurrence.date)
            } else if occurrence.dueDate > now {
                // Without a report nothing is written down, but one that a break just took care
                // of still doesn't come straight after it.
                skip(occurrence.reminder, occurrence: occurrence.date)
            }
        }
        let missed = plan.summarize.filter { !offToday.contains(Friend($0.category)) }
        guard let hold, !missed.isEmpty, !isDemo, !isPaused, defaults.bool(forKey: Prefs.notificationsEnabled) else { return }
        let last = settings.catchUp == .each ? Double(missed.count - 1) * 2 : 0
        pendingCatchUp = PendingCatchUp(since: hold.start, due: now.addingTimeInterval(SmartTimingSettings.catchUpDelay + last))
        if settings.catchUp == .each {
            // One popup or notification per missed reminder, each leaving by itself, a minute after
            // you're back. They use the snooze identifier, so acting in the app removes them
            // and the next reschedule leaves them alone.
            for (index, candidate) in missed.enumerated() {
                guard let occurrence = byKey[candidate.key] else { continue }
                let request = spec(for: occurrence.reminder,
                                   identifier: NotificationPlanner.snoozeIdentifier(for: occurrence.reminder.uuid,
                                                                                    occurrence: occurrence.date),
                                   occurrence: occurrence.date,
                                   fireDate: now.addingTimeInterval(SmartTimingSettings.catchUpDelay + Double(index) * 2))
                Task { await deliver(request) }
            }
            return
        }
        let text = CatchUpPlanner.summary(for: missed, reason: hold.reason)
        if usesPopups {
            // One summary at a time: a newer one replaces any still waiting.
            popups.add(PopupItem(identifier: NotificationService.catchUpPrefix, reminderID: nil, occurrence: now,
                                 fireDate: now.addingTimeInterval(SmartTimingSettings.catchUpDelay),
                                 title: text.title, body: text.body))
            return
        }
        let sound = defaults.bool(forKey: Prefs.soundsEnabled)
            ? (ReminderSound.saved(defaults.string(forKey: Prefs.defaultSound)) ?? .system) : nil
        Task {
            await notifications.scheduleCatchUpSummary(title: text.title, body: text.body,
                                                       after: SmartTimingSettings.catchUpDelay, sound: sound)
        }
    }

    private func spec(for reminder: Reminder, identifier: String, occurrence: Date, fireDate: Date) -> NotificationRequestSpec {
        NotificationRequestSpec(identifier: identifier, reminderID: reminder.uuid, occurrence: occurrence,
                                fireDate: fireDate, title: reminder.title, body: reminder.notificationBody,
                                category: reminder.category,
                                sound: defaults.bool(forKey: Prefs.soundsEnabled) ? reminder.sound : nil)
    }

    private func deliver(_ spec: NotificationRequestSpec) async {
        // Due during a pause: it stays on Today instead.
        if isPaused, let pausedUntil, spec.fireDate <= pausedUntil { return }
        if usesPopups { popups.add(spec.popupItem) } else { await notifications.scheduleOneOff(spec) }
    }

    private func handle(_ action: NotificationAction) {
        switch action {
        case let .complete(id, occurrence):
            if let reminder = reminderStore.reminder(with: id) { complete(reminder, occurrence: occurrence) }
        case let .snooze(id, occurrence):
            if let reminder = reminderStore.reminder(with: id) { snooze(reminder, occurrence: occurrence) }
        case let .skip(id, occurrence):
            if let reminder = reminderStore.reminder(with: id) { skip(reminder, occurrence: occurrence) }
        case let .open(id, occurrence):
            // Clicking the notification itself: open Dayglim on that reminder, with all its buttons.
            showMainWindow(selecting: .today)
            if let reminder = reminderStore.reminder(with: id), !isResolved(reminder, occurrence: occurrence) {
                showAlert(for: reminder, occurrence: occurrence)
            }
        case .openToday:
            showMainWindow(selecting: .today)
        case .openInsights:
            showMainWindow(selecting: keepsReport ? .insights : .today)
        }
    }

    /// Done or skipped already (a snooze still counts as open).
    private func isResolved(_ reminder: Reminder, occurrence: Date) -> Bool {
        reminderStore.logs(from: occurrence.addingTimeInterval(-1), to: occurrence.addingTimeInterval(1)).contains {
            $0.reminderUUID == reminder.uuid && $0.status != .snoozed
        }
    }

    private func presentInApp(reminderID: UUID, occurrence: Date) -> Bool {
        // In-app alerts appear in the main window; with only the menu bar panel open, the
        // system banner (with its Done, Snooze and Skip buttons) is the better place.
        guard defaults.bool(forKey: Prefs.inAppAlerts), NSApp.isActive, isMainWindowVisible,
              let reminder = reminderStore.reminder(with: reminderID) else { return false }
        showAlert(for: reminder, occurrence: occurrence)
        return true
    }

    // MARK: Popups

    /// Reminders that have just come due.
    private func popUp(_ items: [PopupItem]) {
        // Due during a hold: the catch-up afterwards covers it.
        guard holdReason == nil, !isPaused, defaults.bool(forKey: Prefs.notificationsEnabled) else { return }
        var cards: [PopupCard] = []
        for item in items {
            if item.identifier.hasPrefix(Self.weeklyPrefix) {
                defaults.set(Date(), forKey: Prefs.lastWeeklySummary)
                guard var card = weeklyCard() else { continue }
                if !usesPopups {
                    Task { await notifications.showWeeklySummary(title: card.title, body: card.body,
                                                                 sound: defaults.bool(forKey: Prefs.soundsEnabled) ? defaultSound : nil) }
                } else {
                    card.sound = defaultSound
                    cards.append(card)
                }
            } else if let id = item.reminderID {
                guard let reminder = reminderStore.reminder(with: id), reminder.isEnabled,
                      !offToday.contains(reminder.friend), !isResolved(reminder, occurrence: item.occurrence) else { continue }
                cards.append(card(for: reminder, occurrence: item.occurrence))
            } else {
                cards.append(PopupCard(occurrence: item.occurrence, title: item.title, body: item.body,
                                       category: .mentalWellness, animation: animation(defaultAnimation), sound: defaultSound))
            }
        }
        for card in cards.inTurn { popups.present(card) }
        menuBar?.refresh()
        // Tops up the rolling plan, which holds a limited number of reminders.
        scheduleNotificationRefresh()
    }

    private func card(for reminder: Reminder, occurrence: Date) -> PopupCard {
        PopupCard(reminderID: reminder.uuid, occurrence: occurrence, title: reminder.title,
                  body: reminder.notificationBody, category: reminder.category,
                  snoozeMinutes: reminder.snoozeMinutes, animation: animation(reminder.animation),
                  waitsForAnswer: reminder.waitsForAnswer, sound: reminder.sound)
    }

    private var defaultSound: ReminderSound {
        ReminderSound.saved(defaults.string(forKey: Prefs.defaultSound)) ?? .system
    }

    private var defaultAnimation: AlertAnimation {
        AlertAnimation(rawValue: defaults.string(forKey: Prefs.defaultAnimation) ?? "") ?? .gentle
    }

    private func animation(_ animation: AlertAnimation) -> AlertAnimation {
        defaults.bool(forKey: Prefs.animationsEnabled) ? animation : .none
    }

    private func play(_ sound: ReminderSound) {
        guard defaults.bool(forKey: Prefs.soundsEnabled) else { return }
        SoundService.shared.play(sound, volume: defaults.double(forKey: Prefs.soundVolume))
    }

    func playDefaultSound() { play(defaultSound) }

    /// Pops up a reminder now.
    func showAlert(for reminder: Reminder, occurrence: Date) {
        popups.present(card(for: reminder, occurrence: occurrence))
    }

    /// Calls a reminder's card up now, just to see it.
    func showNow(_ reminder: Reminder) {
        popups.dismiss { $0.isPreview }
        var sample = self.card(for: reminder, occurrence: Date())
        sample.isPreview = true
        popups.present(sample)
    }

    /// Changes what's on screen after a change in Settings, with a sample to show it.
    func popupLayoutChanged() {
        popups.apply(Prefs.popupLayout(from: defaults))
        if popups.shown?.isPreview ?? true { previewPopup(quietly: true) }
    }

    /// Pops up a sample, from Settings and the welcome.
    func previewPopup(animation style: AlertAnimation? = nil, quietly: Bool = false) {
        let card = PopupCard(occurrence: Date(), title: String(localized: "Drink a glass of water"),
                             body: keepsReport ? String(localized: "Reminders look like this. Answer, or let them go.")
                                 : String(localized: "Reminders look like this. They leave by themselves."),
                             category: .hydration, animation: animation(style ?? defaultAnimation), isPreview: true,
                             sound: quietly ? nil : baseDraft(category: .hydration).sound)
        popups.present(card)
    }

    func answer(_ card: PopupCard, _ answer: PopupAnswer) {
        popups.dismiss(card)
        guard !card.isPreview, let id = card.reminderID, let reminder = reminderStore.reminder(with: id) else { return }
        switch answer {
        case .done: complete(reminder, occurrence: card.occurrence)
        case .skip: skip(reminder, occurrence: card.occurrence)
        case .snooze(let minutes): snooze(reminder, occurrence: card.occurrence, minutes: minutes)
        }
    }

    func sendTestNotification() async {
        guard !usesPopups else { return previewPopup() }
        if notifications.authorizationStatus == .notDetermined { await notifications.requestAuthorization() }
        await notifications.sendTestNotification(sound: defaults.bool(forKey: Prefs.soundsEnabled) ? defaultSound : nil)
    }

    // MARK: Reminders

    private func baseDraft(category: ReminderCategory? = nil, day: Date = Date()) -> ReminderDraft {
        let fallback = ReminderCategory(rawValue: defaults.string(forKey: Prefs.defaultCategory) ?? "") ?? .hydration
        return ReminderDraft(category: category ?? fallback, day: day,
                             snoozeMinutes: max(defaults.integer(forKey: Prefs.defaultSnooze), 1),
                             sound: ReminderSound.saved(defaults.string(forKey: Prefs.defaultSound)) ?? .glass,
                             alertAnimation: AlertAnimation(rawValue: defaults.string(forKey: Prefs.defaultAnimation) ?? "") ?? .gentle)
    }

    func newReminder(category: ReminderCategory? = nil, day: Date = Date(), template: ReminderTemplate? = nil) {
        var draft = baseDraft(category: category ?? template?.category, day: day)
        if let template { draft.apply(template) }
        reminderEditor = ReminderEditorRequest(reminder: nil, draft: draft)
    }

    func edit(_ reminder: Reminder) {
        var draft = reminder.draft
        draft.defaultSound = defaultSound
        reminderEditor = ReminderEditorRequest(reminder: reminder, draft: draft)
    }

    func saveReminder(_ draft: ReminderDraft, editing reminder: Reminder?) {
        reminderStore.save(draft, editing: reminder)
        showToast(reminder == nil ? String(localized: "Reminder added") : String(localized: "Reminder updated"))
        Task { await requestAuthorizationIfNeeded() }
    }

    func deleteReminder(_ reminder: Reminder) {
        let id = reminder.uuid
        reminderStore.delete(reminder)
        popups.removeAll(for: id)
        Task { await notifications.removeAll(for: id) }
        showToast(String(localized: "Reminder deleted"))
    }

    func setEnabled(_ enabled: Bool, for reminder: Reminder) {
        reminderStore.setEnabled(enabled, for: reminder)
    }

    func duplicate(_ reminder: Reminder) {
        reminderStore.duplicate(reminder)
        showToast(String(localized: "Reminder duplicated"))
    }

    /// Adds the chosen starter reminders from the welcome. Returns how many were added.
    @discardableResult
    func addReminders(from templates: [ReminderTemplate]) -> Int {
        guard !templates.isEmpty else { return 0 }
        let added = reminderStore.addRecommended(defaults: baseDraft(), templates: templates)
        scheduleNotificationRefresh()
        return added
    }

    func addRecommendedReminders() {
        let added = reminderStore.addRecommended(defaults: baseDraft())
        showToast(added == 0 ? String(localized: "Recommended reminders are already added") : String(localized: "Added \(added) reminders"))
        Task { await requestAuthorizationIfNeeded() }
    }

    // MARK: Occurrence actions

    /// Answered: takes its popup or notification away, wherever the answer came from.
    private func withdraw(_ reminder: Reminder, occurrence: Date) {
        popups.remove(reminderID: reminder.uuid, occurrence: occurrence)
        notifications.removeNotifications(reminderID: reminder.uuid, occurrence: occurrence)
    }

    func complete(_ reminder: Reminder, occurrence: Date) {
        reminderStore.log(.completed, reminder: reminder, occurrence: occurrence)
        withdraw(reminder, occurrence: occurrence)
    }

    func skip(_ reminder: Reminder, occurrence: Date) {
        reminderStore.log(.skipped, reminder: reminder, occurrence: occurrence)
        withdraw(reminder, occurrence: occurrence)
    }

    func snooze(_ reminder: Reminder, occurrence: Date, minutes: Int? = nil) {
        let duration = max(minutes ?? reminder.snoozeMinutes, 1)
        let until = Date().addingTimeInterval(Double(duration) * 60)
        reminderStore.log(.snoozed, reminder: reminder, occurrence: occurrence, snoozedUntil: until)
        withdraw(reminder, occurrence: occurrence)
        guard defaults.bool(forKey: Prefs.notificationsEnabled) else { return }
        let request = spec(for: reminder,
                           identifier: NotificationPlanner.snoozeIdentifier(for: reminder.uuid, occurrence: occurrence),
                           occurrence: occurrence, fireDate: until)
        Task { await deliver(request) }
        showToast(String(localized: "Snoozed for \(Formatters.duration(minutes: duration))"))
    }

    /// Moves one that's still to come, or that's here, to later than it was.
    func postpone(_ occurrence: ReminderOccurrence, minutes: Int) {
        let reminder = occurrence.reminder
        let until = max(occurrence.dueDate, Date()).addingTimeInterval(Double(minutes) * 60)
        reminderStore.log(.snoozed, reminder: reminder, occurrence: occurrence.date, snoozedUntil: until)
        withdraw(reminder, occurrence: occurrence.date)
        showToast(String(localized: "Moved to \(Formatters.time(until))"))
        guard defaults.bool(forKey: Prefs.notificationsEnabled) else { return }
        let request = spec(for: reminder,
                           identifier: NotificationPlanner.snoozeIdentifier(for: reminder.uuid, occurrence: occurrence.date),
                           occurrence: occurrence.date, fireDate: until)
        Task { await deliver(request) }
    }

    func skipAhead(_ occurrence: ReminderOccurrence) {
        skip(occurrence.reminder, occurrence: occurrence.date)
        showToast(String(localized: "Skipped the one at \(Formatters.time(occurrence.dueDate))"))
    }

    func undo(_ reminder: Reminder, occurrence: Date) {
        reminderStore.clearLog(for: reminder, occurrence: occurrence)
        withdraw(reminder, occurrence: occurrence)
    }

    func toggleCompletion(_ occurrence: ReminderOccurrence) {
        if occurrence.isDone {
            undo(occurrence.reminder, occurrence: occurrence.date)
        } else if occurrence.canAct(at: Date()) {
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
        showToast(habit == nil ? String(localized: "Habit added") : String(localized: "Habit updated"))
    }

    func deleteHabit(_ habit: Habit) {
        habitStore.delete(habit)
        showToast(String(localized: "Habit deleted"))
    }

    // MARK: Data

    func eraseAllData() {
        reminderStore.eraseAll()
        popups.removeAllPending()
        popups.dismissAll()
        Task { await notifications.removeAllPending() }
        showToast(String(localized: "All data erased"))
    }

    /// The model for a real launch (or, in Debug builds, a `--demo` run with sample data).
    static func forLaunch() -> AppModel {
        let model = makeForLaunch()
        shared = model
        return model
    }

    private static func makeForLaunch() -> AppModel {
        #if DEBUG
        LaunchOptions.applyOverrides()
        if LaunchOptions.isDemo {
            let container = Persistence.makeContainer(inMemory: true).container
            SampleData.populate(container.mainContext)
            return AppModel(container: container, isDemo: true)
        }
        if LaunchOptions.checksSchedule {
            return AppModel(container: Persistence.makeContainer(inMemory: true).container)
        }
        #endif
        Relauncher.waitForPreviousInstance()
        OldCopy.quit()
        return AppModel()
    }

    /// Opens a `dayglim://` link: from a widget, Shortcuts or `open` in Terminal.
    func open(_ link: DeepLink) {
        switch link {
        case .today: showMainWindow(selecting: .today)
        case .habits: showMainWindow(selecting: .habits)
        case .schedule: showMainWindow(selecting: .schedule)
        case .insights: showMainWindow(selecting: keepsReport ? .insights : .today)
        case .settings: showMainWindow(selecting: .settings)
        case .newReminder:
            showMainWindow()
            newReminder()
        }
    }

    func loadSampleData() {
        SampleData.populate(container.mainContext)
        scheduleNotificationRefresh()
        showToast(String(localized: "Sample data loaded"))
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
