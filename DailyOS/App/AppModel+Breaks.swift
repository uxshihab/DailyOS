import AppKit
import SwiftUI

/// Pausing every reminder, quiet hours, and guided breaks.
extension AppModel {
    // MARK: Pause

    var isPaused: Bool { pausedUntil.map { $0 > Date() } ?? false }

    /// "until 3:30 PM" or "until tomorrow".
    var pauseText: String? {
        guard isPaused, let pausedUntil else { return nil }
        // Ending exactly at midnight is "until tomorrow"; an hour from 11:30 PM is a time.
        let isMidnight = pausedUntil == Calendar.current.startOfDay(for: pausedUntil)
        return isMidnight ? String(localized: "until tomorrow") : String(localized: "until \(Formatters.time(pausedUntil))")
    }

    /// "Quiet until 3:30 PM", while it lasts.
    var quietUntilText: String? {
        guard isPaused, let pausedUntil else { return nil }
        return pausedUntil == Calendar.current.startOfDay(for: pausedUntil) ? String(localized: "Quiet until tomorrow")
            : String(localized: "Quiet until \(Formatters.time(pausedUntil))")
    }

    /// Nothing pops up until the pause ends.
    func pauseReminders(_ option: PauseOption) {
        pauseReminders(until: option.end(from: Date()))
    }

    func pauseReminders(until end: Date) {
        UserDefaults.standard.set(end, forKey: Prefs.pausedUntil)
        pausedUntil = end
        popups.dismissAll()
        pauseChanged()
        showToast(quietUntilText ?? "")
    }

    func resumeReminders() {
        UserDefaults.standard.removeObject(forKey: Prefs.pausedUntil)
        pausedUntil = nil
        pauseChanged()
    }

    /// Picks up a pause from before Dayglim was last quit.
    func restorePause() {
        pausedUntil = UserDefaults.standard.object(forKey: Prefs.pausedUntil) as? Date
        if pausedUntil != nil { isPaused ? watchPause() : resumeReminders() }
    }

    private func pauseChanged() {
        withdrawSnoozes()
        menuBar?.redraw()
        watchPause()
    }

    /// Clears the pause when its time comes. Checking once a minute keeps up with sleep and
    /// clock changes.
    private func watchPause() {
        pauseTask?.cancel()
        guard pausedUntil != nil else { return }
        pauseTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let left = self?.pausedUntil?.timeIntervalSinceNow else { return }
                if left <= 0 {
                    self?.resumeReminders()
                    return
                }
                try? await Task.sleep(for: .seconds(min(left, 60)))
            }
        }
    }

    // MARK: Quiet hours

    /// "Quiet hours until 7:00 PM", while they last.
    var quietText: String? {
        Prefs.quietHours().end(after: Date()).map { String(localized: "Quiet hours until \(Formatters.time($0))") }
    }

    func turnOffQuietHours() {
        UserDefaults.standard.set(false, forKey: Prefs.quietHoursEnabled)
        quietHoursChanged()
        showToast(String(localized: "Quiet hours are off"))
    }

    func quietHoursChanged() {
        scheduleNotificationRefresh()
        menuBar?.refresh()
    }

    // MARK: Guided breaks

    /// The guide for a popup, unless guided breaks are turned off.
    func breakGuide(for card: PopupCard) -> BreakGuide? {
        guard UserDefaults.standard.bool(forKey: Prefs.guidedBreaks), card.reminderID != nil || card.isPreview else { return nil }
        return BreakGuide.guide(for: card.category, title: card.title)
    }

    /// Covers the screen with a countdown. The reminder is marked done when it ends.
    func startBreak(_ card: PopupCard, guide: BreakGuide, seconds: Int? = nil) {
        guard breakSession == nil else { return }
        let store = UserDefaults.standard
        let length = seconds ?? {
            switch guide {
            case .eyes: max(store.integer(forKey: Prefs.eyeBreakSeconds), 5)
            case .movement: max(store.integer(forKey: Prefs.movementBreakSeconds), 5)
            case .breathing: BreakGuide.breathingSeconds
            }
        }()
        popups.dismiss(card)
        breakSession = BreakSession(card: card, guide: guide, start: Date(), duration: TimeInterval(length))
        updatePopupVisibility()
        breakScreen.show(app: self)
        announce("\(card.title). \(guide.steps[0])")
        breakTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(length))
            if !Task.isCancelled { self?.finishBreak() }
        }
    }

    /// Time's up, or "I'm Done": marks the reminder done and closes after a moment.
    func finishBreak() {
        guard let session = breakSession, !session.isFinished else { return }
        breakTask?.cancel()
        withAnimation(.smooth) { breakSession?.isFinished = true }
        let card = session.card
        if !card.isPreview, let id = card.reminderID, let reminder = reminderStore.reminder(with: id) {
            complete(reminder, occurrence: card.occurrence)
        }
        countBreak()
        playDefaultSound()
        announce(String(localized: "Break finished"))
        breakTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1.6))
            if !Task.isCancelled { self?.closeBreak() }
        }
    }

    /// Leaves without finishing: the reminder's card comes back, so nothing is lost.
    func cancelBreak() {
        guard let session = breakSession, !session.isFinished else { return }
        breakTask?.cancel()
        closeBreak()
        guard !session.card.isPreview, !isPaused else { return }
        var card = session.card
        card.sound = nil
        popups.present(card)
    }

    private func closeBreak() {
        breakTask = nil
        breakScreen.close()
        breakSession = nil
        updatePopupVisibility()
    }

    /// Settings → Guided Breaks → Try It.
    func previewBreak() {
        startBreak(PopupCard(occurrence: Date(), title: String(localized: "20-20-20 eye break"), body: "", category: .eyeCare, isPreview: true),
                   guide: .eyes)
    }

    /// Cards never cover a presentation, a full-screen app or a break.
    func updatePopupVisibility() {
        popups.setSuspended(breakSession != nil || holdReason.map { !$0.isAway } ?? false)
    }

    /// Whether a popup that's due should hold on a little longer.
    func shouldPopupWait(overdueBy seconds: TimeInterval) -> Bool {
        if breakSession != nil || holdReason != nil { return true }
        guard UserDefaults.standard.bool(forKey: Prefs.waitWhileTyping) else { return false }
        let sinceLastKey = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .keyDown)
        return TypingPause.shouldWait(sinceLastKey: sinceLastKey, overdueBy: seconds)
    }

    private func announce(_ text: String) {
        NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested, userInfo: [
            .announcement: text, .priority: NSAccessibilityPriorityLevel.high.rawValue,
        ])
    }
}
