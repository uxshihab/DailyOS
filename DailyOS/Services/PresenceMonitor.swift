import AppKit
import CoreGraphics
import IOKit.pwr_mgt

/// Watches what the Mac and its user are doing (input idle time, lock, sleep, screen saver,
/// full-screen apps, display mirroring) and turns it into `PresenceEvent`s with
/// `PresenceTracker`. Uses only public APIs that work in the App Sandbox without extra
/// permissions.
@MainActor
final class PresenceMonitor {
    /// Called with each batch of hold and break events.
    var onEvents: (([PresenceEvent]) -> Void)?
    /// Called after every sample, for live status (time at the Mac, current hold).
    var onUpdate: (() -> Void)?

    private(set) var tracker = PresenceTracker()
    private var settings: SmartTimingSettings
    private var timer: Timer?
    private var observers: [(NotificationCenter, NSObjectProtocol)] = []

    private var signals = AwaySignals()
    private var lastFullScreen = false

    static let pollInterval: TimeInterval = 10

    init(settings: SmartTimingSettings) {
        self.settings = settings
    }

    func start() {
        guard timer == nil else { return }
        observe()
        let timer = Timer(timeInterval: Self.pollInterval, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.sample() }
        }
        timer.tolerance = 2
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        sample()
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        for (center, observer) in observers { center.removeObserver(observer) }
        observers.removeAll()
    }

    func update(settings: SmartTimingSettings) {
        self.settings = settings
        sample()
    }

    // MARK: Sampling

    func sample() {
        let now = Date()
        let idle = Self.idleSeconds()
        signals.dropEnded(lastInput: now.addingTimeInterval(-idle), screenIsLocked: Self.screenIsLocked(), now: now)
        let reading = PresenceSample(date: now, idleSeconds: idle,
                                     isLocked: signals.isLocked, isAsleep: signals.isAsleep,
                                     isFullScreen: frontmostAppIsFullScreen(),
                                     isMirroring: Self.isMirroringDisplay())
        let events = tracker.update(reading, settings: settings)
        if !events.isEmpty { onEvents?(events) }
        onUpdate?()
    }

    private static func idleSeconds() -> TimeInterval {
        guard let anyInput = CGEventType(rawValue: ~0) else { return 0 }
        return CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: anyInput)
    }

    /// What macOS says about the lock right now, or `nil` if it doesn't say.
    private static func screenIsLocked() -> Bool? {
        guard let session = CGSessionCopyCurrentDictionary() as? [String: Any] else { return nil }
        return (session["CGSSessionScreenIsLocked"] as? NSNumber)?.boolValue ?? false
    }

    /// Whether something keeps the display from sleeping, as video, calls and presentations
    /// do. Working in an ordinary full-screen window doesn't, and reminders belong there.
    /// `nil` if macOS doesn't say.
    static func isDisplayKeptAwake() -> Bool? {
        var status: Unmanaged<CFDictionary>?
        guard IOPMCopyAssertionsStatus(&status) == kIOReturnSuccess,
              let levels = status?.takeRetainedValue() as? [String: Any] else { return nil }
        return ((levels[kIOPMAssertionTypePreventUserIdleDisplaySleep as String] as? NSNumber)?.intValue ?? 0) > 0
    }

    /// Whether the frontmost app (other than DailyOS) has a window covering a whole screen
    /// and the display is kept awake. Window bounds and owners are available without screen
    /// recording permission; window titles are not needed.
    private func frontmostAppIsFullScreen() -> Bool {
        guard let front = NSWorkspace.shared.frontmostApplication else { return false }
        // While DailyOS's panel is open over a full-screen app, keep the last answer so opening
        // it doesn't end a hold. In DailyOS's own window you've left that app.
        if front.processIdentifier == ProcessInfo.processInfo.processIdentifier {
            if NSApp.keyWindow?.canBecomeMain == true { lastFullScreen = false }
            return lastFullScreen
        }

        let screenSizes = NSScreen.screens.map(\.frame.size)
        let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
            as? [[String: Any]] ?? []
        let isFullScreen = Self.isDisplayKeptAwake() != false && windows.contains { window in
            guard (window[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value == front.processIdentifier,
                  (window[kCGWindowLayer as String] as? NSNumber)?.intValue == 0,
                  let boundsInfo = window[kCGWindowBounds as String] as? NSDictionary,
                  let bounds = CGRect(dictionaryRepresentation: boundsInfo as CFDictionary) else { return false }
            return screenSizes.contains { abs($0.width - bounds.width) < 1 && abs($0.height - bounds.height) < 1 }
        }
        lastFullScreen = isFullScreen
        return isFullScreen
    }

    private static func isMirroringDisplay() -> Bool {
        var count: UInt32 = 0
        guard CGGetActiveDisplayList(0, nil, &count) == .success, count > 1 else { return false }
        var displays = [CGDirectDisplayID](repeating: 0, count: Int(count))
        guard CGGetActiveDisplayList(count, &displays, &count) == .success else { return false }
        return displays.contains { CGDisplayIsInMirrorSet($0) != 0 }
    }

    // MARK: System events

    private func observe() {
        let distributed = DistributedNotificationCenter.default()
        on(distributed, "com.apple.screenIsLocked") { $0.signals.set(.locked, true, at: Date()) }
        on(distributed, "com.apple.screenIsUnlocked") { $0.signals.set(.locked, false, at: Date()) }
        on(distributed, "com.apple.screensaver.didstart") { $0.signals.set(.screenSaver, true, at: Date()) }
        on(distributed, "com.apple.screensaver.didstop") { $0.signals.set(.screenSaver, false, at: Date()) }

        let workspace = NSWorkspace.shared.notificationCenter
        on(workspace, NSWorkspace.screensDidSleepNotification.rawValue) { $0.signals.set(.displaysAsleep, true, at: Date()) }
        on(workspace, NSWorkspace.screensDidWakeNotification.rawValue) { $0.signals.set(.displaysAsleep, false, at: Date()) }
        on(workspace, NSWorkspace.willSleepNotification.rawValue) { $0.signals.set(.systemAsleep, true, at: Date()) }
        on(workspace, NSWorkspace.didWakeNotification.rawValue) { $0.signals.set(.systemAsleep, false, at: Date()) }
        on(workspace, NSWorkspace.sessionDidResignActiveNotification.rawValue) { $0.signals.set(.otherSession, true, at: Date()) }
        on(workspace, NSWorkspace.sessionDidBecomeActiveNotification.rawValue) { $0.signals.set(.otherSession, false, at: Date()) }
        on(workspace, NSWorkspace.didActivateApplicationNotification.rawValue) { _ in }
        on(workspace, NSWorkspace.activeSpaceDidChangeNotification.rawValue) { _ in }
        on(NotificationCenter.default, NSApplication.didChangeScreenParametersNotification.rawValue) { _ in }
    }

    /// Observes `name`, applies `change`, then samples right away.
    private func on(_ center: NotificationCenter, _ name: String, _ change: @escaping @MainActor (PresenceMonitor) -> Void) {
        let observer = center.addObserver(forName: Notification.Name(name), object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                change(self)
                self.sample()
            }
        }
        observers.append((center, observer))
    }
}
