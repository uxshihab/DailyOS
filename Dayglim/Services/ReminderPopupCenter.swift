import AppKit
import Observation
import SwiftUI

/// Dayglim's own notifications: waits for each reminder's time, then floats its card in a
/// corner of the screen, over any app, without taking the keyboard.
@MainActor
@Observable
final class ReminderPopupCenter {
    /// Every card there is. One is on screen at a time, and the others wait here for their turn.
    private(set) var cards: [PopupCard] = []
    /// The card on screen.
    private(set) var shown: PopupCard?
    /// Which corner cards float in, how big they are and how they look.
    private(set) var layout = Prefs.popupLayout()
    /// The next reminder to pop up, for Settings.
    private(set) var nextReminder: PopupItem?

    /// Called with reminders that have just come due.
    @ObservationIgnored var onDue: (([PopupItem]) -> Void)?
    /// Called at least once a minute while something waits, and just as it comes due.
    @ObservationIgnored var onLook: (() -> Void)?
    /// Called with a card when it shows for the first time.
    @ObservationIgnored var onShow: ((PopupCard) -> Void)?
    /// Asked, with how late the earliest one is, before anything due pops up.
    @ObservationIgnored var shouldWait: ((TimeInterval) -> Bool)?
    @ObservationIgnored private(set) var panel: NSPanel?
    @ObservationIgnored private var hosting: NSView?
    @ObservationIgnored private let makeContent: (ReminderPopupCenter) -> AnyView
    @ObservationIgnored private var queue = PopupQueue()
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var fitTask: Task<Void, Never>?
    @ObservationIgnored private var activity: NSObjectProtocol?
    /// Someone is pointing at the card or using its menu, so it stays, and shows its buttons.
    private(set) var isHeld = false
    /// How many of its five dots each card has left.
    private(set) var dots: [UUID: Int] = [:]
    @ObservationIgnored private var stays: [UUID: Stay] = [:]
    @ObservationIgnored private var stayTimer: Timer?
    @ObservationIgnored private var lastTick = Date()
    @ObservationIgnored private var menuObservers: [NSObjectProtocol] = []
    @ObservationIgnored private var isMenuOpen = false
    /// Where the pointer was when a card came. Resting there doesn't hold the card; moving over it does.
    @ObservationIgnored private var restingPointer: NSPoint?
    /// Height of the settled card with its margins; `nil` while it moves.
    @ObservationIgnored private var settledHeight: CGFloat?
    /// Out of sight during a presentation or in full screen; cards come back afterwards.
    @ObservationIgnored private var isSuspended = false

    /// Seconds until the next card, once one has gone.
    @ObservationIgnored private var gap: TimeInterval = 0

    /// Long enough for the slowest entrance or exit to finish.
    private static let settleTime: Duration = .seconds(0.7)
    /// Between two cards, so they come one after the other, and a second click doesn't answer the next one.
    static let pauseBetween: TimeInterval = 0.8

    init(makeContent: @escaping (ReminderPopupCenter) -> AnyView) {
        self.makeContent = makeContent
    }

    var pendingCount: Int { queue.pending.count }
    var nextFire: Date? { queue.nextFire }

    // MARK: Schedule

    func replaceOccurrences(with items: [PopupItem]) {
        // A reminder due this very second is no longer in the new plan, so show it first.
        fireDue()
        queue.replaceOccurrences(with: items, now: Date())
        arm()
    }

    func add(_ item: PopupItem) {
        queue.add(item)
        arm()
    }

    func removePending(prefix: String) {
        queue.removePending(prefix: prefix)
        arm()
    }

    /// Keeps anything already due and waiting for a better moment.
    func removeUpcoming() {
        queue.removeUpcoming(after: Date())
        arm()
    }

    func removeAllPending() {
        queue.removeAll()
        arm()
    }

    /// Answered somewhere else (Today, the menu bar, a widget): drop it here too.
    func remove(reminderID: UUID, occurrence: Date) {
        queue.remove(reminderID: reminderID, occurrence: occurrence)
        arm()
        dismiss { $0.reminderID == reminderID && $0.occurrence == occurrence && !$0.isPreview }
    }

    func removeAll(for reminderID: UUID) {
        queue.removeAll(for: reminderID)
        arm()
        dismiss { $0.reminderID == reminderID }
    }

