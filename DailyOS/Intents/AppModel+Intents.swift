import AppIntents
import Foundation

/// What Shortcuts and Siri actions do, written against the app model so the same rules
/// serve the widgets and these actions: they act on the earliest reminder whose time has
/// come, and never on one that's still ahead.
extension AppModel {
    func todayForIntents(now: Date = Date()) -> WidgetSnapshot.Day {
        (widgets ?? WidgetBridge(app: self, store: nil)).makeSnapshot(now: now).day(at: now)
    }

    func whatsNextText(now: Date = Date()) -> String {
        guard !reminderStore.allReminders().isEmpty else {
            return String(localized: "You don't have any reminders yet. Open Dayglim to add some.")
        }
        // Without a report there's nothing to count up, only who comes next.
        guard keepsReport else {
            guard let next = upcoming(1, now: now).first, Calendar.current.isDate(next.dueDate, inSameDayAs: now) else {
                return String(localized: "That's everyone for today.")
            }
            return String(localized: "Next: \(next.reminder.title + ", " + Formatters.time(next.dueDate))")
        }
        return WidgetSnapshot.summary(of: todayForIntents(now: now), now: now, timeFormatter: { Formatters.time($0) })
    }

    func completeNext(category: ReminderCategory?, now: Date = Date()) -> String {
        let day = todayForIntents(now: now)
        let candidates = category.map { wanted in day.items.filter { $0.category == wanted } } ?? day.items
        guard let item = WidgetSnapshot.actionable(candidates, at: now),
              let reminder = reminderStore.reminder(with: item.reminderID) else {
            if let next = WidgetSnapshot.queue(candidates, at: now).first { return notDueText(next) }
            if let category { return String(localized: "There are no \(category.title.lowercased()) reminders left today.") }
            return String(localized: "There's nothing left to do today.")
        }
        complete(reminder, occurrence: item.occurrence)
        let updated = todayForIntents(now: now)
        return String(localized: "Marked \(item.title) as done. \(updated.completed) of \(updated.total) done today.")
    }

    func snoozeNext(minutes: Int, now: Date = Date()) -> String {
        let day = todayForIntents(now: now)
        guard let item = WidgetSnapshot.actionable(day.items, at: now),
              let reminder = reminderStore.reminder(with: item.reminderID) else {
            if let next = day.focus { return notDueText(next) }
            return String(localized: "There's nothing left to snooze today.")
        }
        let duration = min(max(minutes, 1), 240)
        snooze(reminder, occurrence: item.occurrence, minutes: duration)
        return String(localized: "Snoozed \(item.title) for \(Formatters.duration(minutes: duration)).")
    }

    private func notDueText(_ next: WidgetSnapshot.Item) -> String {
        String(localized: "Nothing is due yet. Next: \(next.title) at \(Formatters.time(next.dueDate)).")
    }

    func logHabit(id: UUID, now: Date = Date()) throws -> String {
        guard let habit = habitStore.habit(with: id) else { throw DailyOSIntentError.habitMissing }
        habitStore.increment(habit, on: now)
        let progress = habit.progress()
        let count = progress.count(on: now)
        let goal = max(habit.targetCount, 1)
        if goal == 1 { return String(localized: "Logged \(habit.name).") }
        let unit = habit.unit.isEmpty ? "" : " \(habit.unit)"
        return count >= goal ? String(localized: "Logged \(habit.name): \(count) of \(goal)\(unit). Goal reached!")
                             : String(localized: "Logged \(habit.name): \(count) of \(goal)\(unit).")
    }

    func progressSummary(now: Date = Date()) -> (percent: Int, text: String) {
        let day = todayForIntents(now: now)
        let percent = Int((day.progress * 100).rounded())
        guard day.total > 0 else { return (0, String(localized: "Nothing is scheduled for today.")) }
        var text = String(localized: "\(day.completed) of \(day.total) done today (\(Formatters.percent(Double(percent) / 100))).")
        if day.overdue > 0 { text += " " + String(localized: "\(day.overdue) overdue.") }
        let habits = habitStore.allHabits().filter { !$0.isArchived && $0.progress().isScheduled(on: now) }
        if !habits.isEmpty {
            let done = habits.filter { $0.progress().isComplete(on: now) }.count
            text += " " + String(localized: "Habits: \(done) of \(habits.count).")
        }
        return (percent, text)
    }

    func habitEntities() -> [HabitEntity] {
        habitStore.allHabits().filter { !$0.isArchived }.map {
            HabitEntity(id: $0.uuid, name: $0.name, symbolName: $0.symbolName)
        }
    }

    /// Lets Siri recognise habit names in "Log <habit> in Dayglim". Only when the names
    /// change, not on every check-in.
    func habitsChanged() {
        guard !isPreview, !isDemo else { return }
        let names = habitEntities().map(\.name)
        guard names != HabitPhraseState.lastNames else { return }
        HabitPhraseState.lastNames = names
        DailyOSShortcuts.updateAppShortcutParameters()
    }
}

@MainActor
private enum HabitPhraseState {
    static var lastNames: [String]?
}
