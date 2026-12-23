import Foundation

/// Streak and completion maths for one habit, computed from day → count entries.
struct HabitProgress {
    let weekdays: Set<Int>
    let target: Int
    let createdAt: Date
    /// Counts keyed by start of day.
    let counts: [Date: Int]
    var calendar: Calendar = .current

    private var goal: Int { max(target, 1) }

    func isScheduled(on day: Date) -> Bool {
        weekdays.contains(calendar.component(.weekday, from: day))
    }

    func count(on day: Date) -> Int {
        counts[calendar.startOfDay(for: day)] ?? 0
    }

    func isComplete(on day: Date) -> Bool {
        count(on: day) >= goal
    }

    func ratio(on day: Date) -> Double {
        min(1, Double(count(on: day)) / Double(goal))
    }

    /// Consecutive completed scheduled days ending today. An unfinished today doesn't break
    /// the streak — the day isn't over yet.
    func currentStreak(asOf today: Date) -> Int {
        var streak = 0
        var day = calendar.startOfDay(for: today)
        let isToday = { (date: Date) in calendar.isDate(date, inSameDayAs: today) }
        for _ in 0..<3_650 {
            if isScheduled(on: day) {
                if isComplete(on: day) {
                    streak += 1
                } else if !isToday(day) {
                    break
                }
            }
            guard let previous = calendar.date(byAdding: .day, value: -1, to: day) else { break }
            day = previous
        }
        return streak
    }

    func longestStreak(through today: Date) -> Int {
        let firstEntry = counts.keys.min() ?? today
        var day = calendar.startOfDay(for: min(firstEntry, createdAt))
        let end = calendar.startOfDay(for: today)
        var best = 0
        var run = 0
        var guardCount = 0
        while day <= end, guardCount < 3_650 {
            if isScheduled(on: day) {
                if isComplete(on: day) {
                    run += 1
                    best = max(best, run)
                } else if day != end {
                    run = 0
                }
            }
            guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
            day = next
            guardCount += 1
        }
        return best
    }

    /// Share of scheduled days completed over the last `days` days (since the habit existed).
    func completionRate(days: Int, endingOn today: Date) -> Double {
        let created = calendar.startOfDay(for: createdAt)
        let window = calendar.days(startingAt: calendar.date(byAdding: .day, value: -(days - 1), to: today) ?? today, count: days)
        let scheduled = window.filter { $0 >= created && isScheduled(on: $0) }
        guard !scheduled.isEmpty else { return 0 }
        return Double(scheduled.filter(isComplete(on:)).count) / Double(scheduled.count)
    }
}
