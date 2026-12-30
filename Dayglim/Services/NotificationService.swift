import AppKit
import UserNotifications
import OSLog

/// Everything needed to schedule one system notification.
struct NotificationRequestSpec {
    let identifier: String
    let reminderID: UUID
    let occurrence: Date
    let fireDate: Date
    let title: String
    let body: String
    let category: ReminderCategory
    let sound: ReminderSound?

    /// The same thing for Dayglim's own popups.
    var popupItem: PopupItem {
        PopupItem(identifier: identifier, reminderID: reminderID, occurrence: occurrence, fireDate: fireDate)
    }
}

enum NotificationAction {
    case complete(UUID, Date)
    case snooze(UUID, Date)
    case skip(UUID, Date)
    case open(UUID, Date)
    /// A catch-up summary was clicked.
    case openToday
    /// The weekly summary was clicked.
    case openInsights
}

/// Wraps `UNUserNotificationCenter`: authorization, scheduling, actions and delivery callbacks.
final class NotificationService: NSObject, ObservableObject, UNUserNotificationCenterDelegate {
    static let categoryIdentifier = "DAILYOS_REMINDER"
    static let completeActionIdentifier = "DAILYOS_COMPLETE"
    static let snoozeActionIdentifier = "DAILYOS_SNOOZE"
    static let skipActionIdentifier = "DAILYOS_SKIP"
    private static let testPrefix = "test."
    static let catchUpPrefix = "catchup."
    static let weeklyIdentifier = "weekly.summary"

    @Published private(set) var authorizationStatus: UNAuthorizationStatus = .notDetermined
    @Published private(set) var pendingCount = 0
    /// Banners slide away; alerts (Persistent) stay until the user chooses.
    @Published private(set) var alertStyle: UNAlertStyle = .alert

    /// Called on the main actor when the user acts on a delivered notification.
    var onAction: (@MainActor (NotificationAction) -> Void)?
    /// Called on the main actor when a notification arrives while Dayglim is frontmost.
    /// Return `true` if the alert was shown in-app so the system banner is suppressed.
    var onPresent: (@MainActor (UUID, Date) -> Bool)?

    /// Whether Dayglim shows its own cards. A reminder macOS brings then is a leftover, and stays away.
    var showsOwnCards: (@MainActor () -> Bool)?

    private let center: UNUserNotificationCenter?
    private let sounds: SoundService
    private let logger = Logger(subsystem: "com.dailyos.DailyOS", category: "Notifications")

    /// - Parameter isEnabled: `false` in SwiftUI previews, where the notification center is unavailable.
    init(isEnabled: Bool, sounds: SoundService = .shared) {
        self.center = isEnabled ? UNUserNotificationCenter.current() : nil
        self.sounds = sounds
        super.init()
        guard let center else { return }
        center.delegate = self
        let complete = UNNotificationAction(identifier: Self.completeActionIdentifier, title: String(localized: "Done"), options: [],
                                            icon: UNNotificationActionIcon(systemImageName: "checkmark.circle"))
        let snooze = UNNotificationAction(identifier: Self.snoozeActionIdentifier, title: String(localized: "Snooze"), options: [],
                                          icon: UNNotificationActionIcon(systemImageName: "zzz"))
        let skip = UNNotificationAction(identifier: Self.skipActionIdentifier, title: String(localized: "Skip"), options: [],
                                        icon: UNNotificationActionIcon(systemImageName: "forward"))
        // Dismissing a notification without choosing is reported too, so it stays on Today as due.
        let category = UNNotificationCategory(identifier: Self.categoryIdentifier, actions: [complete, snooze, skip],
                                              intentIdentifiers: [], options: [])
        center.setNotificationCategories([category])
    }

    var isAuthorized: Bool {
        authorizationStatus == .authorized || authorizationStatus == .provisional
    }

    // MARK: Authorization

    @MainActor
    func refreshAuthorization() async {
        guard let center else { return }
        let settings = await center.notificationSettings()
        authorizationStatus = settings.authorizationStatus
        alertStyle = settings.alertStyle
        await refreshPendingCount()
    }

    @MainActor @discardableResult
    func requestAuthorization() async -> Bool {
        guard let center else { return false }
        do {
            let granted = try await center.requestAuthorization(options: [.alert, .sound, .badge])
            await refreshAuthorization()
            return granted
        } catch {
            logger.error("Authorization failed: \(error.localizedDescription, privacy: .public)")
            await refreshAuthorization()
            return false
        }
    }

