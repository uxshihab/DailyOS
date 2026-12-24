import AppKit
import SwiftUI
import SwiftData

/// Owns the DailyOS status item: its progress icon, optional label, the companion panel
/// (a popover hosting `MenuBarPanel`) and the right-click menu.
@MainActor
final class MenuBarController: NSObject, NSPopoverDelegate {
    private(set) var status = MenuBarStatus.empty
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
            button.toolTip = "DailyOS"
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
        let quietHours = Prefs.quietHours()
        status = MenuBarStatus(states: occurrences.map { occurrence in
            var state = occurrence.state
            state.isSilenced = occurrence.isSilenced(by: quietHours)
            return state
        }, now: now)
        redraw(now: now)
    }

    func redraw(now: Date = Date()) {
        guard let button = statusItem.button else { return }
        let style = MenuBarLabelStyle(rawValue: UserDefaults.standard.string(forKey: Prefs.menuBarLabel) ?? "") ?? .nextReminder
        button.image = StatusIcon.image(progress: status.progress, isAllDone: status.isAllDone,
                                        isHeld: app.holdReason != nil || app.isPaused || app.quietText != nil)
        if let label = status.label(style: style, now: now) {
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
        // Follow DailyOS's Theme setting; left alone, a popover matches the menu bar instead.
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
        menu.addItem(item(String(localized: "Open DailyOS"), action: #selector(openApp)))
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
        menu.addItem(item(String(localized: "Quit DailyOS"), action: #selector(quit)))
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

/// Draws the menu bar icon: a progress ring that fills through the day, a check when
/// everything is done and pause bars while reminders are held, paused or in quiet hours. It's a template image, so
/// macOS tints it for light, dark and highlighted menu bars.
enum StatusIcon {
    static func image(progress: Double, isAllDone: Bool, isHeld: Bool = false) -> NSImage {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { rect in
            let lineWidth: CGFloat = 2
            let ring = rect.insetBy(dx: 2 + lineWidth / 2, dy: 2 + lineWidth / 2)
            let center = NSPoint(x: ring.midX, y: ring.midY)
            let radius = ring.width / 2

            let track = NSBezierPath(ovalIn: ring)
            track.lineWidth = lineWidth
            NSColor.black.withAlphaComponent(0.3).setStroke()
            track.stroke()

            let fraction = min(max(progress, 0), 1)
            if fraction > 0 {
                let arc = NSBezierPath()
                arc.appendArc(withCenter: center, radius: radius, startAngle: 90,
                              endAngle: 90 - 360 * fraction, clockwise: true)
                arc.lineWidth = lineWidth
                arc.lineCapStyle = .round
                NSColor.black.setStroke()
                arc.stroke()
            }

            NSColor.black.set()
            if isAllDone {
                let check = NSBezierPath()
                check.move(to: NSPoint(x: center.x - 2.6, y: center.y + 0.1))
                check.line(to: NSPoint(x: center.x - 0.6, y: center.y - 2))
                check.line(to: NSPoint(x: center.x + 2.8, y: center.y + 2.2))
                check.lineWidth = 1.6
                check.lineCapStyle = .round
                check.lineJoinStyle = .round
                check.stroke()
            } else if isHeld {
                NSBezierPath(roundedRect: NSRect(x: center.x - 2.4, y: center.y - 2.5, width: 1.7, height: 5),
                             xRadius: 0.6, yRadius: 0.6).fill()
                NSBezierPath(roundedRect: NSRect(x: center.x + 0.7, y: center.y - 2.5, width: 1.7, height: 5),
                             xRadius: 0.6, yRadius: 0.6).fill()
            }
            return true
        }
        image.isTemplate = true
        return image
    }
}
