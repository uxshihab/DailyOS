#if DEBUG
import AppKit
import SwiftUI
import WidgetKit

/// Debug launch arguments.
/// - `--demo`: in-memory sample data, no system notifications or permission prompts.
/// - `--snapshots`: also renders every screen in light and dark mode to PNGs, then quits.
/// - `--launch-check`: prints how the app launched (Dock policy, window, menu bar, shortcut),
///   opens the main window as the panel's button would, prints again, then quits.
/// - `--schedule-check`: a real launch with an empty store in memory; see `ScheduleCheck`.
enum LaunchOptions {
    private static let arguments = ProcessInfo.processInfo.arguments
    static var takesSnapshots: Bool { arguments.contains("--snapshots") }
    static var checksLaunch: Bool { arguments.contains("--launch-check") }
    static var checksSchedule: Bool { arguments.contains("--schedule-check") }
    /// `--install-update`: installs the latest release over this copy, as Update Now does.
    static var installsUpdate: Bool { arguments.contains("--install-update") }
    static var isDemo: Bool { arguments.contains("--demo") || takesSnapshots || checksLaunch }
    /// `--menu-bar-only`: start without the Dock icon, without saving that preference.
    /// (Passing `-showInDock NO` instead makes AppKit treat "NO" as a document to open.)
    static var menuBarOnly: Bool { arguments.contains("--menu-bar-only") }

    /// Applies launch-only preference overrides in the volatile argument domain.
    static func applyOverrides() {
        // Each check shows up in the log as it happens, so a hang shows where it stopped.
        if isDemo || checksSchedule || installsUpdate { setvbuf(stdout, nil, _IOLBF, 0) }
        // `--language bn`: saves a language as Settings does, for the next launch, and quits.
        if let index = arguments.firstIndex(of: "--language"), arguments.indices.contains(index + 1) {
            (AppLanguage(rawValue: arguments[index + 1]) ?? .system).save()
            UserDefaults.standard.synchronize()
            exit(0)
        }
        let isCheck = checksLaunch || checksSchedule || takesSnapshots
        guard menuBarOnly || isCheck else { return }
        var overrides = UserDefaults.standard.volatileDomain(forName: UserDefaults.argumentDomain)
        if menuBarOnly { overrides[Prefs.showInDock] = false }
        // Nobody touches the Mac that runs the checks, which would count as being away.
        if isCheck { overrides[Prefs.awayMinutes] = 24 * 60 }
        // Cards wait for their picture to be taken.
        if takesSnapshots { overrides[Prefs.cardSeconds] = 60 }
        UserDefaults.standard.setVolatileDomain(overrides, forName: UserDefaults.argumentDomain)
    }
}

/// Reports launch state for CI, e.g. that `-showInDock NO` starts Dayglim in the menu bar
/// with no window, and that the window can still be opened afterwards.
@MainActor
struct LaunchCheck {
    let app: AppModel

    func run() async {
        try? await Task.sleep(for: .seconds(3))
        report("launch")
        drawingCheck()
        app.showMainWindow()
        try? await Task.sleep(for: .seconds(2))
        report("after-open")
        app.mainWindow?.performClose(nil)
        try? await Task.sleep(for: .seconds(1))
        report("after-close")
        app.showMainWindow()
        try? await Task.sleep(for: .seconds(2))
        report("reopen")
        // A dayglim:// link, delivered as macOS does: an Apple event to the running app.
        app.selection = .today
        sendURLEvent("dayglim://habits")
        try? await Task.sleep(for: .seconds(1))
        print("LAUNCH-CHECK deeplink selection=\(app.selection?.id ?? "none") window=\(app.mainWindow?.isVisible ?? false) windows=\(NSApp.windows.filter { $0.isVisible && $0.canBecomeMain }.count)")
        print("LAUNCH-CHECK widgets available=\(app.widgets?.isAvailable ?? false) items=\(app.widgets?.makeSnapshot().items.count ?? -1)")
        backupCheck()
        await popupCheck()
        app.showAbout()
        try? await Task.sleep(for: .seconds(0.5))
        print("LAUNCH-CHECK about visible=\(app.aboutWindow?.isVisible ?? false) version=\(Bundle.main.shortVersion)")
        app.aboutWindow?.close()
        do {
            let release = try await UpdateService.latestRelease()
            print("LAUNCH-CHECK updates repositories=\(UpdateService.repositories.joined(separator: ",")) network=ok latest=\(release?.tag ?? "none")")
        } catch {
            print("LAUNCH-CHECK updates repositories=\(UpdateService.repositories.joined(separator: ",")) network=failed \(error.localizedDescription)")
        }
        NSApp.terminate(nil)
    }

