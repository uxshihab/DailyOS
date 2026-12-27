import AppKit
import SwiftUI
import SwiftData

/// Owns the Dayglim status item: who comes next and the minutes left, the companion panel
/// (a popover hosting `MenuBarPanel`) and the right-click menu.
@MainActor
final class MenuBarController: NSObject, NSPopoverDelegate {
    private(set) var status = MenuBarStatus.empty
    /// Who comes next today.
    private var next: Friend?
    private let statusItem: NSStatusItem
    private let popover = NSPopover()
    private unowned let app: AppModel
    private var minuteTimer: Timer?

    var isPanelShown: Bool { popover.isShown }

    /// The status item's button in the menu bar.
    var statusButton: NSView? { statusItem.button }

    /// The popover's window, available while the panel is shown.
    var panelWindow: NSWindow? { popover.contentViewController?.view.window }

    init(app: AppModel) {
        self.app = app
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        super.init()

        statusItem.autosaveName = "DailyOSStatusItem"
        if let button = statusItem.button {
            button.target = self
            button.action = #selector(statusItemClicked(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
            button.imagePosition = .imageLeading
            button.imageHugsTitle = true
            button.toolTip = "Dayglim"
        }

        let host = NSHostingController(rootView: MenuBarPanel()
            .environment(app)
            .modelContainer(app.container))
        host.sizingOptions = [.preferredContentSize]
        popover.contentViewController = host
        popover.behavior = .transient
        popover.animates = true
        popover.delegate = self

        refresh()
        scheduleMinuteTimer()
    }

    func invalidate() {
        minuteTimer?.invalidate()
        minuteTimer = nil
        popover.performClose(nil)
        NSStatusBar.system.removeStatusItem(statusItem)
    }

    // MARK: Status

    /// Recomputes today's status from the store and redraws the item.
    func refresh(now: Date = Date()) {
        let calendar = Calendar.current
        let start = calendar.startOfDay(for: now)
        let occurrences = OccurrenceBuilder.occurrences(on: now, reminders: app.reminderStore.allReminders(),
                                                        logs: app.reminderStore.logs(from: start, to: calendar.endOfDay(for: start)))
        let quietHours = Prefs.quietHours(), off = app.offToday
        status = MenuBarStatus(states: occurrences.map { occurrence in
            var state = occurrence.state
            // Nobody who has the day off is counted down to.
            state.isSilenced = occurrence.isSilenced(by: quietHours) || off.contains(occurrence.reminder.friend)
            return state
        }, now: now)
        next = app.upcoming(1, now: now).first.flatMap { calendar.isDate($0.dueDate, inSameDayAs: now) ? $0.reminder.friend : nil }
        redraw(now: now)
    }

