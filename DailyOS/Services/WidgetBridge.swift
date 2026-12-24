import Foundation
import WidgetKit

/// Keeps DailyOS's widgets current: writes a `WidgetSnapshot` to the shared App Group
/// folder whenever reminders or habits change (and at midnight and on wake), asks WidgetKit
/// to reload, and applies Done and habit presses made in widgets.
@MainActor
final class WidgetBridge {
    private unowned let app: AppModel
    /// `nil` when this build has no usable App Group (ad-hoc signed): widgets are then
    /// unavailable, but snapshots can still be made, e.g. for Shortcuts and Debug renders.
    let store: WidgetStore?
    private var lastWritten: WidgetSnapshot?
    private var pendingRefresh: Task<Void, Never>?
    private var isObserving = false

    init(app: AppModel, store: WidgetStore? = WidgetStore.shared) {
        self.app = app
        self.store = store
    }

    var isAvailable: Bool { store != nil }

    /// Applies presses inside DailyOS directly; with `writes`, also starts publishing
    /// snapshots and listening for presses from the widget extension.
    func start(writes: Bool) {
        WidgetActionDispatcher.handler = { [weak self] action in self?.apply(action) }
        guard writes, let store else { return }
        observeActions(store)
        processInbox()
        refreshNow()
    }

    func scheduleRefresh() {
        guard store != nil, isObserving else { return }
        pendingRefresh?.cancel()
        pendingRefresh = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled else { return }
            self?.refreshNow()
        }
    }

    func refreshNow(now: Date = Date()) {
        guard let store, isObserving else { return }
        let snapshot = makeSnapshot(now: now)
        var comparable = snapshot
        comparable.generated = .distantPast
        guard comparable != lastWritten else { return }
        lastWritten = comparable
        store.write(snapshot)
        WidgetCenter.shared.reloadAllTimelines()
    }

    func makeSnapshot(now: Date = Date(), calendar: Calendar = .current) -> WidgetSnapshot {
        let start = calendar.startOfDay(for: now)
        let end = (calendar.date(byAdding: .day, value: 2, to: start) ?? now).addingTimeInterval(-1)
        let reminders = app.reminderStore.allReminders()
        let occurrences = OccurrenceBuilder.occurrences(from: start, to: end, reminders: reminders,
                                                        logs: app.reminderStore.logs(from: start, to: end), calendar: calendar)
        let items = occurrences.map { occurrence in
            WidgetSnapshot.Item(reminderID: occurrence.reminder.uuid, occurrence: occurrence.date,
                                title: occurrence.reminder.title, category: occurrence.reminder.category,
                                status: occurrence.isDone ? .done : (occurrence.isSkipped ? .skipped : .open),
                                snoozedUntil: occurrence.snoozedUntil)
        }
        let habits = app.habitStore.allHabits().compactMap { habit -> WidgetSnapshot.HabitItem? in
            let progress = habit.progress()
            guard !habit.isArchived, progress.isScheduled(on: now) else { return nil }
            return WidgetSnapshot.HabitItem(id: habit.uuid, name: habit.name, symbolName: habit.symbolName,
                                            colorRaw: habit.colorRaw, count: progress.count(on: now),
                                            target: habit.targetCount, unit: habit.unit)
        }
        return WidgetSnapshot(generated: now, items: items, habits: habits, habitsDay: start,
                              hasReminders: !reminders.isEmpty)
    }

    // MARK: Widget presses

    /// Applies one press. Returns `false` if its reminder or habit no longer exists, or the
    /// reminder was already handled or isn't due yet.
    @discardableResult
    func apply(_ action: WidgetAction) -> Bool {
        switch action {
        case .complete(let id, let occurrence):
            guard occurrence <= Date(), let reminder = app.reminderStore.reminder(with: id) else { return false }
            if let log = app.reminderStore.existingLog(for: reminder, occurrence: occurrence),
               log.status == .completed || log.status == .skipped {
                return false
            }
            app.complete(reminder, occurrence: occurrence)
        case .logHabit(let id, let day):
            guard let habit = app.habitStore.habit(with: id) else { return false }
            app.habitStore.increment(habit, on: day)
        }
        return true
    }

    func processInbox() {
        guard let store else { return }
        let actions = store.drainInbox()
        for action in actions { apply(action) }
        if !actions.isEmpty {
            // The extension already showed these presses; publish the real state.
            lastWritten = nil
            refreshNow()
        }
    }

    private func observeActions(_ store: WidgetStore) {
        guard !isObserving else { return }
        isObserving = true
        let observer = Unmanaged.passUnretained(self).toOpaque()
        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), observer, { _, observer, _, _, _ in
            guard let observer else { return }
            let bridge = Unmanaged<WidgetBridge>.fromOpaque(observer).takeUnretainedValue()
            Task { @MainActor in bridge.processInbox() }
        }, store.actionNotificationName as CFString, nil, .deliverImmediately)
    }
}