    /// How long one frame of the busiest view takes. Today draws twelve a second.
    private func drawingCheck() {
        let start = Date()
        for frame in 0..<20 { _ = DayView.forest.draw(Double(frame)).image }
        let milliseconds = Date().timeIntervalSince(start) / 20 * 1_000
        print("LAUNCH-CHECK drawing \(String(format: "%.1f", milliseconds)) ms a frame")
    }

    /// Schedules a real popup two seconds away, then checks that it appears on time, doesn't
    /// take over from the window in use, and closes once the reminder is done.
    private func popupCheck() async {
        app.popups.dismissAll()
        app.popups.removeAllPending()
        guard let reminder = app.reminderStore.allReminders().first(where: \.isEnabled) else { return }
        let occurrence = Date().addingTimeInterval(2)
        app.popups.add(PopupItem(identifier: NotificationPlanner.snoozeIdentifier(for: reminder.uuid, occurrence: occurrence),
                                 reminderID: reminder.uuid, occurrence: occurrence, fireDate: occurrence))
        let early = app.popups.cards.count
        try? await Task.sleep(for: .seconds(4))
        let panel = app.popups.panel
        print("LAUNCH-CHECK popup early=\(early) shown=\(app.popups.cards.count) visible=\(panel?.isVisible ?? false) key=\(panel?.isKeyWindow ?? false) height=\(Int(panel?.frame.height ?? 0))")
        app.complete(reminder, occurrence: occurrence)
        try? await Task.sleep(for: .seconds(1.5))
        print("LAUNCH-CHECK popup-answered cards=\(app.popups.cards.count) visible=\(panel?.isVisible ?? false)")
        app.undo(reminder, occurrence: occurrence)

        // Left alone, a card goes after its five seconds. One that waits for an answer doesn't.
        app.showNow(reminder)
        app.popups.present(PopupCard(reminderID: UUID(), occurrence: Date(), title: "Waits", body: "", category: .personalCare, waitsForAnswer: true))
        try? await Task.sleep(for: .seconds(1))
        print("LAUNCH-CHECK one-by-one shown=\(app.popups.shown?.title == reminder.title) cards=\(app.popups.cards.count)")
        try? await Task.sleep(for: .seconds(7))
        print("LAUNCH-CHECK leaves cards=\(app.popups.cards.map(\.title).joined(separator: ",")) shown=\(app.popups.shown?.title ?? "none") visible=\(app.popups.panel?.isVisible ?? false)")
        app.popups.dismissAll()
        try? await Task.sleep(for: .seconds(1))
        await pointerCheck(reminder)
        await cornerCheck()
        await pauseAndBreakCheck(reminder)
    }

    /// Pointing at a card keeps it, and once the pointer is gone it leaves.
    private func pointerCheck(_ reminder: Reminder) async {
        let before = NSEvent.mouseLocation
        let height = NSScreen.screens.first?.frame.height ?? 0
        app.showNow(reminder)
        try? await Task.sleep(for: .seconds(1.5))
        if let frame = app.popups.panel?.frame {
            CGWarpMouseCursorPosition(CGPoint(x: frame.midX, y: height - frame.midY))
        }
        try? await Task.sleep(for: .seconds(7))
        print("LAUNCH-CHECK pointed cards=\(app.popups.cards.count) held=\(app.popups.isHeld)")
        CGWarpMouseCursorPosition(CGPoint(x: before.x, y: height - before.y))
        try? await Task.sleep(for: .seconds(6))
        print("LAUNCH-CHECK pointer-gone cards=\(app.popups.cards.count) held=\(app.popups.isHeld)")
        app.popups.dismissAll()
    }

