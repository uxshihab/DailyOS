import Foundation

enum ReminderSound: String, CaseIterable, Identifiable, Codable {
    case none, system, glass, ping, pop, purr, tink, hero, submarine, funk, bottle, blow

    var id: String { rawValue }

    var title: String {
        switch self {
        case .none: String(localized: "None")
        case .system: String(localized: "System Default")
        default: systemName ?? rawValue.capitalized
        }
    }

    /// Name of the matching file in /System/Library/Sounds (without extension).
    var systemName: String? {
        switch self {
        case .none, .system: nil
        case .glass: "Glass"
        case .ping: "Ping"
        case .pop: "Pop"
        case .purr: "Purr"
        case .tink: "Tink"
        case .hero: "Hero"
        case .submarine: "Submarine"
        case .funk: "Funk"
        case .bottle: "Bottle"
        case .blow: "Blow"
        }
    }

    /// A sound as it was saved. Version 1.3.0 also had water drops, whose place Bottle took.
    static func saved(_ raw: String?) -> ReminderSound? {
        raw == "drops" ? .bottle : raw.flatMap(ReminderSound.init(rawValue:))
    }
}

enum AlertAnimation: String, CaseIterable, Identifiable, Codable {
    case gentle, slide, bounce, pulse, none

    var id: String { rawValue }

    var title: String {
        switch self {
        case .gentle: String(localized: "Gentle fade")
        case .slide: String(localized: "Slide in")
        case .bounce: String(localized: "Bounce")
        case .pulse: String(localized: "Pulse")
        case .none: String(localized: "None")
        }
    }

    var detail: String {
        switch self {
        case .gentle: String(localized: "Drifts in softly and settles.")
        case .slide: String(localized: "Slides in from the edge of the screen.")
        case .bounce: String(localized: "Pops in with a playful spring.")
        case .pulse: String(localized: "Fades in, then the icon pulses until you respond.")
        case .none: String(localized: "Appears instantly without motion.")
        }
    }
}

enum AppearanceMode: String, CaseIterable, Identifiable {
    case system, light, dark

    var id: String { rawValue }
    var title: String {
        switch self {
        case .system: String(localized: "System")
        case .light: String(localized: "Light")
        case .dark: String(localized: "Dark")
        }
    }
}

/// A daily window during which Dayglim holds back notifications.
struct QuietHours: Equatable {
    var isEnabled: Bool
    var startMinutes: Int
    var endMinutes: Int

    static let disabled = QuietHours(isEnabled: false, startMinutes: 22 * 60, endMinutes: 7 * 60)

    func contains(_ date: Date, calendar: Calendar = .current) -> Bool {
        contains(minuteOfDay: calendar.minuteOfDay(for: date))
    }

    func contains(minuteOfDay minute: Int) -> Bool {
        guard isEnabled, startMinutes != endMinutes else { return false }
        if startMinutes < endMinutes {
            return minute >= startMinutes && minute < endMinutes
        }
        // Window wraps past midnight, e.g. 22:00–07:00.
        return minute >= startMinutes || minute < endMinutes
    }

    /// When the quiet hours going on at `now` end, or `nil` outside them.
    func end(after now: Date, calendar: Calendar = .current) -> Date? {
        guard contains(now, calendar: calendar) else { return nil }
        return calendar.nextDate(after: now, matching: DateComponents(hour: endMinutes / 60, minute: endMinutes % 60),
                                 matchingPolicy: .nextTime)
    }

    /// The quiet minutes of a day, from midnight: one stretch, or two when they run past it.
    var bands: [Range<Int>] {
        guard isEnabled, startMinutes != endMinutes else { return [] }
        return startMinutes < endMinutes ? [startMinutes..<endMinutes] : [0..<endMinutes, startMinutes..<1_500]
    }

    enum Coverage { case none, some, all }

    /// How many of a schedule's times fall in quiet hours, and so won't pop up.
    func coverage(of schedule: ReminderSchedule) -> Coverage {
        let times = schedule.minutesOfDay
        let quiet = times.filter { contains(minuteOfDay: $0) }.count
        return quiet == 0 ? .none : (quiet == times.count ? .all : .some)
    }
}

