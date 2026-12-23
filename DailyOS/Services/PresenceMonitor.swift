import AppKit
import CoreGraphics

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

    private var isLocked = false
    private var isScreenSaverRunning = false
    private var areDisplaysAsleep = false
    private var isSystemAsleep = false
    private var isSessionInactive = false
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
        let reading = PresenceSample(date: Date(), idleSeconds: Self.idleSeconds(),
                                     isLocked: isLocked,
                                     isAsleep: isScreenSaverRunning || areDisplaysAsleep || isSystemAsleep || isSessionInactive,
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

    /// Whether the frontmost app (other than DailyOS) has a window covering a whole screen,
    /// as full-screen apps, presentations and full-screen video do. Window bounds and owners
    /// are available without screen recording permission; window titles are not needed.
    private func frontmostAppIsFullScreen() -> Bool {
        guard let front = NSWorkspace.shared.frontmostApplication else { return false }
        // While DailyOS itself is in front (say, its panel opened over a full-screen app),
        // keep the last answer so opening the panel doesn't end a hold.
        if front.processIdentifier == ProcessInfo.processInfo.processIdentifier { return lastFullScreen }

        let screenSizes = NSScreen.screens.map(\.frame.size)
        let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
            as? [[String: Any]] ?? []
        let isFullScreen = windows.contains { window in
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
        on(distributed, "com.apple.screenIsLocked") { $0.isLocked = true }
        on(distributed, "com.apple.screenIsUnlocked") { $0.isLocked = false }
        on(distributed, "com.apple.screensaver.didstart") { $0.isScreenSaverRunning = true }
        on(distributed, "com.apple.screensaver.didstop") { $0.isScreenSaverRunning = false }

        let workspace = NSWorkspace.shared.notificationCenter
        on(workspace, NSWorkspace.screensDidSleepNotification.rawValue) { $0.areDisplaysAsleep = true }
        on(workspace, NSWorkspace.screensDidWakeNotification.rawValue) { $0.areDisplaysAsleep = false }
        on(workspace, NSWorkspace.willSleepNotification.rawValue) { $0.isSystemAsleep = true }
        on(workspace, NSWorkspace.didWakeNotification.rawValue) { $0.isSystemAsleep = false }
        on(workspace, NSWorkspace.sessionDidResignActiveNotification.rawValue) { $0.isSessionInactive = true }
        on(workspace, NSWorkspace.sessionDidBecomeActiveNotification.rawValue) { $0.isSessionInactive = false }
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
