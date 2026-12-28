import Foundation

/// Who brings a reminder. They're named by what they bring, so nobody has to learn who is who.
/// Several kinds of reminder can share one.
enum Friend: Int, CaseIterable, Identifiable, Hashable {
    case water, eyes, stretch, meals, calm, sleep, other

    var id: Int { rawValue }

    init(_ category: ReminderCategory) {
        self = switch category {
        case .hydration: .water
        case .eyeCare: .eyes
        case .physicalHealth: .stretch
        case .nutrition: .meals
        case .mentalWellness: .calm
        case .sleep: .sleep
        case .personalCare, .productivity: .other
        }
    }

    /// Kept in settings and links.
    var name: String { "\(self)" }

    init?(name: String) {
        guard let friend = Self.allCases.first(where: { $0.name == name }) else { return nil }
        self = friend
    }

    /// What a new reminder of theirs is filed under.
    var category: ReminderCategory {
        switch self {
        case .water: .hydration
        case .eyes: .eyeCare
        case .stretch: .physicalHealth
        case .meals: .nutrition
        case .calm: .mentalWellness
        case .sleep: .sleep
        case .other: .personalCare
        }
    }

    /// What their new reminders sound like, when they have a sound of their own.
    var ownSound: ReminderSound? { self == .water ? .bottle : nil }

    var categories: [ReminderCategory] { ReminderCategory.allCases.filter { Friend($0) == self } }
    var ideas: [ReminderTemplate] { categories.flatMap(\.templates) }

    var title: String {
        switch self {
        case .water: String(localized: "Water")
        case .eyes: String(localized: "Eyes")
        case .stretch: String(localized: "Stretch")
        case .meals: String(localized: "Meals")
        case .calm: String(localized: "Calm")
        case .sleep: String(localized: "Sleep")
        case .other: String(localized: "Other")
        }
    }

    /// What's next, in the middle of a sentence. A dentist or a call has only its own name.
    func phrase(for title: String) -> String {
        switch self {
        case .water: String(localized: "water")
        case .eyes: String(localized: "a rest for your eyes")
        case .stretch: String(localized: "a stretch")
        case .meals: String(localized: "a meal")
        case .calm: String(localized: "a calm minute")
        case .sleep: String(localized: "time to wind down")
        case .other: title
        }
    }
}

extension Reminder {
    /// Who brings it.
    var friend: Friend { Friend(category) }
}

extension ReminderOccurrence {
    /// When it comes: its own time, or later if it was moved.
    var dueDate: Date { snoozedUntil ?? date }
}

/// One friend's day: what they bring, and what came and is still to come.
struct FriendDay: Identifiable {
    let friend: Friend
    let reminders: [Reminder]
    let today: [ReminderOccurrence]
    let isOff: Bool

    var id: Friend { friend }
    var active: [Reminder] { reminders.filter(\.isEnabled) }

    /// The friends to show on Today, in their usual order. The seventh joins when it has something to bring.
    static func all(reminders: [Reminder], today: [ReminderOccurrence], off: Set<Friend>) -> [FriendDay] {
        let mine = Dictionary(grouping: reminders, by: \.friend)
        let visits = Dictionary(grouping: today) { $0.reminder.friend }
        return Friend.allCases.filter { $0 != .other || mine[$0] != nil }.map { friend in
            FriendDay(friend: friend, reminders: mine[friend] ?? [],
                      today: (visits[friend] ?? []).sorted { $0.dueDate < $1.dueDate }, isOff: off.contains(friend))
        }
    }

    /// The next visit that will really pop up: after a pause, and not in quiet hours.
    func next(after now: Date, quietHours: QuietHours) -> ReminderOccurrence? {
        isOff ? nil : today.first { !$0.isResolved && $0.dueDate > now && !$0.isSilenced(by: quietHours) }
    }

    func came(by now: Date, quietHours: QuietHours) -> Int { today.filter { $0.date <= now && !$0.isSilenced(by: quietHours) }.count }
    func done(by now: Date) -> Int { today.filter { $0.date <= now && $0.isDone }.count }
    /// One that was skipped ahead of its time, so it can be brought back.
    func skippedAhead(of now: Date) -> ReminderOccurrence? { today.first { $0.isSkipped && $0.date > now } }

    /// "Every hour" for one reminder, or how many there are.
    var summary: String {
        let mine = active
        guard let only = mine.first else { return String(localized: "No reminders") }
        guard mine.count == 1 else { return String(localized: "\(mine.count) reminders") }
        return only.schedule.kind == .interval ? Formatters.interval(only.schedule.intervalMinutes) : only.schedule.summary()
    }
}

/// What belongs to one day on this Mac: friends who have the day off, and breaks taken.
/// Written as "2026-12-27|water,eyes", and forgotten the day after.
enum DayNote {
    private static func prefix(_ day: Date, _ calendar: Calendar) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: day)
        return String(format: "%04d-%02d-%02d|", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    static func read(_ note: String, on day: Date, calendar: Calendar = .current) -> String {
        let start = prefix(day, calendar)
        return note.hasPrefix(start) ? String(note.dropFirst(start.count)) : ""
    }

    static func write(_ text: String, on day: Date, calendar: Calendar = .current) -> String { prefix(day, calendar) + text }

    static func off(_ note: String, on day: Date, calendar: Calendar = .current) -> Set<Friend> {
        Set(read(note, on: day, calendar: calendar).split(separator: ",").compactMap { Friend(name: String($0)) })
    }

    static func write(off friends: Set<Friend>, on day: Date, calendar: Calendar = .current) -> String {
        write(friends.sorted { $0.rawValue < $1.rawValue }.map(\.name).joined(separator: ","), on: day, calendar: calendar)
    }

    static func breaks(_ note: String, on day: Date, calendar: Calendar = .current) -> Int {
        Int(read(note, on: day, calendar: calendar)) ?? 0
    }
}

/// How long a card stays before it leaves by itself.
enum CardStay {
    static let options = [3, 5, 8, 12]
    static func seconds(_ chosen: Int) -> TimeInterval { TimeInterval(min(max(chosen, 2), 60)) }
}
