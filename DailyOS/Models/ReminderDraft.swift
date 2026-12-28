import Foundation

/// Editable value copy of a reminder used by the editor. Owns validation rules.
struct ReminderDraft: Equatable {
    static let titleLimit = 80
    static let snoozeOptions = [5, 10, 15, 20, 30, 60]

    var title = ""
    var notes = ""
    /// Changing it changes the sound too, unless another one was picked.
    var category: ReminderCategory = .hydration {
        didSet { if sound == usualSound(for: oldValue) { sound = usualSound(for: category) } }
    }
    var schedule = ReminderSchedule()
    var isEnabled = true
    var snoozeMinutes = 10
    var sound: ReminderSound = .bottle
    /// The default sound from Settings.
    var defaultSound: ReminderSound = .glass
    var alertAnimation: AlertAnimation = .gentle
    /// The card stays until it's answered.
    var waitsForAnswer = false

    enum Field { case title, schedule }

    enum Issue: Hashable, Identifiable {
        case emptyTitle
        case titleTooLong
        case noWeekdays
        case invalidWindow
        case intervalTooShort
        case tooManyPerDay
        case timeInPast

        var id: Self { self }

        var field: Field {
            switch self {
            case .emptyTitle, .titleTooLong: .title
            default: .schedule
            }
        }

        var message: String {
            switch self {
            case .emptyTitle: String(localized: "Give your reminder a title.")
            case .titleTooLong: String(localized: "Keep the title under \(ReminderDraft.titleLimit) characters.")
            case .noWeekdays: String(localized: "Choose at least one day.")
            case .invalidWindow: String(localized: "The end time must be after the start time.")
            case .intervalTooShort: String(localized: "Choose an interval of at least \(ReminderSchedule.minimumInterval) minutes.")
            case .tooManyPerDay: String(localized: "That's more than \(ReminderSchedule.maximumDailyOccurrences) alerts a day. Increase the interval or shorten the window.")
            case .timeInPast: String(localized: "This date and time has already passed.")
            }
        }
    }

    init() {}

    /// A fresh draft with sensible defaults: the next whole hour, starting today.
    init(category: ReminderCategory, day: Date = Date(), now: Date = Date(),
         snoozeMinutes: Int = 10, sound: ReminderSound = .glass, alertAnimation: AlertAnimation = .gentle,
         calendar: Calendar = .current) {
        self.category = category
        self.snoozeMinutes = snoozeMinutes
        self.defaultSound = sound
        self.sound = usualSound(for: category)
        self.alertAnimation = alertAnimation
        let nextHour = min(calendar.component(.hour, from: now) + 1, 23)
        schedule.startDate = calendar.startOfDay(for: day)
        schedule.hour = nextHour
        schedule.minute = 0
    }

    /// A friend's own sound, or the default. Whoever chose no sound gets none.
    func usualSound(for category: ReminderCategory) -> ReminderSound {
        defaultSound == .none ? .none : Friend(category).ownSound ?? defaultSound
    }

    mutating func apply(_ template: ReminderTemplate, calendar: Calendar = .current) {
        let start = schedule.startDate
        title = template.title
        notes = template.notes
        category = template.category
        schedule = template.schedule
        schedule.startDate = calendar.startOfDay(for: start)
    }

    var trimmedTitle: String { title.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// - Parameter checkPastDate: flag one-time reminders scheduled in the past. The editor
    ///   enables this for new reminders and when the schedule was changed.
    func validate(now: Date = Date(), checkPastDate: Bool = true, calendar: Calendar = .current) -> [Issue] {
        var issues: [Issue] = []
        if trimmedTitle.isEmpty { issues.append(.emptyTitle) }
        if trimmedTitle.count > Self.titleLimit { issues.append(.titleTooLong) }

        switch schedule.kind {
        case .custom:
            if schedule.customWeekdays.isEmpty { issues.append(.noWeekdays) }
        case .interval:
            if schedule.customWeekdays.isEmpty { issues.append(.noWeekdays) }
            if schedule.intervalMinutes < ReminderSchedule.minimumInterval {
                issues.append(.intervalTooShort)
            }
            if schedule.windowEndMinutes <= schedule.windowStartMinutes {
                issues.append(.invalidWindow)
            } else if schedule.occurrencesPerDay > ReminderSchedule.maximumDailyOccurrences {
                issues.append(.tooManyPerDay)
            }
        case .once:
            if checkPastDate, isEnabled,
               let fireDate = calendar.date(on: schedule.startDate, minuteOfDay: schedule.minuteOfDay),
               fireDate < now {
                issues.append(.timeInPast)
            }
        case .daily, .weekdays, .weekends:
            break
        }
        return issues
    }

    func issues(for field: Field, in issues: [Issue]) -> [Issue] {
        issues.filter { $0.field == field }
    }
}