    private func arm() {
        timer?.invalidate()
        timer = nil
        if nextReminder != queue.nextReminder { nextReminder = queue.nextReminder }
        guard let next = queue.nextFire else {
            if let activity { ProcessInfo.processInfo.endActivity(activity) }
            activity = nil
            return
        }
        if activity == nil {
            // Without this, App Nap can delay timers by minutes while the window is closed.
            activity = ProcessInfo.processInfo.beginActivity(options: .userInitiatedAllowingIdleSystemSleep,
                                                             reason: "Waiting to show a reminder")
        }
        // Looking at least once a minute keeps up with sleep and clock changes.
        // Something still here after its time is waiting for a better moment: look again in a
        // second while you type, and less often through a hold or a long break.
        let late = -next.timeIntervalSinceNow
        let delay = late < 0 ? min(max(-late, 0.05), 60) : (late < TypingPause.longestWait ? 1 : 15)
        let timer = Timer(timeInterval: delay, repeats: false) { [weak self] _ in
            Task { @MainActor in
                self?.onLook?()
                self?.fireDue()
                self?.arm()
            }
        }
        timer.tolerance = min(delay * 0.1, 1)
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func fireDue() {
        let now = Date()
        guard let next = queue.nextFire, next <= now, shouldWait?(now.timeIntervalSince(next)) != true else { return }
        let due = queue.takeDue(now: now)
        if !due.isEmpty { onDue?(due) }
    }

    // MARK: Cards

    /// Takes in a card, which shows now or when its turn comes. Returns whether it's a new one.
    @discardableResult
    func present(_ card: PopupCard) -> Bool {
        guard cards.present(card) else { return false }
        // Nothing else is there, or it takes the place of its own older time.
        let isReplacing = shown.map { old in !cards.contains { $0.id == old.id } } ?? false
        if cards.count == 1 || isReplacing { show(card) }
        startTicking()
        return true
    }

    private func show(_ card: PopupCard) {
        gap = 0
        // What the last card used stays until now, as it could still be seen leaving.
        stays = stays.filter { id, _ in cards.contains { $0.id == id } }
        dots = dots.filter { stays[$0.key] != nil }
        if isHeld { isHeld = false }
        let isNew = stays[card.id] == nil
        if isNew {
            let seconds = CardStay.seconds(UserDefaults.standard.integer(forKey: Prefs.cardSeconds))
            stays[card.id] = Stay(since: Date(), left: seconds, whole: seconds)
            if card.leavesByItself { dots[card.id] = 5 }
        } else {
            stays[card.id]?.since = Date()
        }
        restingPointer = NSEvent.mouseLocation
        openPanel(for: card)
        // The panel is already on screen, so the card's entrance is animated.
        withAnimation(card.animation.animation(reduceMotion: reduceMotion)) { shown = card }
        fitSoon()
        guard isNew else { return }
        onShow?(card)
        NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested, userInfo: [
            .announcement: "\(card.title). \(card.body)",
            .priority: NSAccessibilityPriorityLevel.high.rawValue,
        ])
    }

    /// Takes the card off the screen. If others wait, the next one comes after a moment.
    private func clear() {
        guard let card = shown else { return }
        gap = Self.pauseBetween
        withAnimation(card.animation.animation(reduceMotion: reduceMotion)) { shown = nil }
        fitSoon()
    }

    func dismiss(_ card: PopupCard) {
        dismiss { $0.id == card.id }
    }

    func dismissAll() {
        dismiss { _ in true }
    }

    func dismiss(where matches: (PopupCard) -> Bool) {
        guard cards.contains(where: matches) else { return }
        cards.removeAll(where: matches)
        if let shown, !cards.contains(where: { $0.id == shown.id }) { clear() }
        if cards.isEmpty { stopTicking() }
    }

    // MARK: Time on screen

    private struct Stay {
        var since: Date
        var left: TimeInterval
        let whole: TimeInterval
    }

    /// When a card came up, which tells how far its friend is with acting it out.
    func since(_ card: PopupCard) -> Date { stays[card.id]?.since ?? Date() }

