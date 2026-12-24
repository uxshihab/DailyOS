import Foundation

/// What DailyOS's widgets show: today's and tomorrow's reminders and today's habits.
/// The app writes it to the shared App Group folder whenever something changes, and the
/// widget extension reads it. It holds two days so the widget's timeline carries on past
/// midnight even if DailyOS isn't running then.
struct WidgetSnapshot: Codable, Equatable {
    static let currentVersion = 1

    var version = WidgetSnapshot.currentVersion
    var generated: Date
    /// Today's and tomorrow's occurrences of enabled reminders.
    var items: [Item]
    /// Habits scheduled for `habitsDay`, with their counts that day.
    var habits: [HabitItem]
    var habitsDay: Date
    /// Whether any reminders exist at all (to tell "nothing today" from "not set up").
    var hasReminders: Bool

    enum Status: String, Codable {
        case open, done, skipped
    }

    struct Item: Codable, Equatable, Identifiable {
        var reminderID: UUID
        var occurrence: Date
        var title: String
        var category: ReminderCategory
        var status: Status
        var snoozedUntil: Date?

        var id: String { "\(reminderID.uuidString)|\(Int((occurrence.timeIntervalSince1970 / 60).rounded()))" }
        var dueDate: Date { snoozedUntil ?? occurrence }
        var isOpen: Bool { status == .open }

        /// Done and Snooze start at its time, never before.
        func canAct(at now: Date) -> Bool { occurrence <= now }

        func isOverdue(at now: Date) -> Bool {
            isOpen && dueDate <= now
        }
    }

    struct HabitItem: Codable, Equatable, Identifiable {
        var id: UUID
        var name: String
        var symbolName: String
        var colorRaw: String
        var count: Int
        var target: Int
        var unit: String

        var goal: Int { max(target, 1) }
        var isComplete: Bool { count >= goal }
        var ratio: Double { min(1, Double(count) / Double(goal)) }
        var color: HabitColor { HabitColor(rawValue: colorRaw) ?? .blue }
    }

    /// Today as seen at `now`: progress, the one reminder to act on, and what follows.
    struct Day: Equatable {
        var date: Date
        var items: [Item]
        var total: Int
        var completed: Int
        var overdue: Int
        /// The reminder to show first: the earliest overdue one, else the next one due.
        var focus: Item?
        /// Open reminders after `focus`, in the order they come due.
        var later: [Item]

        var progress: Double { total == 0 ? 0 : Double(completed) / Double(total) }
        /// Every reminder today is done or skipped.
        var isAllDone: Bool { !items.isEmpty && remaining == 0 }
        var remaining: Int { items.filter(\.isOpen).count }
    }

    func day(at now: Date, calendar: Calendar = .current) -> Day {
        let todays = items.filter { calendar.isDate($0.occurrence, inSameDayAs: now) }
        let skipped = todays.filter { $0.status == .skipped }.count
        let queue = Self.queue(todays, at: now)
        return Day(date: calendar.startOfDay(for: now), items: todays,
                   total: todays.count - skipped,
                   completed: todays.filter { $0.status == .done }.count,
                   overdue: todays.filter { $0.isOverdue(at: now) }.count,
                   focus: queue.first, later: Array(queue.dropFirst()))
    }

    /// The one Shortcuts and Siri act on: the earliest open one whose time has come.
    static func actionable(_ items: [Item], at now: Date) -> Item? {
        queue(items, at: now).first { $0.canAct(at: now) }
    }

    /// Open items in the order to act on them: overdue first (earliest first), then upcoming.
    static func queue(_ items: [Item], at now: Date) -> [Item] {
        let open = items.filter(\.isOpen)
        let overdue = open.filter { $0.isOverdue(at: now) }.sorted { $0.dueDate < $1.dueDate }
        let upcoming = open.filter { !$0.isOverdue(at: now) }.sorted { $0.dueDate < $1.dueDate }
        return overdue + upcoming
    }

    /// Habits as of `now`: today's counts, or zero once the day has moved on.
    func habits(at now: Date, calendar: Calendar = .current) -> [HabitItem] {
        guard calendar.isDate(habitsDay, inSameDayAs: now) else {
            return habits.map { var habit = $0; habit.count = 0; return habit }
        }
        return habits
    }