/// UserDefaults keys and defaults. Views use them with `@AppStorage`.
enum Prefs {
    static let userName = "userName"
    static let appearance = "appearance"
    static let showCompleted = "showCompletedInToday"
    static let showSidebarCounts = "showSidebarCounts"
    static let notificationsEnabled = "notificationsEnabled"
    /// Ticks, streaks and the Report page. Without it reminders only come and go, and nothing is counted.
    static let keepReport = "keepReport"
    /// How long a card stays before it leaves by itself.
    static let cardSeconds = "cardSeconds"
    /// Dayglim's own popup, or macOS notifications.
    static let reminderDelivery = "reminderDelivery"
    static let popupCorner = "popupCorner"
    static let popupSize = "popupSize"
    static let popupStyle = "popupStyle"
    static let inAppAlerts = "inAppAlerts"
    static let soundsEnabled = "soundsEnabled"
    static let defaultSound = "defaultSound"
    static let soundVolume = "soundVolume"
    static let animationsEnabled = "animationsEnabled"
    static let defaultAnimation = "defaultAnimation"
    static let defaultSnooze = "defaultSnoozeMinutes"
    static let defaultCategory = "defaultCategory"
    static let quietHoursEnabled = "quietHoursEnabled"
    static let quietStart = "quietHoursStart"
    static let quietEnd = "quietHoursEnd"
    static let showMenuBarItem = "showMenuBarItem"
    static let menuBarLabel = "menuBarLabel"
    static let showInDock = "showInDock"
    static let globalShortcutEnabled = "globalShortcutEnabled"
    static let globalShortcut = "globalShortcut"
    static let holdWhenAway = "holdWhenAway"
    static let awayMinutes = "awayMinutes"
    static let holdInFullScreen = "holdInFullScreen"
    static let holdWhileMirroring = "holdWhileMirroring"
    static let countAwayAsBreak = "countAwayAsBreak"
    static let breakMinutes = "breakMinutes"
    static let catchUpStyle = "catchUpStyle"
    static let waitWhileTyping = "waitWhileTyping"
    static let guidedBreaks = "guidedBreaks"
    static let eyeBreakSeconds = "eyeBreakSeconds"
    static let movementBreakSeconds = "movementBreakSeconds"
    static let weeklySummary = "weeklySummary"
    static let weeklySummaryDay = "weeklySummaryDay"
    static let weeklySummaryTime = "weeklySummaryTime"
    static let automaticBackups = "automaticBackups"
    static let exportRange = "exportRange"
    static let automaticUpdateChecks = "automaticUpdateChecks"
    /// Set once the first-launch welcome is finished or skipped. Not part of `defaults`,
    /// so backups don't carry it to another Mac.
    static let hasSeenWelcome = "hasSeenWelcome"
    /// "Not Now" on the tip to make alerts persistent.
    static let dismissedBannerTip = "dismissedBannerTip"
    /// `AppLanguage`. For this Mac, so backups don't carry it.
    static let language = "language"
    /// When a pause ends. For this Mac, so backups don't carry it.
    static let pausedUntil = "pausedUntil"
    /// When the last weekly summary was shown.
    static let lastWeeklySummary = "lastWeeklySummary"
    /// Friends who have the day off, and breaks taken today: see `DayNote`.
    static let offToday = "offToday"
    static let breaksToday = "breaksToday"
    /// Set for people who knew Dayglim before cards left by themselves, until they've read about it.
    static let explainsLeaving = "explainsLeaving"
    /// This copy opens at login in place of the one that was called DailyOS.
    static let renewedLoginItem = "renewedLoginItem"
    /// Update state for this Mac.
    static let lastUpdateCheck = "lastUpdateCheck"
    static let skippedUpdateVersion = "skippedUpdateVersion"
    static let remindUpdateVersion = "remindUpdateVersion"
    static let remindUpdateUntil = "remindUpdateUntil"

    static var defaults: [String: Any] {
        [
            userName: "",
            appearance: AppearanceMode.system.rawValue,
            showCompleted: true,
            showSidebarCounts: false,
            notificationsEnabled: true,
            keepReport: false,
            cardSeconds: 5,
            reminderDelivery: ReminderDelivery.popup.rawValue,
            popupCorner: PopupCorner.topRight.rawValue,
            popupSize: PopupSize.regular.rawValue,
            popupStyle: CardStyle.scene.rawValue,
            inAppAlerts: true,
            soundsEnabled: true,
            defaultSound: ReminderSound.glass.rawValue,
            soundVolume: 0.7,
            animationsEnabled: true,
            defaultAnimation: AlertAnimation.gentle.rawValue,
            defaultSnooze: 10,
            defaultCategory: ReminderCategory.hydration.rawValue,
            quietHoursEnabled: false,
            quietStart: 22 * 60,
            quietEnd: 7 * 60,
            showMenuBarItem: true,
            menuBarLabel: MenuBarLabelStyle.nextReminder.rawValue,
            showInDock: true,
            globalShortcutEnabled: true,
            globalShortcut: KeyCombo.standard.storageValue,
            holdWhenAway: true,
            awayMinutes: 5,
            holdInFullScreen: true,
            holdWhileMirroring: true,
            countAwayAsBreak: true,
            breakMinutes: 5,
            catchUpStyle: CatchUpStyle.each.rawValue,
            waitWhileTyping: true,
            guidedBreaks: true,
            eyeBreakSeconds: 20,
            movementBreakSeconds: 120,
            weeklySummary: true,
            weeklySummaryDay: WeeklySummarySchedule().weekday,
            weeklySummaryTime: WeeklySummarySchedule().minuteOfDay,
            automaticBackups: true,
            exportRange: ExportRange.month.rawValue,
            automaticUpdateChecks: true,
        ]
    }