    private func startTicking() {
        guard stayTimer == nil else { return }
        lastTick = Date()
        let timer = Timer(timeInterval: 0.1, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
        RunLoop.main.add(timer, forMode: .common)
        stayTimer = timer
        let center = NotificationCenter.default
        menuObservers = [
            center.addObserver(forName: NSMenu.didBeginTrackingNotification, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in self?.isMenuOpen = true }
            },
            center.addObserver(forName: NSMenu.didEndTrackingNotification, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in self?.isMenuOpen = false }
            },
        ]
    }

    private func stopTicking() {
        stayTimer?.invalidate()
        stayTimer = nil
        menuObservers.forEach { NotificationCenter.default.removeObserver($0) }
        menuObservers = []
        isMenuOpen = false
    }

    private func tick() {
        let now = Date()
        // Sleep in between doesn't use up a card's time.
        let passed = min(max(now.timeIntervalSince(lastTick), 0), 0.5)
        lastTick = now
        guard !isSuspended else { return }
        let held = isMenuOpen && isHeld || isPointedAt
        if shown != nil, isHeld != held { withAnimation(.easeOut(duration: 0.15)) { isHeld = held } }
        pass(passed)
    }

    /// Uses up the time of the card on screen, lets go of it when it has none left, and brings the next one.
    func pass(_ seconds: TimeInterval) {
        guard !isSuspended, let next = cards.inTurn.first else { return }
        guard let card = shown else {
            gap -= seconds
            if gap <= 0 { show(next) }
            return
        }
        guard !isHeld else { return }
        // It waits for an answer, or isn't the sample that was asked for: it lets the other one go first, and comes back.
        guard card.id == next.id else { return clear() }
        guard card.leavesByItself, var stay = stays[card.id] else { return }
        stay.left -= seconds
        stays[card.id] = stay
        let count = max(Int((stay.left / stay.whole * 5).rounded(.up)), 0)
        if dots[card.id] != count { dots[card.id] = count }
        if stay.left <= 0 { dismiss(card) }
    }

    private var isPointedAt: Bool {
        guard let shown, let panel, panel.isVisible, let settledHeight else { return false }
        let pointer = NSEvent.mouseLocation
        if let resting = restingPointer {
            guard resting != pointer else { return false }
            restingPointer = nil
        }
        let margin = layout.corner.margin
        let height = settledHeight - margin.top - margin.bottom
        let bottom = layout.corner.isTop ? panel.frame.maxY - margin.top - height : panel.frame.minY + margin.bottom
        let whole = NSRect(x: panel.frame.minX + margin.leading, y: bottom, width: width(for: shown), height: height)
        guard layout.style == .onTop, shown.weekly == nil else { return whole.contains(pointer) }
        // Above the card there's only the friend.
        let metrics = layout.size.metrics
        let friend = NSRect(x: whole.minX + metrics.friendInset, y: whole.maxY - metrics.headroom, width: metrics.picture, height: metrics.headroom)
        return friend.contains(pointer) || NSRect(x: whole.minX, y: whole.minY, width: whole.width, height: height - metrics.headroom).contains(pointer)
    }

    func setSuspended(_ suspended: Bool) {
        guard isSuspended != suspended else { return }
        isSuspended = suspended
        if suspended { panel?.orderOut(nil) } else if shown != nil { panel?.orderFrontRegardless() }
    }

    /// The weekly summary needs at least the regular width.
    func width(for card: PopupCard?) -> CGFloat {
        let width = layout.size.metrics.width
        return card?.weekly != nil ? max(width, PopupSize.regular.metrics.width) : width
    }

    private var reduceMotion: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

    /// Moves, resizes and restyles what's on screen after a change in Settings.
    func apply(_ layout: PopupLayout) {
        guard self.layout != layout else { return }
        self.layout = layout
        guard let shown else { return }
        setHeight(CGFloat.greatestFiniteMagnitude, for: shown)
        fitSoon()
    }

    // MARK: Panel

    /// Opens the panel as tall as the screen, so nothing is clipped while the card moves.
    private func openPanel(for card: PopupCard) {
        let panel = panel ?? makePanel()
        self.panel = panel
        if shown == nil { screen = Self.activeScreen }
        settledHeight = nil
        setHeight(CGFloat.greatestFiniteMagnitude, for: card)
        if !isSuspended { panel.orderFrontRegardless() }
    }

    /// Once the card has settled, trims the panel to it so it doesn't cover what's beneath.
    private func fitSoon() {
        fitTask?.cancel()
        fitTask = Task { [weak self] in
            try? await Task.sleep(for: Self.settleTime)
            guard !Task.isCancelled, let self else { return }
            if shown == nil {
                panel?.orderOut(nil)
                if isHeld { isHeld = false }
            } else if let hosting {
                let height = hosting.fittingSize.height
                setHeight(height, for: shown)
                settledHeight = height
            }
        }
    }

    @ObservationIgnored private var screen: NSScreen?

    /// The screen you're using: the one with the pointer.
    private static var activeScreen: NSScreen? {
        NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main
    }

    private func setHeight(_ height: CGFloat, for card: PopupCard?) {
        // A display can be unplugged while a card is up.
        guard let panel, let area = (screen.flatMap { NSScreen.screens.contains($0) ? $0 : nil } ?? Self.activeScreen)?.visibleFrame
        else { return }
        let margin = layout.corner.margin
        let size = CGSize(width: width(for: card) + margin.leading + margin.trailing, height: height)
        panel.setFrame(layout.corner.frame(for: size, in: area), display: true)
    }

    private func makePanel() -> NSPanel {
        let panel = OverlayPanel(contentRect: NSRect(x: 0, y: 0, width: 400, height: 300),
                               styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.isOpaque = false
        panel.backgroundColor = .clear
        // The cards draw their own shadow.
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.becomesKeyOnlyIfNeeded = true
        panel.isReleasedWhenClosed = false
        panel.animationBehavior = .none
        panel.setAccessibilityLabel(String(localized: "Dayglim reminders"))

        // Inside a plain view, so SwiftUI's size doesn't drive the window's.
        let container = NSView()
        let hosting = FirstClickHostingView(rootView: makeContent(self))
        hosting.frame = container.bounds
        hosting.autoresizingMask = [.width, .height]
        container.addSubview(hosting)
        panel.contentView = container
        self.hosting = hosting
        return panel
    }
}

/// Can take the keyboard when clicked for it, but never becomes the main window.
final class OverlayPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

/// The first click on a button works, even though another app is active.
final class FirstClickHostingView: NSHostingView<AnyView> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}
