import Foundation

struct DaySummary: Identifiable, Hashable {
    let day: Date
    let scheduled: Int
    let completed: Int
    let skipped: Int

    var id: Date { day }
    var rate: Double { scheduled == 0 ? 0 : min(1, Double(completed) / Double(scheduled)) }
}

struct CategoryPerformance: Identifiable, Hashable {
    let category: ReminderCategory
    let scheduled: Int
    let completed: Int

    var id: ReminderCategory { category }
    var rate: Double { scheduled == 0 ? 0 : min(1, Double(completed) / Double(scheduled)) }
}

struct OutcomeTotals: Hashable {
    var completed = 0
    var skipped = 0
    var missed = 0

    var total: Int { completed + skipped + missed }
}

struct WeekConsistency: Identifiable, Hashable {
    let weekStart: Date
    let rate: Double
    let activeDays: Int

    var id: Date { weekStart }
}

/// Derives analytics from reminder schedules and the completion log.
struct InsightsCalculator {
    let reminders: [ReminderSnapshot]
    let logs: [LogSnapshot]
    var calendar: Calendar = .current

    private var engine: RecurrenceEngine { RecurrenceEngine(calendar: calendar) }

    private var logIndex: [String: LogSnapshot] {
        Dictionary(logs.map { ($0.key, $0) }, uniquingKeysWith: { _, latest in latest })
    }

    private func scheduled(on day: Date) -> [(ReminderSnapshot, Date)] {
        reminders.filter(\.isEnabled).flatMap { reminder in
            engine.occurrences(of: reminder.schedule, on: day).map { (reminder, $0) }
        }
    }

    private func window(days: Int, endingOn end: Date) -> [Date] {
        let first = calendar.date(byAdding: .day, value: -(max(days, 1) - 1), to: end) ?? end
        return calendar.days(startingAt: first, count: max(days, 1))
    }

    func summary(for day: Date) -> DaySummary {
        let dayLogs = logs.filter { calendar.isDate($0.occurrence, inSameDayAs: day) }
        let completed = dayLogs.filter { $0.status == .completed }.count
        let skipped = dayLogs.filter { $0.status == .skipped }.count
        let scheduledCount = max(scheduled(on: day).count, completed + skipped)
        return DaySummary(day: calendar.startOfDay(for: day), scheduled: scheduledCount,
                          completed: completed, skipped: skipped)
    }

    func dailySummaries(days: Int, endingOn end: Date) -> [DaySummary] {
        window(days: days, endingOn: end).map(summary(for:))
    }

    /// Average completion rate over days that had something scheduled.
    func averageRate(days: Int, endingOn end: Date) -> Double {
        let active = dailySummaries(days: days, endingOn: end).filter { $0.scheduled > 0 }
        guard !active.isEmpty else { return 0 }
        return active.map(\.rate).reduce(0, +) / Double(active.count)
    }

    func categoryPerformance(days: Int, endingOn end: Date) -> [CategoryPerformance] {
        let index = logIndex
        var scheduledByCategory: [ReminderCategory: Int] = [:]
        var completedByCategory: [ReminderCategory: Int] = [:]
        for day in window(days: days, endingOn: end) {
            for (reminder, date) in scheduled(on: day) {
                scheduledByCategory[reminder.category, default: 0] += 1
                if index[OccurrenceKey.make(reminder.id, date)]?.status == .completed {
                    completedByCategory[reminder.category, default: 0] += 1
                }
            }
        }
        return ReminderCategory.allCases.compactMap { category in
            let count = scheduledByCategory[category] ?? 0
            guard count > 0 else { return nil }
            return CategoryPerformance(category: category, scheduled: count,
                                       completed: completedByCategory[category] ?? 0)
        }
    }

    /// Completed, skipped and missed (past, never acted on) occurrences up to `now`.
    func outcomes(days: Int, now: Date) -> OutcomeTotals {
        let index = logIndex
        var totals = OutcomeTotals()
        var matched = Set<String>()
        for day in window(days: days, endingOn: now) {
            for (reminder, date) in scheduled(on: day) where date <= now {
                let key = OccurrenceKey.make(reminder.id, date)
                matched.insert(key)
                switch index[key]?.status {
                case .completed: totals.completed += 1
                case .skipped: totals.skipped += 1
                case .snoozed, nil: totals.missed += 1
                }
            }
        }
        // Logged occurrences whose reminder was since deleted or rescheduled still count.
        let start = window(days: days, endingOn: now).first ?? now
        for log in logs where !matched.contains(log.key) && log.occurrence >= start && log.occurrence <= now {
            switch log.status {
            case .completed: totals.completed += 1
            case .skipped: totals.skipped += 1
            case .snoozed: break
            }
        }
        return totals
    }

    /// How often each reminder, by title, came due up to `now` without an answer.
    func missedCounts(days: Int, now: Date) -> [String: Int] {
        let index = logIndex
        var counts: [String: Int] = [:]
        for day in window(days: days, endingOn: now) {
            for (reminder, date) in scheduled(on: day) where date <= now {
                let status = index[OccurrenceKey.make(reminder.id, date)]?.status
                if status == nil || status == .snoozed { counts[reminder.title, default: 0] += 1 }
            }
        }
        return counts
    }

    func weeklyConsistency(weeks: Int, endingOn end: Date) -> [WeekConsistency] {
        let currentWeek = calendar.startOfWeek(for: end)
        let today = calendar.startOfDay(for: end)
        return (0..<max(weeks, 1)).reversed().compactMap { offset in
            guard let weekStart = calendar.date(byAdding: .day, value: -7 * offset, to: currentWeek) else { return nil }
            let days = calendar.days(startingAt: weekStart, count: 7).filter { $0 <= today }
            let active = days.map(summary(for:)).filter { $0.scheduled > 0 }
            let rate = active.isEmpty ? 0 : active.map(\.rate).reduce(0, +) / Double(active.count)
            return WeekConsistency(weekStart: weekStart, rate: rate,
                                   activeDays: active.filter { $0.completed > 0 }.count)
        }
    }
}
