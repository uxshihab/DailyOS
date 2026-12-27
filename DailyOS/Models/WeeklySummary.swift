import Foundation

/// The last seven days at a glance: how much got done, compared with the week before, the
/// longest habit streak and what was left blank most.
struct WeeklySummary: Equatable {
    struct Day: Equatable, Identifiable {
        let day: Date
        /// `nil` when nothing was due.
        let rate: Double?
        var id: Date { day }
    }

    struct Streak: Equatable {
        let habit: String
        let days: Int
    }

    struct Missed: Equatable {
        let title: String
        let count: Int
    }

    var days: [Day]
    var completed: Int
    var total: Int
    var previousRate: Double?
    var streak: Streak?
    var missedMost: Missed?

    var rate: Double { total == 0 ? 0 : Double(completed) / Double(total) }
    /// With nothing due and no streak there's nothing worth showing.
    var isEmpty: Bool { total == 0 && streak == nil }

    /// Change from the week before in whole percentage points, or `nil` without one to compare.
    var change: Int? {
        guard total > 0, let previousRate else { return nil }
        return Int((rate * 100).rounded()) - Int((previousRate * 100).rounded())
    }

    var headline: String {
        guard total > 0 else { return String(localized: "Your habits this week") }
        switch rate {
        case 0.9...: return String(localized: "An excellent week")
        case 0.7..<0.9: return String(localized: "A strong week")
        case 0.5..<0.7: return String(localized: "A steady week")
        default: return String(localized: "Next week is a fresh start")
        }
    }

    var comparison: String? {
        guard let change else { return nil }
        if change == 0 { return String(localized: "Same as the week before") }
        let points = Formatters.percent(Double(abs(change)) / 100)
        return change > 0 ? String(localized: "Up \(points) from the week before")
            : String(localized: "Down \(points) from the week before")
    }

    var doneText: String {
        String(localized: "\(Formatters.number(completed)) of \(Formatters.number(total)) reminders done")
    }

    var streakText: String? {
        streak.map { String(localized: "\($0.habit): \(Formatters.number($0.days))-day streak") }
    }

    var missedText: String? {
        missedMost.map { String(localized: "Most often left blank: \($0.title), \(Formatters.number($0.count)) times") }
    }

    /// Everything in a sentence or two, for a macOS notification or VoiceOver.
    var text: String {
        ([total > 0 ? doneText : nil, comparison, streakText, missedText].compactMap { $0 }.map { String(localized: "\($0).") }).joined(separator: " ")
    }

    /// Reminders count from the moment they were due, so later today isn't held against you.
    static func make(reminders: [ReminderSnapshot], logs: [LogSnapshot], streaks: [Streak],
                     now: Date, calendar: Calendar = .current) -> WeeklySummary {
        let calculator = InsightsCalculator(reminders: reminders, logs: logs, calendar: calendar)
        let first = calendar.date(byAdding: .day, value: -6, to: calendar.startOfDay(for: now)) ?? now
        let days = calendar.days(startingAt: first, count: 7).map { day -> Day in
            let totals = calculator.outcomes(days: 1, now: min(calendar.endOfDay(for: day).addingTimeInterval(-1), now))
            return Day(day: day, rate: totals.total == 0 ? nil : Double(totals.completed) / Double(totals.total))
        }
        let totals = calculator.outcomes(days: 7, now: now)
        let previous = calculator.outcomes(days: 7, now: calendar.date(byAdding: .day, value: -7, to: now) ?? now)
        let missed = calculator.missedCounts(days: 7, now: now)
            .max { ($0.value, $1.key) < ($1.value, $0.key) }
        return WeeklySummary(days: days, completed: totals.completed, total: totals.total,
                             // Without a single answer, DailyOS probably wasn't in use yet.
                             previousRate: previous.completed + previous.skipped == 0 ? nil
                                 : Double(previous.completed) / Double(previous.total),
                             streak: streaks.filter { $0.days >= 2 }.max { $0.days < $1.days },
                             missedMost: missed.flatMap { $0.value >= 2 ? Missed(title: $0.key, count: $0.value) : nil })
    }
}

/// When the weekly summary pops up.
struct WeeklySummarySchedule: Equatable {
    /// 1 is Sunday, as in `Calendar`.
    var weekday = 1
    var minuteOfDay = 18 * 60

    /// How long after its time a summary is still worth showing.
    static let grace: TimeInterval = 36 * 3600

    /// The next time to show it: right away if the last one was missed recently, moved to the
    /// end of quiet hours when it would fall inside them.
    func nextFire(after now: Date, lastShown: Date, quietHours: QuietHours = .disabled, calendar: Calendar = .current) -> Date? {
        let slot = DateComponents(hour: minuteOfDay / 60, minute: minuteOfDay % 60, weekday: weekday)
        var fire = calendar.nextDate(after: now, matching: slot, matchingPolicy: .nextTime)
        if let missed = calendar.nextDate(after: now, matching: slot, matchingPolicy: .nextTime, direction: .backward),
           missed > lastShown, now.timeIntervalSince(missed) < Self.grace {
            fire = now
        }
        guard let fire, quietHours.contains(fire, calendar: calendar) else { return fire }
        let end = DateComponents(hour: quietHours.endMinutes / 60, minute: quietHours.endMinutes % 60)
        return calendar.nextDate(after: fire, matching: end, matchingPolicy: .nextTime)
    }
}