    /// Cards touch the right edges of the usable screen in every corner and size.
    private func cornerCheck() async {
        var fits = true
        let looks: [(PopupSize, CardStyle)] = [(.regular, .scene), (.compact, .pixel), (.large, .onTop), (.regular, .onTop)]
        for (corner, look) in zip(PopupCorner.allCases, looks) {
            app.popups.apply(PopupLayout(corner: corner, size: look.0, style: look.1))
            if app.popups.cards.isEmpty { app.previewPopup(quietly: true) }
            try? await Task.sleep(for: .seconds(1))
            guard let panel = app.popups.panel, let area = panel.screen?.visibleFrame else { fits = false; continue }
            let frame = panel.frame
            let touches = (corner.isTop ? frame.maxY == area.maxY : frame.minY == area.minY)
                && (corner.isRight ? frame.maxX == area.maxX : frame.minX == area.minX)
            print("LAUNCH-DETAIL corner \(corner.rawValue) \(look.0.rawValue) frame=\(frame) area=\(area)")
            if !touches || frame.height > 400 || !panel.isVisible { fits = false }
        }
        print("LAUNCH-CHECK corners fits=\(fits)")
        app.popups.apply(PopupLayout())
        app.popups.dismissAll()

        // The demo data's week as a card, next to a sample reminder.
        app.showWeeklySummaryNow()
        try? await Task.sleep(for: .seconds(1))
        let summary = app.weeklySummary()
        print("LAUNCH-CHECK weekly cards=\(app.popups.cards.count) days=\(summary.days.count) total=\(summary.total > 0) text=\(summary.text)")
        app.popups.dismissAll()
        try? await Task.sleep(for: .seconds(1))
    }

    /// Pausing leaves nothing due before the pause ends, and resuming brings reminders back.
    /// Then a two-second guided break covers the screen, marks its reminder done and closes.
    private func pauseAndBreakCheck(_ reminder: Reminder) async {
        app.withdrawSnoozes()
        try? await Task.sleep(for: .seconds(0.5))
        let before = app.popups.pendingCount
        app.pauseReminders(.hour)
        try? await Task.sleep(for: .seconds(0.5))
        let first = app.popups.nextFire ?? .distantFuture
        print("LAUNCH-CHECK pause paused=\(app.isPaused) quiet=\(first > (app.pausedUntil ?? .distantFuture))")
        app.resumeReminders()
        try? await Task.sleep(for: .seconds(0.5))
        print("LAUNCH-CHECK resume paused=\(app.isPaused) restored=\(app.popups.pendingCount >= before && before > 0)")

        let occurrence = Date()
        let card = PopupCard(reminderID: reminder.uuid, occurrence: occurrence, title: reminder.title, body: "", category: .eyeCare)
        app.startBreak(card, guide: .eyes, seconds: 2)
        try? await Task.sleep(for: .seconds(1))
        let panels = app.breakScreen.panels
        print("LAUNCH-CHECK break screens=\(panels.count == NSScreen.screens.count) covers=\(panels.first?.frame == NSScreen.screens.first?.frame) key=\(panels.contains(where: \.isKeyWindow))")
        // Two seconds of break, a moment for "Well done" and a slow fade, on a machine that may be busy.
        for _ in 0..<40 where app.breakSession != nil || panels.contains(where: \.isVisible) {
            try? await Task.sleep(for: .seconds(0.25))
        }
        let logged = app.reminderStore.logs(from: occurrence.addingTimeInterval(-1), to: occurrence.addingTimeInterval(1))
            .contains { $0.reminderUUID == reminder.uuid && $0.status == .completed }
        print("LAUNCH-CHECK break-finished done=\(logged) closed=\(app.breakSession == nil && !panels.contains(where: \.isVisible))")
        app.undo(reminder, occurrence: occurrence)
    }