    /// Every setting, for backups, typed by its default value.
    static func exportable(from store: UserDefaults = .standard) -> [String: PreferenceValue] {
        var values: [String: PreferenceValue] = [:]
        for (key, fallback) in defaults {
            switch fallback {
            case is Bool: values[key] = .bool(store.bool(forKey: key))
            case is Int: values[key] = .int(store.integer(forKey: key))
            case is Double: values[key] = .double(store.double(forKey: key))
            case let text as String: values[key] = .string(store.string(forKey: key) ?? text)
            default: break
            }
        }
        return values
    }

    /// Restores settings from a backup. Unknown keys and values of the wrong type are
    /// ignored. Returns how many settings were applied.
    @discardableResult
    static func apply(_ values: [String: PreferenceValue], to store: UserDefaults = .standard) -> Int {
        var applied = 0
        for (key, value) in values {
            guard let fallback = defaults[key] else { continue }
            switch (fallback, value) {
            case (is Bool, .bool(let flag)): store.set(flag, forKey: key)
            case (is Int, .int(let number)): store.set(number, forKey: key)
            case (is Double, .double(let number)): store.set(number, forKey: key)
            // JSON writes 1.0 as 1, which reads back as a whole number.
            case (is Double, .int(let number)): store.set(Double(number), forKey: key)
            case (is String, .string(let text)): store.set(key == defaultSound ? ReminderSound.saved(text)?.rawValue ?? text : text, forKey: key)
            default: continue
            }
            applied += 1
        }
        return applied
    }

    static func register(in store: UserDefaults = .standard) {
        store.register(defaults: defaults)
        if store.string(forKey: defaultSound) == "drops" { store.set(ReminderSound.bottle.rawValue, forKey: defaultSound) }
    }

    /// The saved global shortcut, or `nil` when it's turned off or unset.
    static func shortcut(from store: UserDefaults = .standard) -> KeyCombo? {
        guard store.bool(forKey: globalShortcutEnabled) else { return nil }
        return KeyCombo(storageValue: store.string(forKey: globalShortcut) ?? "").flatMap { $0.isValid ? $0 : nil }
    }

    static func delivery(from store: UserDefaults = .standard) -> ReminderDelivery {
        ReminderDelivery(rawValue: store.string(forKey: reminderDelivery) ?? "") ?? .popup
    }

    static func popupLayout(from store: UserDefaults = .standard) -> PopupLayout {
        PopupLayout(corner: PopupCorner(rawValue: store.string(forKey: popupCorner) ?? "") ?? .topRight,
                    size: PopupSize(rawValue: store.string(forKey: popupSize) ?? "") ?? .regular,
                    style: CardStyle(rawValue: store.string(forKey: popupStyle) ?? "") ?? .scene)
    }

    static func weeklySchedule(from store: UserDefaults = .standard) -> WeeklySummarySchedule {
        WeeklySummarySchedule(weekday: min(max(store.integer(forKey: weeklySummaryDay), 1), 7),
                              minuteOfDay: min(max(store.integer(forKey: weeklySummaryTime), 0), 24 * 60 - 1))
    }

    static func smartTiming(from store: UserDefaults = .standard) -> SmartTimingSettings {
        SmartTimingSettings(holdWhenAway: store.bool(forKey: holdWhenAway),
                            awayMinutes: max(store.integer(forKey: awayMinutes), 1),
                            holdInFullScreen: store.bool(forKey: holdInFullScreen),
                            holdWhileMirroring: store.bool(forKey: holdWhileMirroring),
                            countAwayAsBreak: store.bool(forKey: countAwayAsBreak),
                            breakMinutes: max(store.integer(forKey: breakMinutes), 1),
                            catchUp: CatchUpStyle(rawValue: store.string(forKey: catchUpStyle) ?? "") ?? .each)
    }

    static func quietHours(from store: UserDefaults = .standard) -> QuietHours {
        QuietHours(isEnabled: store.bool(forKey: quietHoursEnabled),
                   startMinutes: store.integer(forKey: quietStart),
                   endMinutes: store.integer(forKey: quietEnd))
    }
}
