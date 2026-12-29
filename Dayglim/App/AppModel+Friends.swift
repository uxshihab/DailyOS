import Foundation

/// How reminders behave: with a report or without, who has the day off, and who comes next.
extension AppModel {
    private var store: UserDefaults { .standard }

    /// With a report, cards ask for an answer and answers are counted. Without one, reminders only come and go.
    var keepsReport: Bool { store.bool(forKey: Prefs.keepReport) }

    /// The first time this version runs: whoever has been answering keeps their ticks and
    /// streaks, and is told once that cards now leave by themselves. For someone new, nothing is
    /// counted unless they ask.
    func chooseHowToRemind() {
        // Not `object(forKey:)`, which would answer with the default.
        let saved = store.persistentDomain(forName: Bundle.main.bundleIdentifier ?? "") ?? [:]
        guard saved[Prefs.keepReport] == nil else { return }
        let logs = reminderStore.logs(from: .distantPast, to: .distantFuture)
        store.set(logs.contains { $0.status != .snoozed }, forKey: Prefs.keepReport)
        if !reminderStore.allReminders().isEmpty { store.set(true, forKey: Prefs.explainsLeaving) }
    }

    // MARK: A day off

    /// Friends who have the day off. They're back tomorrow.
    var offToday: Set<Friend> { DayNote.off(store.string(forKey: Prefs.offToday) ?? "", on: Date()) }

    func setOff(_ isOff: Bool, for friend: Friend) {
        var friends = offToday
        if isOff { friends.insert(friend) } else { friends.remove(friend) }
        store.set(DayNote.write(off: friends, on: Date()), forKey: Prefs.offToday)
        if isOff { popups.dismiss { $0.reminderID != nil && !$0.isPreview && Friend($0.category) == friend } }
        scheduleNotificationRefresh()
        menuBar?.refresh()
    }

    /// The switch on a friend's card. All of theirs may have been switched off one by one.
    func turn(_ day: FriendDay, on isOn: Bool) {
        if isOn, day.active.isEmpty { day.reminders.forEach { setEnabled(true, for: $0) } }
        setOff(!isOn, for: day.friend)
        showToast(isOn ? String(localized: "\(day.friend.title) is back on") : String(localized: "\(day.friend.title) is off for today"))
    }

    // MARK: Breaks

    /// Breaks taken today, noticed by time away or led on screen.
    var breaksToday: Int { DayNote.breaks(store.string(forKey: Prefs.breaksToday) ?? "", on: Date()) }

    func countBreak() {
        store.set(DayNote.write("\(breaksToday + 1)", on: Date()), forKey: Prefs.breaksToday)
    }

    // MARK: Next

    /// Nothing pops up before this: now, or when a pause ends.
    func awake(at now: Date = Date()) -> Date { max(now, pausedUntil ?? now) }

    /// What will pop up next, over the coming week.
    func upcoming(_ count: Int, now: Date = Date()) -> [ReminderOccurrence] {
        guard store.bool(forKey: Prefs.notificationsEnabled) else { return [] }
        let start = now.addingTimeInterval(-86_400), end = now.addingTimeInterval(7 * 86_400)
        let from = awake(at: now), quiet = Prefs.quietHours(), off = offToday
        let all = OccurrenceBuilder.occurrences(from: start, to: end, reminders: reminderStore.allReminders(),
                                                logs: reminderStore.logs(from: start, to: end))
        let coming = all.filter { occurrence in
            guard !occurrence.isResolved, occurrence.dueDate > from, !occurrence.isSilenced(by: quiet) else { return false }
            return !(off.contains(occurrence.reminder.friend) && Calendar.current.isDate(occurrence.dueDate, inSameDayAs: now))
        }
        return Array(coming.sorted { $0.dueDate < $1.dueDate }.prefix(count))
    }
}