    /// When the widget's content changes on its own: now, each time a reminder comes due
    /// (it turns overdue and the focus moves on), and each midnight.
    func timelineDates(from now: Date, calendar: Calendar = .current) -> [Date] {
        var dates = Set(items.filter { $0.isOpen && $0.dueDate > now }.map(\.dueDate))
        let today = calendar.startOfDay(for: now)
        for offset in 1...2 {
            if let midnight = calendar.date(byAdding: .day, value: offset, to: today) { dates.insert(midnight) }
        }
        return [now] + dates.sorted().prefix(40)
    }

    // MARK: Optimistic updates from widget buttons

    /// Marks an occurrence done, as the widget shows it before DailyOS has processed it.
    mutating func markDone(reminderID: UUID, occurrence: Date) {
        let target = Item(reminderID: reminderID, occurrence: occurrence, title: "", category: .hydration, status: .open).id
        guard let index = items.firstIndex(where: { $0.id == target }) else { return }
        items[index].status = .done
        items[index].snoozedUntil = nil
    }

    mutating func logHabit(_ id: UUID, on day: Date, calendar: Calendar = .current) {
        guard calendar.isDate(habitsDay, inSameDayAs: day), let index = habits.firstIndex(where: { $0.id == id }) else { return }
        habits[index].count = min(habits[index].count + 1, 99)
    }

    // MARK: Encoding

    func encoded() throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .secondsSince1970
        return try encoder.encode(self)
    }

    static func decode(_ data: Data) -> WidgetSnapshot? {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        guard let snapshot = try? decoder.decode(WidgetSnapshot.self, from: data),
              snapshot.version == currentVersion else { return nil }
        return snapshot
    }

    /// Plain-language summary of where today stands, for Siri and Shortcuts.
    static func summary(of day: Day, now: Date, timeFormatter: (Date) -> String) -> String {
        guard day.total > 0 || !day.items.isEmpty else { return String(localized: "Nothing is scheduled for today.") }
        let progress = String(localized: "\(day.completed) of \(day.total) done today.")
        guard let focus = day.focus else { return String(localized: "All done for today. \(progress)") }
        if focus.isOverdue(at: now) {
            let extra = day.overdue > 1 ? String(localized: " and \(day.overdue - 1) more overdue") : ""
            return String(localized: "\(focus.title) is overdue\(extra). \(progress)")
        }
        return String(localized: "Next: \(focus.title) at \(timeFormatter(focus.dueDate)). \(progress)")
    }
}

extension WidgetSnapshot {
    /// Sample content for the widget gallery, shown only before DailyOS has written real data.
    static func gallerySample(now: Date, calendar: Calendar = .current) -> WidgetSnapshot {
        let start = calendar.startOfDay(for: now)
        func at(_ hour: Int, _ minute: Int = 0) -> Date {
            calendar.date(bySettingHour: hour, minute: minute, second: 0, of: start) ?? start
        }
        let samples: [(String, ReminderCategory, Int, Int, Status)] = [
            (String(localized: "Morning stretch"), .physicalHealth, 8, 0, .done),
            (String(localized: "Drink a glass of water"), .hydration, 10, 0, .done),
            (String(localized: "20-20-20 eye break"), .eyeCare, 12, 0, .open),
            (String(localized: "Lunch"), .nutrition, 13, 0, .open),
            (String(localized: "Take vitamins"), .personalCare, 14, 0, .open),
            (String(localized: "Breathe for a minute"), .mentalWellness, 16, 0, .open),
        ]
        let items = samples.map { title, category, hour, minute, status in
            Item(reminderID: UUID(), occurrence: at(hour, minute), title: title, category: category, status: status)
        }
        let habits = [
            HabitItem(id: UUID(), name: String(localized: "Water"), symbolName: "drop.fill", colorRaw: "blue", count: 5, target: 8, unit: String(localized: "glasses")),
            HabitItem(id: UUID(), name: String(localized: "Walk"), symbolName: "figure.walk", colorRaw: "green", count: 1, target: 1, unit: ""),
            HabitItem(id: UUID(), name: String(localized: "Read"), symbolName: "book.fill", colorRaw: "orange", count: 0, target: 1, unit: ""),
            HabitItem(id: UUID(), name: String(localized: "Meditate"), symbolName: "figure.mind.and.body", colorRaw: "purple", count: 0, target: 1, unit: ""),
        ]
        return WidgetSnapshot(generated: now, items: items, habits: habits, habitsDay: start, hasReminders: true)
    }
}

/// A button press in a widget, applied by DailyOS.
enum WidgetAction: Codable, Equatable {
    case complete(reminderID: UUID, occurrence: Date)
    case logHabit(habitID: UUID, day: Date)
}
