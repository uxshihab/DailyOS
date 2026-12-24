#if DEBUG
import AppKit
import IOKit.pwr_mgt
import UserNotifications

/// `--schedule-check`: starts DailyOS as a real launch does (not the demo), with an empty
/// store in memory, adds a reminder for the next minute, puts another app in front and waits
/// for the popup. Then checks quiet hours, and what the sandbox lets DailyOS see of the screen
/// saver and of a display kept awake.
@MainActor
struct ScheduleCheck {
    let app: AppModel

    func run() async {
        app.welcome = nil
        report("start")
        let first = addReminder("First")
        try? await Task.sleep(for: .seconds(1.5))
        report("planned")
        // Reminders come while you work in another app.
        let editor = URL(fileURLWithPath: "/System/Applications/TextEdit.app")
        _ = try? await NSWorkspace.shared.openApplication(at: editor, configuration: NSWorkspace.OpenConfiguration())
        await wait(until: first.addingTimeInterval(5))
        report("due")
        app.popups.dismissAll()
        await quietHoursCheck()

        announce("com.apple.screensaver.didstart")
        try? await Task.sleep(for: .seconds(1))
        report("screen-saver-started")
        announce("com.apple.screensaver.didstop")
        try? await Task.sleep(for: .seconds(1))
        report("screen-saver-stopped")

        func keptAwake() -> String { PresenceMonitor.isDisplayKeptAwake().map(String.init) ?? "unknown" }
        let before = keptAwake()
        var assertion = IOPMAssertionID(0)
        IOPMAssertionCreateWithName(kIOPMAssertionTypePreventUserIdleDisplaySleep as CFString, IOPMAssertionLevel(kIOPMAssertionLevelOn),
                                    "DailyOS schedule check" as CFString, &assertion)
        let during = keptAwake()
        IOPMAssertionRelease(assertion)
        print("SCHEDULE-CHECK display-kept-awake before=\(before) during=\(during) after=\(keptAwake())")

        let clock = ContinuousClock.now
        let requests = await UNUserNotificationCenter.current().pendingNotificationRequests()
        print("SCHEDULE-CHECK macos-notifications pending=\(requests.count) answered-in=\(ContinuousClock.now - clock)")
        NSApp.terminate(nil)
    }

    /// In quiet hours nothing is planned, and DailyOS says so.
    private func quietHoursCheck() async {
        let store = UserDefaults.standard
        let keys = [Prefs.quietHoursEnabled, Prefs.quietStart, Prefs.quietEnd]
        let saved = keys.map { store.persistentDomain(forName: Bundle.main.bundleIdentifier ?? "")?[$0] }
        let minute = Calendar.current.minuteOfDay(for: Date())
        store.set((minute + 1_440 - 60) % 1_440, forKey: Prefs.quietStart)
        store.set((minute + 60) % 1_440, forKey: Prefs.quietEnd)
        store.set(true, forKey: Prefs.quietHoursEnabled)
        app.quietHoursChanged()
        try? await Task.sleep(for: .seconds(1))
        report("quiet-hours")
        app.turnOffQuietHours()
        try? await Task.sleep(for: .seconds(1))
        report("quiet-hours-off")
        for (key, value) in zip(keys, saved) { store.set(value, forKey: key) }
    }

    /// Adds a daily reminder for the next whole minute that's at least five seconds away.
    private func addReminder(_ title: String) -> Date {
        let soon = Date().addingTimeInterval(65)
        let minute = Calendar.current.component(.hour, from: soon) * 60 + Calendar.current.component(.minute, from: soon)
        var draft = ReminderDraft()
        draft.title = title
        draft.schedule.kind = .daily
        draft.schedule.minuteOfDay = minute
        app.saveReminder(draft, editing: nil)
        return Calendar.current.date(on: soon, minuteOfDay: minute) ?? soon
    }

    private func announce(_ name: String) {
        DistributedNotificationCenter.default().postNotificationName(.init(name), object: nil, userInfo: nil, deliverImmediately: true)
    }

    private func wait(until date: Date) async {
        try? await Task.sleep(for: .seconds(max(date.timeIntervalSinceNow, 0)))
    }

    private func report(_ stage: String) {
        let next = app.popups.nextFire.map { "\(Int($0.timeIntervalSinceNow))s" } ?? "none"
        let idle = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: CGEventType(rawValue: ~0)!)
        print("SCHEDULE-CHECK \(stage) active=\(NSApp.isActive) pending=\(app.popups.pendingCount) next=\(next) cards=\(app.popups.cards.map(\.title)) visible=\(app.popups.panel?.isVisible ?? false) hold=\(app.holdReason?.rawValue ?? "none") idle=\(Int(idle))s status=\(app.popupStatus)")
    }
}
#endif