    /// Backs up the demo data, restores it into a fresh store, and checks the result
    /// matches exactly and that merging the same backup again adds nothing.
    private func backupCheck() {
        do {
            let decoded = try BackupArchive.decode(try app.makeBackup().encoded())
            let container = Persistence.makeContainer(inMemory: true).container
            let target = BackupService(context: container.mainContext)
            try target.apply(RestorePlan.make(archive: decoded, existing: target.existingKeys(),
                                              options: RestoreOptions(mode: .replace, includeHistory: true, includeSettings: false)))
            var again = target.makeArchive(preferences: decoded.preferences, now: decoded.created)
            again.appVersion = decoded.appVersion
            let merge = RestorePlan.make(archive: decoded, existing: target.existingKeys(), options: RestoreOptions())
            let adds = merge.reminders.count + merge.habits.count + merge.historyCount
            print("LAUNCH-CHECK backup equal=\(again == decoded) reminders=\(decoded.reminders.count) habits=\(decoded.habits.count) logs=\(decoded.logs.count) entries=\(decoded.habitEntries.count) merge-again-adds=\(adds)")
            if again != decoded {
                print("LAUNCH-DETAIL backup reminders=\(again.reminders == decoded.reminders) habits=\(again.habits == decoded.habits) logs=\(again.logs == decoded.logs) entries=\(again.habitEntries == decoded.habitEntries) (\(again.habitEntries.count) vs \(decoded.habitEntries.count))")
            }
            let csv = HistoryCSV.reminders(decoded.logs, from: nil, through: Date())
            print("LAUNCH-CHECK csv reminder-rows=\(csv.split(separator: "\n").count - 1)")
        } catch {
            print("LAUNCH-CHECK backup failed: \(error)")
        }
    }

    private func sendURLEvent(_ url: String) {
        let event = NSAppleEventDescriptor(eventClass: AEEventClass(kInternetEventClass), eventID: AEEventID(kAEGetURL),
                                           targetDescriptor: NSAppleEventDescriptor(processIdentifier: getpid()),
                                           returnID: AEReturnID(kAutoGenerateReturnID), transactionID: AETransactionID(kAnyTransactionID))
        event.setParam(NSAppleEventDescriptor(string: url), forKeyword: keyDirectObject)
        do {
            try event.sendEvent(options: [.noReply], timeout: 5)
        } catch {
            print("LAUNCH-DETAIL deeplink send failed: \(error)")
        }
    }

    private func report(_ stage: String) {
        let policy = switch NSApp.activationPolicy() {
        case .regular: "regular"
        case .accessory: "accessory"
        default: "prohibited"
        }
        let windowVisible = app.mainWindow?.isVisible ?? false
        print("LAUNCH-CHECK \(stage) policy=\(policy) window=\(windowVisible) menubar=\(app.menuBar != nil) shortcut=\(app.hotKeys.registered?.displayString ?? "none") hold=\(app.holdReason?.rawValue ?? "none") presence=\(app.presence != nil)")
        let windows = NSApp.windows.map { "\(type(of: $0))[visible=\($0.isVisible) id=\($0.identifier?.rawValue ?? "-")]" }
        print("LAUNCH-DETAIL \(stage) openAction=\(app.openMainWindowAction != nil) windows=\(windows.joined(separator: ", "))")
    }
}

/// Renders Dayglim's own windows to PNG files so CI can show what each screen looks like.
/// It draws the app's views directly, so it needs no screen recording permission.
@MainActor
struct SnapshotRunner {
    let app: AppModel

    private var directory: URL {
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        return caches.appendingPathComponent("Snapshots", isDirectory: true)
    }