    static func openSystemSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension") {
            NSWorkspace.shared.open(url)
        }
    }

    // MARK: Scheduling

    /// Replaces all planned occurrence notifications with `specs`. Snoozes are left alone.
    @MainActor
    func replaceScheduled(with specs: [NotificationRequestSpec]) async {
        guard let center else { return }
        let pending = await center.pendingNotificationRequests()
        let wanted = Set(specs.map(\.identifier))
        let stale = pending.map(\.identifier).filter {
            $0.hasPrefix(NotificationPlanner.occurrencePrefix) && !wanted.contains($0)
        }
        center.removePendingNotificationRequests(withIdentifiers: stale)
        for spec in specs {
            do {
                try await center.add(makeRequest(spec, relative: false))
            } catch {
                logger.error("Couldn't schedule \(spec.identifier, privacy: .public): \(error.localizedDescription, privacy: .public)")
            }
        }
        await refreshPendingCount()
    }

    @MainActor
    func scheduleOneOff(_ spec: NotificationRequestSpec) async {
        guard let center else { return }
        do {
            try await center.add(makeRequest(spec, relative: true))
        } catch {
            logger.error("Couldn't schedule \(spec.identifier, privacy: .public): \(error.localizedDescription, privacy: .public)")
        }
        await refreshPendingCount()
    }

    /// Sends a real notification a few seconds from now so the user can check their setup.
    @MainActor
    func sendTestNotification(sound: ReminderSound?) async {
        let spec = NotificationRequestSpec(identifier: Self.testPrefix + UUID().uuidString, reminderID: UUID(),
                                           occurrence: Date(), fireDate: Date().addingTimeInterval(5),
                                           title: String(localized: "Dayglim test notification"),
                                           body: String(localized: "Notifications are working. You can switch apps — it arrives in 5 seconds."),
                                           category: .hydration, sound: sound)
        await scheduleOneOff(spec)
    }

    /// Removes pending and delivered notifications for one occurrence (both planned and snoozed).
    func removeNotifications(reminderID: UUID, occurrence: Date) {
        guard let center else { return }
        let ids = [NotificationPlanner.identifier(for: reminderID, occurrence: occurrence),
                   NotificationPlanner.snoozeIdentifier(for: reminderID, occurrence: occurrence)]
        center.removePendingNotificationRequests(withIdentifiers: ids)
        center.removeDeliveredNotifications(withIdentifiers: ids)
    }

    /// Removes every notification belonging to a reminder (e.g. when it's deleted).
    @MainActor
    func removeAll(for reminderID: UUID) async {
        guard let center else { return }
        let marker = reminderID.uuidString
        let pending = await center.pendingNotificationRequests().map(\.identifier).filter { $0.contains(marker) }
        center.removePendingNotificationRequests(withIdentifiers: pending)
        let delivered = await center.deliveredNotifications().map(\.request.identifier).filter { $0.contains(marker) }
        center.removeDeliveredNotifications(withIdentifiers: delivered)
        await refreshPendingCount()
    }

    /// Removes pending notifications whose identifiers start with `prefix`.
    @MainActor
    func removePending(prefix: String) async {
        guard let center else { return }
        let ids = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix(prefix) }
        center.removePendingNotificationRequests(withIdentifiers: ids)
        await refreshPendingCount()
    }

    /// One gentle notification listing reminders missed during a hold. It has no Done or
    /// Snooze buttons; clicking it opens Today.
    @MainActor
    func scheduleCatchUpSummary(title: String, body: String, after delay: TimeInterval, sound: ReminderSound?) async {
        guard let center else { return }
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.threadIdentifier = "catchup"
        content.sound = sound.flatMap { sounds.notificationSound(for: $0) }
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, delay), repeats: false)
        // One summary at a time: a newer one replaces any still waiting.
        let pending = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix(Self.catchUpPrefix) }
        center.removePendingNotificationRequests(withIdentifiers: pending)
        do {
            try await center.add(UNNotificationRequest(identifier: Self.catchUpPrefix + UUID().uuidString,
                                                       content: content, trigger: trigger))
        } catch {
            logger.error("Couldn't schedule catch-up summary: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// Shows the weekly summary now, replacing last week's.
    @MainActor
    func showWeeklySummary(title: String, body: String, sound: ReminderSound?) async {
        guard let center else { return }
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = sound.flatMap { sounds.notificationSound(for: $0) }
        do {
            try await center.add(UNNotificationRequest(identifier: Self.weeklyIdentifier, content: content, trigger: nil))
        } catch {
            logger.error("Couldn't show the weekly summary: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// While Dayglim shows its own cards, macOS should have nothing of ours. An earlier version, or an
    /// older copy, planned a week ahead, and those can outlive it: takes back what's waiting and what's on screen.
    @MainActor
    func clearLeftovers() async {
        guard let center else { return }
        center.removeAllPendingNotificationRequests()
        let shown = await center.deliveredNotifications().map(\.request.identifier).filter(Self.isReminder)
        if !shown.isEmpty { center.removeDeliveredNotifications(withIdentifiers: shown) }
    }

    static func isReminder(_ identifier: String) -> Bool {
        [NotificationPlanner.occurrencePrefix, NotificationPlanner.snoozePrefix, catchUpPrefix].contains { identifier.hasPrefix($0) }
    }

    @MainActor
    func removeAllPending() async {
        center?.removeAllPendingNotificationRequests()
        await refreshPendingCount()
    }

    @MainActor
    private func refreshPendingCount() async {
        guard let center else { return }
        pendingCount = await center.pendingNotificationRequests().filter {
            !$0.identifier.hasPrefix(Self.testPrefix)
        }.count
    }

    private func makeRequest(_ spec: NotificationRequestSpec, relative: Bool) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = spec.title
        content.subtitle = spec.category.title
        content.body = spec.body
        content.categoryIdentifier = Self.categoryIdentifier
        content.threadIdentifier = spec.category.rawValue
        content.sound = spec.sound.flatMap { sounds.notificationSound(for: $0) }
        content.userInfo = ["reminderID": spec.reminderID.uuidString,
                            "occurrence": spec.occurrence.timeIntervalSince1970]

        let trigger: UNNotificationTrigger
        if relative {
            trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, spec.fireDate.timeIntervalSinceNow), repeats: false)
        } else {
            let components = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: spec.fireDate)
            trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
        }
        return UNNotificationRequest(identifier: spec.identifier, content: content, trigger: trigger)
    }

    private static func parse(_ info: [AnyHashable: Any]) -> (id: UUID, occurrence: Date)? {
        guard let raw = info["reminderID"] as? String, let id = UUID(uuidString: raw),
              let seconds = info["occurrence"] as? Double else { return nil }
        return (id, Date(timeIntervalSince1970: seconds))
    }

    // MARK: UNUserNotificationCenterDelegate

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        let parsed = Self.parse(notification.request.content.userInfo)
        let isReminder = Self.isReminder(notification.request.identifier)
        Task { @MainActor [weak self] in
            if isReminder, self?.showsOwnCards?() == true { return completionHandler([]) }
            var handled = false
            if let parsed, let onPresent = self?.onPresent {
                handled = onPresent(parsed.id, parsed.occurrence)
            }
            completionHandler(handled ? [.list] : [.banner, .list, .sound])
        }
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        let parsed = Self.parse(response.notification.request.content.userInfo)
        let actionIdentifier = response.actionIdentifier
        let isWeekly = response.notification.request.identifier == Self.weeklyIdentifier
        let isCatchUp = response.notification.request.identifier.hasPrefix(Self.catchUpPrefix)
        Task { @MainActor [weak self] in
            defer { completionHandler() }
            if isWeekly {
                self?.onAction?(.openInsights)
                return
            }
            if isCatchUp {
                self?.onAction?(.openToday)
                return
            }
            guard let parsed, let onAction = self?.onAction else { return }
            switch actionIdentifier {
            case Self.completeActionIdentifier:
                onAction(.complete(parsed.id, parsed.occurrence))
            case Self.snoozeActionIdentifier:
                onAction(.snooze(parsed.id, parsed.occurrence))
            case Self.skipActionIdentifier:
                onAction(.skip(parsed.id, parsed.occurrence))
            case UNNotificationDismissActionIdentifier:
                break
            default:
                onAction(.open(parsed.id, parsed.occurrence))
            }
        }
    }
}
