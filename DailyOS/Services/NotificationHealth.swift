import UserNotifications

/// Whether reminders can actually reach the user, from macOS's notification settings and
/// DailyOS's own switch. Notifications are DailyOS's main job, so anything but `.ready`
/// is shown on Today, in the menu bar panel and in Settings until it's fixed.
enum NotificationHealth: Equatable {
    /// Allowed, and alerts stay on screen until you choose.
    case ready
    /// macOS hasn't asked yet.
    case notAsked
    /// Blocked in System Settings → Notifications.
    case denied
    /// Allowed, but the alert style is None: nothing appears on screen.
    case silenced
    /// Settings → Notifications → Deliver notifications is off in DailyOS.
    case offInApp
    /// Works, but banners slide away after a few seconds.
    case banners

    static func evaluate(delivery: ReminderDelivery, status: UNAuthorizationStatus, alertStyle: UNAlertStyle,
                         enabledInApp: Bool) -> NotificationHealth {
        // DailyOS's own popups need nothing from macOS.
        if delivery == .popup { return enabledInApp ? .ready : .offInApp }
        switch status {
        case .notDetermined: return .notAsked
        case .denied: return .denied
        default: break
        }
        if !enabledInApp { return .offInApp }
        switch alertStyle {
        case .none: return .silenced
        case .banner: return .banners
        default: return .ready
        }
    }

    /// Reminders won't appear at all.
    var isBlocking: Bool {
        switch self {
        case .notAsked, .denied, .silenced, .offInApp: true
        case .ready, .banners: false
        }
    }

    var title: String {
        switch self {
        case .ready: "Notifications are ready"
        case .notAsked: "Allow notifications so DailyOS can remind you"
        case .denied: "Notifications are blocked"
        case .silenced: "DailyOS notifications are hidden"
        case .offInApp: "Reminders are turned off"
        case .banners: "Reminders disappear after a few seconds"
        }
    }

    var detail: String {
        switch self {
        case .ready: "Each reminder stays on screen until you choose Done, Snooze or Skip."
        case .notAsked: "Reminders arrive as notifications with Done, Snooze and Skip. Without them you'd only see reminders inside the app."
        case .denied: "macOS isn't showing DailyOS reminders. Turn on Allow Notifications for DailyOS in System Settings."
        case .silenced: "DailyOS is allowed, but its alert style is None. Choose Persistent in System Settings so reminders appear."
        case .offInApp: "Nothing pops up when a reminder is due. You'll only see it inside DailyOS."
        case .banners: "Set DailyOS's alert style to Persistent in System Settings, so each reminder waits until you choose Done, Snooze or Skip."
        }
    }

    var actionTitle: String? {
        switch self {
        case .ready: nil
        case .notAsked: "Allow Notifications"
        case .denied, .silenced, .banners: "Open Notification Settings"
        case .offInApp: "Turn On"
        }
    }

    var symbol: String {
        switch self {
        case .ready: "bell.badge.fill"
        case .notAsked: "bell"
        case .denied, .silenced, .offInApp: "bell.slash.fill"
        case .banners: "rectangle.on.rectangle"
        }
    }
}
