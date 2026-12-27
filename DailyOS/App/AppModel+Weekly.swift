import SwiftUI

/// The weekly summary: once a week as a card, and any time in Report.
extension AppModel {
    static let weeklyPrefix = "weekly."

    func weeklySummary(now: Date = Date()) -> WeeklySummary {
        let calendar = Calendar.current
        let start = calendar.date(byAdding: .day, value: -15, to: calendar.startOfDay(for: now)) ?? now
        return .make(reminders: reminderStore.allReminders().map(\.snapshot),
                     logs: reminderStore.logs(from: start, to: now.addingTimeInterval(1)).map(\.snapshot),
                     streaks: habitStore.allHabits().filter { !$0.isArchived }.map {
                         WeeklySummary.Streak(habit: $0.name, days: $0.progress().currentStreak(asOf: now))
                     }, now: now)
    }

    /// Puts the next summary in the queue, no earlier than `start`.
    func planWeeklySummary(from start: Date) {
        popups.removePending(prefix: Self.weeklyPrefix)
        let store = UserDefaults.standard
        guard store.bool(forKey: Prefs.weeklySummary), keepsReport, !isDemo else { return }
        guard let last = store.object(forKey: Prefs.lastWeeklySummary) as? Date else {
            // A new install starts with next week's.
            store.set(Date(), forKey: Prefs.lastWeeklySummary)
            return planWeeklySummary(from: start)
        }
        guard let fire = Prefs.weeklySchedule(from: store).nextFire(after: start, lastShown: last,
                                                                    quietHours: Prefs.quietHours(from: store)) else { return }
        popups.add(PopupItem(identifier: Self.weeklyPrefix + "summary", reminderID: nil, occurrence: fire, fireDate: fire))
    }

    /// The card for a summary that's due, or `nil` in a week with nothing to tell.
    func weeklyCard(now: Date = Date()) -> PopupCard? {
        let summary = weeklySummary(now: now)
        guard !summary.isEmpty else { return nil }
        return PopupCard(occurrence: now, title: String(localized: "Your week"), body: summary.text,
                         category: .productivity, weekly: summary)
    }

    /// Settings → Weekly Summary → Show It Now.
    func showWeeklySummaryNow() {
        guard let card = weeklyCard() else { return showToast(String(localized: "There's nothing to sum up yet")) }
        popups.present(card)
    }
}