    func run() async {
        try? FileManager.default.removeItem(at: directory)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        await pause(2)

        // One appearance is enough to review a translation.
        let language = Bundle.main.preferredLocalizations.first ?? "en"
        let modes: [(String, NSAppearance.Name)] = language == "en" ? [("light", .aqua), ("dark", .darkAqua)] : [(language, .aqua)]
        print("LANGUAGE-CHECK localization=\(language) locale=\(Locale.current.identifier) number=\(Formatters.number(27)) time=\(Formatters.time(Date()))")

        let screens: [(String, SidebarItem)] = [
            ("today", .today), ("reminders", .reminders), ("water", .friend(.water)), ("schedule", .schedule), ("habits", .habits), ("settings", .settings),
        ]
        let store = UserDefaults.standard
        for (mode, appearance) in modes {
            NSApp.appearance = NSAppearance(named: appearance)
            for (name, item) in screens {
                app.showMainWindow(selecting: item)
                await pause(1.5)
                if let window = app.mainWindow { save(window, as: "\(mode)-\(name)") }
            }
            // Pointing at a row of the sidebar.
            SidebarRow.pointedAt = .habits
            app.showMainWindow(selecting: .schedule)
            await pause(1)
            if let window = app.mainWindow { save(window, as: "\(mode)-sidebar") }
            SidebarRow.pointedAt = nil
            // With the app's old copy still in Applications.
            app.oldCopy = URL(fileURLWithPath: "/Applications/DailyOS.app")
            app.showMainWindow(selecting: .today)
            await pause(1)
            if let window = app.mainWindow { save(window, as: "\(mode)-renamed") }
            app.oldCopy = nil
            // The same with a report.
            store.set(true, forKey: Prefs.keepReport)
            let withReport: [(String, SidebarItem)] = [("today-report", .today), ("report", .insights)]
            for (name, item) in withReport {
                app.showMainWindow(selecting: item)
                await pause(1.5)
                if let window = app.mainWindow { save(window, as: "\(mode)-\(name)") }
            }
            app.menuBar?.showPanel()
            await pause(1.5)
            if let panel = app.menuBar?.panelWindow { save(panel, as: "\(mode)-menubar-report") }
            app.menuBar?.closePanel()
            store.removeObject(forKey: Prefs.keepReport)
            app.menuBar?.showPanel()
            await pause(1.5)
            if let panel = app.menuBar?.panelWindow { save(panel, as: "\(mode)-menubar") }
            app.menuBar?.closePanel()

            if mode != "dark" { await savePages(mode) }

            app.showMainWindow(selecting: .today)
            app.newReminder(category: .hydration)
            await pause(1.5)
            if let sheet = app.mainWindow?.attachedSheet { save(sheet, as: "\(mode)-reminder-editor") }
            app.reminderEditor = nil
            await pause(1)

            app.restoreRequest = RestoreRequest(archive: app.makeBackup(), sourceName: "Dayglim Backup 2026-12-23.dayglimbackup")
            await pause(1.5)
            if let sheet = app.mainWindow?.attachedSheet { save(sheet, as: "\(mode)-restore") }
            app.restoreRequest = nil
            await pause(1)

            app.selection = .today
            if let reminder = app.reminderStore.allReminders().first(where: { $0.title.contains("eye") }) ?? app.reminderStore.allReminders().first {
                app.popups.dismissAll()
                await pause(1)
                let stretch = app.reminderStore.allReminders().first { $0.category == .physicalHealth } ?? reminder
                let water = app.reminderStore.allReminders().first { $0.category == .hydration } ?? reminder
                // Each design with and without its buttons, which are there from the start with a report,
                // and in all three sizes and corners.
                let looks: [(name: String, layout: PopupLayout, reminder: Reminder)] = [
                    ("scene", PopupLayout(), reminder), ("pixel", PopupLayout(style: .pixel), water), ("top", PopupLayout(style: .onTop), water),
                    ("scene-compact", PopupLayout(corner: .bottomLeft, size: .compact), stretch), ("scene-large", PopupLayout(corner: .topLeft, size: .large), stretch),
                    ("pixel-compact", PopupLayout(corner: .bottomLeft, size: .compact, style: .pixel), stretch), ("pixel-large", PopupLayout(corner: .topLeft, size: .large, style: .pixel), stretch),
                    ("top-compact", PopupLayout(corner: .bottomLeft, size: .compact, style: .onTop), stretch), ("top-large", PopupLayout(corner: .topLeft, size: .large, style: .onTop), stretch),
                ]
                for look in looks {
                    store.set(look.layout.size != .regular, forKey: Prefs.keepReport)
                    app.popups.apply(look.layout)
                    app.showAlert(for: look.reminder, occurrence: Date())
                    await pause(2)
                    if let panel = app.popups.panel { save(panel, as: "\(mode)-alert-\(look.name)") }
                    if look.layout.size == .regular {
                        store.set(true, forKey: Prefs.keepReport)
                        await pause(1)
                        if let panel = app.popups.panel { save(panel, as: "\(mode)-alert-\(look.name)-report") }
                    }
                    app.popups.dismissAll()
                    await pause(1)
                }
                store.removeObject(forKey: Prefs.keepReport)
                app.popups.apply(PopupLayout())
                app.popups.dismissAll()
                await pause(1)
                app.showWeeklySummaryNow()
                await pause(1.5)
                if let panel = app.popups.panel { save(panel, as: "\(mode)-weekly") }
                app.popups.dismissAll()
                await pause(1)
            }

            app.previewBreak()
            await pause(5)
            if let panel = app.breakScreen.panels.first(where: \.isKeyWindow) ?? app.breakScreen.panels.first {
                save(panel, as: "\(mode)-break")
            }
            app.cancelBreak()
            await pause(1)
            app.pauseReminders(.hour)

            for step in WelcomeStep.allCases {
                app.welcome = WelcomeRequest(step: step)
                await pause(1.5)
                if let sheet = app.mainWindow?.attachedSheet { save(sheet, as: "\(mode)-welcome-\(step.rawValue + 1)") }
                app.welcome = nil
                await pause(1)
            }

            if let sample = Self.sampleRelease {
                app.showUpdate(sample, activating: true)
                await pause(1)
                if let window = app.updateWindow { save(window, as: "\(mode)-update-1") }
                app.showUpdate(sample, activating: true, phase: .ready(URL(fileURLWithPath: "/tmp/Dayglim 1.2.0.dmg")))
                await pause(1)
                if let window = app.updateWindow { save(window, as: "\(mode)-update-2") }
                app.closeUpdateWindow()
            }

            app.showAbout()
            await pause(1)
            if let about = app.aboutWindow { save(about, as: "\(mode)-about") }
            app.aboutWindow?.close()

            app.menuBar?.showPanel()
            await pause(1.5)
            if let panel = app.menuBar?.panelWindow { save(panel, as: "\(mode)-menubar-paused") }
            app.menuBar?.closePanel()
            app.resumeReminders()
            await pause(1)
            await saveQuietHours(mode)
        }

        // A narrow window, to check the layout at the minimum size.
        NSApp.appearance = NSAppearance(named: .aqua)
        if let window = app.mainWindow {
            window.setContentSize(NSSize(width: 920, height: 620))
            let narrow: [(String, SidebarItem)] = [("today", .today), ("reminders", .reminders), ("schedule", .schedule)]
            for (name, item) in narrow {
                app.showMainWindow(selecting: item)
                await pause(1.5)
                save(window, as: "\(modes[0].0)-\(name)-narrow")
            }
        }

        // Widgets, drawn from the same snapshot the widget extension reads.
        for (mode, appearance) in modes {
            NSApp.appearance = NSAppearance(named: appearance)
            let snapshot = app.widgets?.makeSnapshot() ?? .gallerySample(now: Date())
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 800, height: 660),
                                  styleMask: [.titled], backing: .buffered, defer: false)
            window.title = "Widgets"
            window.contentView = NSHostingView(rootView: WidgetGallery(snapshot: snapshot, now: Date()))
            window.center()
            window.orderFrontRegardless()
            await pause(1.5)
            save(window, as: "\(mode)-widgets")
            window.orderOut(nil)
        }

        runIntentsCheck()

        NSApp.appearance = nil
        app.menuBar?.refresh()
        await pause(1)
        if let button = app.menuBar?.statusButton { save(button, as: language == "en" ? "status-item" : "\(language)-status-item") }

        print("Dayglim snapshots written to \(directory.path)")
        NSApp.terminate(nil)
    }

    /// Whole pages, taller than the screen, in a window that has the keyboard, so switches are in colour.
    private func savePages(_ mode: String) async {
        await savePage(TodayView(), 1_040, 980, as: "\(mode)-page-today")
        await savePage(ScheduleView(mode: .day), 1_000, 900, as: "\(mode)-page-day")
        await savePage(ScheduleView(mode: .month), 1_000, 760, as: "\(mode)-page-month")
        await savePage(SettingsView(), 860, 2_500, as: "\(mode)-page-settings")
        let reminders = app.reminderStore.allReminders(), now = Date()
        let today = OccurrenceBuilder.occurrences(on: now, reminders: reminders, logs: [])
        let status = FriendStatus(now: now, awake: now, quietHours: .disabled, keepsReport: false)
        if let day = FriendDay.all(reminders: reminders, today: today, off: []).first(where: { $0.friend == .stretch }) {
            await savePage(FriendMenu(day: day, status: status) {}, 320, 330, as: "\(mode)-page-friend")
        }
    }

    private func savePage<Page: View>(_ page: Page, _ width: CGFloat, _ height: CGFloat, as name: String) async {
        let window = OverlayPanel(contentRect: NSRect(x: 0, y: 0, width: width, height: height),
                                  styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        window.contentView = NSHostingView(rootView: page
            .frame(width: width, height: height)
            .background(Color.dsCanvas)
            .environment(app)
            .modelContainer(app.container))
        window.makeKeyAndOrderFront(nil)
        await pause(1.5)
        if let view = window.contentView { save(view, as: name) }
        window.orderOut(nil)
    }

    /// Today, the panel and the editor in quiet hours, which are put back afterwards.
    private func saveQuietHours(_ mode: String) async {
        let store = UserDefaults.standard
        let keys = [Prefs.quietHoursEnabled, Prefs.quietStart, Prefs.quietEnd]
        let saved = keys.map { store.persistentDomain(forName: Bundle.main.bundleIdentifier ?? "")?[$0] }
        // All day but the last five minutes, so whenever this runs some reminders fall in it.
        store.set(0, forKey: Prefs.quietStart)
        store.set(23 * 60 + 55, forKey: Prefs.quietEnd)
        store.set(true, forKey: Prefs.quietHoursEnabled)
        app.quietHoursChanged()
        app.showMainWindow(selecting: .today)
        await pause(1.5)
        if let window = app.mainWindow { save(window, as: "\(mode)-quiet-today") }
        app.menuBar?.showPanel()
        await pause(1.5)
        if let panel = app.menuBar?.panelWindow { save(panel, as: "\(mode)-quiet-panel") }
        app.menuBar?.closePanel()
        for (key, value) in zip(keys, saved) { store.set(value, forKey: key) }
        app.quietHoursChanged()
        await pause(1)
    }

    /// Runs the Shortcuts actions' logic against the demo data and prints what Siri would say.
    private func runIntentsCheck() {
        print("INTENT whats-next: \(app.whatsNextText())")
        print("INTENT progress: \(app.progressSummary().text)")
        print("INTENT complete-hydration: \(app.completeNext(category: .hydration))")
        print("INTENT complete-next: \(app.completeNext(category: nil))")
        print("INTENT snooze: \(app.snoozeNext(minutes: 15))")
        if let habit = app.habitEntities().first {
            print("INTENT log-habit: \((try? app.logHabit(id: habit.id)) ?? "failed")")
        }
        if let item = WidgetSnapshot.actionable(app.widgets?.makeSnapshot().day(at: Date()).items ?? [], at: Date()) {
            WidgetActionDispatcher.dispatch(.complete(reminderID: item.reminderID, occurrence: item.occurrence))
            let done = app.widgets?.makeSnapshot().items.first { $0.id == item.id }?.status == .done
            print("INTENT widget-done: \(item.title) done=\(done)")
        }
        print("INTENT whats-next-after: \(app.whatsNextText())")
    }

    private static let sampleRelease = try? ReleaseInfo.decode(Data("""
        {"tag_name": "v1.2.0", "name": "Dayglim 1.2.0", "draft": false, "prerelease": false, "assets": [],
         "html_url": "https://github.com/uxshihab/Dayglim/releases/tag/v1.2.0", "published_at": "2026-12-23T10:00:00Z",
         "body": "## What's new\\n- **Notifications one by one**, each with Done, Snooze and Skip\\n- Setup asks for notifications first\\n- Dayglim tells you when a new version is out\\n\\n## Install\\n1. Hidden here"}
        """.utf8))

    private func pause(_ seconds: Double) async {
        try? await Task.sleep(for: .seconds(seconds))
    }

    private func save(_ window: NSWindow, as name: String) {
        let url = directory.appendingPathComponent("\(name).png")
        // Prefer the window server's composited image: it includes materials and glass that
        // drawing the view hierarchy can't reproduce.
        if let image = windowServerImage(of: window), image.width > 1 {
            if let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) {
                try? data.write(to: url)
                print("snapshot \(name): window server")
                return
            }
        }
        guard let view = window.contentView?.superview ?? window.contentView else { return }
        save(view, as: name)
    }

    private func save(_ view: NSView, as name: String) {
        view.layoutSubtreeIfNeeded()
        guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
        view.cacheDisplay(in: view.bounds, to: rep)
        guard let data = rep.representation(using: .png, properties: [:]) else { return }
        try? data.write(to: directory.appendingPathComponent("\(name).png"))
        print("snapshot \(name): view drawing")
    }

    /// `CGWindowListCreateImage` for one of our own windows (no screen recording permission
    /// needed). Looked up at runtime because the macOS 15+ SDK marks it unavailable.
    private func windowServerImage(of window: NSWindow) -> CGImage? {
        typealias CreateImage = @convention(c) (CGRect, UInt32, UInt32, UInt32) -> Unmanaged<CGImage>?
        guard let symbol = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "CGWindowListCreateImage") else { return nil }
        guard window.windowNumber > 0 else { return nil }
        let create = unsafeBitCast(symbol, to: CreateImage.self)
        let includingWindow: UInt32 = 1 << 3
        let ignoreFramingAndBestResolution: UInt32 = (1 << 0) | (1 << 3)
        return create(.null, includingWindow, UInt32(window.windowNumber), ignoreFramingAndBestResolution)?
            .takeRetainedValue()
    }
}
/// The widgets at their macOS sizes, with the rounded background the desktop gives them.
private struct WidgetGallery: View {
    let snapshot: WidgetSnapshot
    let now: Date

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack(alignment: .top, spacing: 20) {
                frame(170, 170) { TodayWidgetContent(snapshot: snapshot, date: now, family: .systemSmall) }
                frame(364, 170) { TodayWidgetContent(snapshot: snapshot, date: now, family: .systemMedium) }
                frame(170, 170) { HabitsWidgetContent(snapshot: snapshot, date: now, family: .systemSmall) }
            }
            HStack(alignment: .top, spacing: 20) {
                frame(364, 382) { TodayWidgetContent(snapshot: snapshot, date: now, family: .systemLarge) }
                VStack(spacing: 20) {
                    frame(364, 170) { HabitsWidgetContent(snapshot: snapshot, date: now, family: .systemMedium) }
                    frame(170, 170) { TodayWidgetContent(snapshot: nil, date: now, family: .systemSmall) }
                }
            }
        }
        .padding(20)
        .frame(width: 800, height: 660, alignment: .topLeading)
        .background(Color(nsColor: .underPageBackgroundColor))
    }

    private func frame<Content: View>(_ width: CGFloat, _ height: CGFloat, @ViewBuilder content: () -> Content) -> some View {
        content()
            .padding(16)
            .frame(width: width, height: height)
            .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color(nsColor: .windowBackgroundColor)))
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .shadow(color: .black.opacity(0.15), radius: 6, y: 2)
    }
}
#endif