    func redraw(now: Date = Date()) {
        guard let button = statusItem.button else { return }
        let style = MenuBarLabelStyle(rawValue: UserDefaults.standard.string(forKey: Prefs.menuBarLabel) ?? "") ?? .nextReminder
        // While nothing pops up, or when that's all for today, Sleep is there on their own.
        let isHeld = app.holdReason != nil || app.isPaused || app.quietText != nil
        button.image = StatusIcon.image(isHeld ? .sleep : next ?? .sleep, isHeld: isHeld)
        if let label = isHeld ? heldLabel(style, now: now) : status.label(style: style, now: now) {
            button.title = label
            button.font = .monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)
        } else {
            button.title = ""
        }
        let held = app.pauseText.map { String(localized: ", reminders paused \($0)") }
            ?? app.holdReason.map { String(localized: ", reminders on hold \($0.phrase)") }
            ?? app.quietText.map { ", \($0)" } ?? ""
        button.setAccessibilityLabel(status.accessibilityDescription(now: now) + held)
    }

    /// How long it stays quiet, instead of how long until the next one.
    private func heldLabel(_ style: MenuBarLabelStyle, now: Date) -> String? {
        guard style == .nextReminder else { return status.label(style: style, now: now) }
        return (app.isPaused ? app.pausedUntil : Prefs.quietHours().end(after: now)).map { Formatters.short(from: now, to: $0) }
    }

    /// Fires just after each minute boundary so the countdown stays current.
    private func scheduleMinuteTimer() {
        minuteTimer?.invalidate()
        let now = Date()
        let nextMinute = Calendar.current.nextDate(after: now, matching: DateComponents(second: 1),
                                                   matchingPolicy: .nextTime) ?? now.addingTimeInterval(60)
        let timer = Timer(fire: nextMinute, interval: 60, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
        timer.tolerance = 2
        RunLoop.main.add(timer, forMode: .common)
        minuteTimer = timer
    }

    // MARK: Panel

    func togglePanel() {
        popover.isShown ? closePanel() : showPanel()
    }

    func showPanel() {
        guard let button = statusItem.button, !popover.isShown else { return }
        refresh()
        // Follow Dayglim's Theme setting; left alone, a popover matches the menu bar instead.
        popover.appearance = NSApp.appearance
        NSApp.activate()
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeKey()
    }

    func closePanel() {
        if popover.isShown { popover.performClose(nil) }
    }

    @objc private func statusItemClicked(_ sender: NSStatusBarButton) {
        if NSApp.currentEvent?.type == .rightMouseUp {
            closePanel()
            showContextMenu()
        } else {
            togglePanel()
        }
    }

    private func showContextMenu() {
        let menu = NSMenu()
        menu.addItem(item(String(localized: "Open Dayglim"), action: #selector(openApp)))
        menu.addItem(item(String(localized: "New Reminder…"), action: #selector(newReminder)))
        menu.addItem(.separator())
        if app.isPaused {
            menu.addItem(item(String(localized: "Resume Reminders"), action: #selector(resume)))
        } else {
            let choices = NSMenu()
            for option in PauseOption.allCases {
                let choice = item(option.title, action: #selector(pause(_:)))
                choice.representedObject = option.rawValue
                choices.addItem(choice)
            }
            let pauseItem = NSMenuItem(title: String(localized: "Pause Reminders"), action: nil, keyEquivalent: "")
            pauseItem.submenu = choices
            menu.addItem(pauseItem)
        }
        menu.addItem(.separator())
        menu.addItem(item(String(localized: "Settings…"), action: #selector(openSettings)))
        menu.addItem(.separator())
        menu.addItem(item(String(localized: "Quit Dayglim"), action: #selector(quit)))
        statusItem.menu = menu
        statusItem.button?.performClick(nil)
        statusItem.menu = nil
    }

    private func item(_ title: String, action: Selector) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        return item
    }

    @objc private func openApp() { app.showMainWindow() }
    @objc private func newReminder() { app.showMainWindow(); app.newReminder() }
    @objc private func openSettings() { app.showMainWindow(selecting: .settings) }
    @objc private func resume() { app.resumeReminders() }
    @objc private func pause(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let option = PauseOption(rawValue: raw) else { return }
        app.pauseReminders(option)
    }
    @objc private func quit() { NSApp.terminate(nil) }
}

extension ReminderOccurrence {
    var state: OccurrenceState {
        OccurrenceState(date: date, isDone: isDone, isResolved: isResolved, snoozedUntil: snoozedUntil)
    }
}

/// The menu bar icon: a friend in their own colours, a little faint while it's quiet.
enum StatusIcon {
    static func image(_ friend: Friend, isHeld: Bool = false) -> NSImage {
        let picture = FriendScene.icon(friend).image
        // A point and a half for each of their pixels is three whole ones on a Retina display.
        let size = NSSize(width: 18, height: CGFloat(Sprite.of(friend).height) * 1.5)
        let image = NSImage(size: size, flipped: false) { rect in
            guard let picture, let context = NSGraphicsContext.current?.cgContext else { return false }
            context.interpolationQuality = .none
            context.setAlpha(isHeld ? 0.75 : 1)
            context.draw(picture, in: rect)
            return true
        }
        image.isTemplate = false
        return image
    }
}
