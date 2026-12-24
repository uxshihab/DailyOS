import Foundation

// Smart timing: hold reminders while you're away or busy, catch up gently afterwards, and
// let real breaks satisfy break reminders. Everything here is plain Foundation so the rules
// can be unit tested; `PresenceMonitor` feeds it samples from macOS.

/// Why reminders are currently held back.
enum HoldReason: String, Equatable {
    case away, locked, asleep, fullScreen, mirroring

    /// You stepped away from the Mac, so the time can count as a break.
    var isAway: Bool { self == .away || self == .locked || self == .asleep }

    /// Short phrase for status lines: "Holding reminders while you're away".
    var phrase: String {
        switch self {
        case .away: String(localized: "while you're away")
        case .locked: String(localized: "while your Mac is locked")
        case .asleep: String(localized: "while your Mac is asleep")
        case .fullScreen: String(localized: "during a full-screen video, call or presentation")
        case .mirroring: String(localized: "while you're mirroring a display")
        }
    }

    var symbolName: String {
        switch self {
        case .away: "figure.walk"
        case .locked: "lock.fill"
        case .asleep: "moon.fill"
        case .fullScreen: "arrow.up.left.and.arrow.down.right"
        case .mirroring: "rectangle.on.rectangle"
        }
    }
}

/// What to do about reminders that came due during a hold.
enum CatchUpStyle: String, CaseIterable, Identifiable {
    /// Each missed reminder arrives as its own notification, with Done, Snooze and Skip.
    case each
    case summary, quiet

    var id: String { rawValue }
    var title: String {
        switch self {
        case .each: String(localized: "Remind me of each one")
        case .summary: String(localized: "One summary of what I missed")
        case .quiet: String(localized: "Stay quiet")
        }
    }
}

struct SmartTimingSettings: Equatable {
    var holdWhenAway = true
    var awayMinutes = 5
    var holdInFullScreen = true
    var holdWhileMirroring = true
    var countAwayAsBreak = true
    var breakMinutes = 5
    var catchUp = CatchUpStyle.each

    static let awayOptions = [2, 5, 10, 15]
    static let breakOptions = [3, 5, 10, 15]
    /// A full-screen or mirroring state must last this long before reminders are held, so
    /// briefly entering full screen doesn't reshuffle notifications.
    static let busyGraceSeconds: TimeInterval = 20
    /// Only reminders that came due this recently are summarized after a long hold.
    static let catchUpWindow: TimeInterval = 3 * 3600
    /// The summary arrives this long after you're back, rather than the moment you unlock.
    static let catchUpDelay: TimeInterval = 60
}

extension ReminderCategory {
    /// Reminders that ask you to step away from the screen; time away can satisfy them.
    var isBreak: Bool { self == .eyeCare || self == .physicalHealth }
}

/// One reading of what the Mac and its user are doing.
struct PresenceSample: Equatable {
    var date: Date
    /// Seconds since the last keyboard, mouse or trackpad input.
    var idleSeconds: TimeInterval
    var isLocked = false
    /// Display or system asleep, screen saver running, or another user's session in front.
    var isAsleep = false
    var isFullScreen = false
    var isMirroring = false
}

/// What macOS has announced about the screen and the session. Each state has a start and an
/// end, but an end can go missing, and then reminders would be held until DailyOS restarts.
struct AwaySignals: Equatable {
    enum Signal: Hashable {
        case locked, screenSaver, displaysAsleep, systemAsleep, otherSession
    }

    private var since: [Signal: Date] = [:]

    /// Input this soon after a state began can still be the hand leaving the mouse.
    static let settleSeconds: TimeInterval = 5

    var isLocked: Bool { since[.locked] != nil }
    /// Any state but a lock.
    var isAsleep: Bool { since.keys.contains { $0 != .locked } }

    mutating func set(_ signal: Signal, _ isOn: Bool, at date: Date) {
        since[signal] = isOn ? (since[signal] ?? date) : nil
    }

    /// Forgets states that have clearly ended. Nobody can use the Mac during any of them, so
    /// input after one began means its end was missed. A password is typed while the Mac is
    /// still locked, so a lock only goes when macOS says the screen is unlocked.
    mutating func dropEnded(lastInput: Date, screenIsLocked: Bool?, now: Date) {
        since = since.filter { signal, start in
            let settled = start.addingTimeInterval(Self.settleSeconds)
            return signal == .locked ? (screenIsLocked != false || now < settled) : lastInput < settled
        }
    }
}

/// A stretch of time during which reminders were held.
struct HoldPeriod: Equatable {
    var reason: HoldReason
    var start: Date
    var end: Date
}

/// Reminders missed during a hold that are about to pop up.
struct PendingCatchUp: Equatable {
    /// When the hold they were missed in began.
    var since: Date
    /// When the last of them pops up.
    var due: Date

    /// A hold that begins before they've popped up takes them back, so the next catch-up
    /// has to reach back to cover them too.
    func extending(_ hold: HoldPeriod) -> HoldPeriod {
        guard hold.start < due else { return hold }
        return HoldPeriod(reason: hold.reason, start: min(since, hold.start), end: hold.end)
    }
}

/// A stretch of time away from the Mac long enough to count as a break.
struct BreakPeriod: Equatable {
    var start: Date
    var end: Date
}

enum PresenceEvent: Equatable {
    case holdStarted(HoldReason, Date)
    case holdChanged(HoldReason)
    case holdEnded(HoldPeriod)
    case breakEnded(BreakPeriod)
}

/// Turns presence samples into hold and break events.
struct PresenceTracker {
    private(set) var holdReason: HoldReason?
    private(set) var holdStart: Date?
    /// Start of the current time away (last input, or when the Mac locked or slept).
    private(set) var awayStart: Date?
    /// When you last came back from a break; `nil` until the first one.
    private(set) var lastBreakEnd: Date?
    private(set) var firstSample: Date?
    private var busySince: Date?

    /// When the current stretch at the Mac began: the end of the last break, or the first
    /// sample. `nil` while away.
    var activeSince: Date? {
        awayStart == nil ? (lastBreakEnd ?? firstSample) : nil
    }

    mutating func update(_ sample: PresenceSample, settings: SmartTimingSettings) -> [PresenceEvent] {
        if firstSample == nil { firstSample = sample.date }
        var events: [PresenceEvent] = []

        // Away: locked, asleep, or no input for the away threshold.
        let idleAway = sample.idleSeconds >= Double(settings.awayMinutes * 60)
        let isAway = sample.isLocked || sample.isAsleep || idleAway
        if isAway {
            if awayStart == nil {
                let lastInput = sample.date.addingTimeInterval(-sample.idleSeconds)
                awayStart = max(lastInput, lastBreakEnd ?? .distantPast)
            }
        } else if let start = awayStart {
            awayStart = nil
            if sample.date.timeIntervalSince(start) >= Double(settings.breakMinutes * 60) {
                lastBreakEnd = sample.date
                events.append(.breakEnded(BreakPeriod(start: start, end: sample.date)))
            }
        }

        // Busy: full screen or mirroring, held only once it has lasted the grace period.
        let busyReason: HoldReason? = if settings.holdWhileMirroring && sample.isMirroring {
            .mirroring
        } else if settings.holdInFullScreen && sample.isFullScreen {
            .fullScreen
        } else {
            nil
        }
        if busyReason == nil {
            busySince = nil
        } else if busySince == nil {
            busySince = sample.date
        }
        let busyConfirmed = busySince.map { sample.date.timeIntervalSince($0) >= SmartTimingSettings.busyGraceSeconds } ?? false

        var reason: HoldReason?
        if isAway && settings.holdWhenAway {
            reason = sample.isLocked ? .locked : (sample.isAsleep ? .asleep : .away)
        } else if busyConfirmed {
            reason = busyReason
        }

        switch (holdReason, reason) {
        case (nil, let new?):
            // A hold starts when it's detected, not at the last input: anything that came due
            // before then was already delivered and shouldn't be summarized again.
            holdStart = sample.date
            events.append(.holdStarted(new, sample.date))
        case (let old?, nil):
            events.append(.holdEnded(HoldPeriod(reason: old, start: holdStart ?? sample.date, end: sample.date)))
            holdStart = nil
        case (let old?, let new?) where old != new:
            events.append(.holdChanged(new))
        default:
            break
        }
        holdReason = reason
        return events
    }
}

/// An occurrence considered for catch-up.
struct CatchUpCandidate: Equatable {
    var key: String
    var reminderID: UUID
    var title: String
    var category: ReminderCategory
    /// Set for "every N minutes" reminders.
    var intervalMinutes: Int?
    var date: Date
    var snoozedUntil: Date?
    var isResolved: Bool

    var dueDate: Date { snoozedUntil ?? date }
}

struct CatchUpPlan: Equatable {
    /// Break reminders satisfied by time away: logged as done.
    var autoComplete: [CatchUpCandidate] = []
    /// Reminders missed during the hold, at most one per reminder (its latest time): each
    /// sent as its own notification, or listed in one summary.
    var summarize: [CatchUpCandidate] = []

    var isEmpty: Bool { autoComplete.isEmpty && summarize.isEmpty }
}

enum CatchUpPlanner {
    static func plan(candidates: [CatchUpCandidate], hold: HoldPeriod?, breakPeriod: BreakPeriod?,
                     settings: SmartTimingSettings) -> CatchUpPlan {
        var plan = CatchUpPlan()
        let open = candidates.filter { !$0.isResolved }
        var handled = Set<String>()

        if settings.countAwayAsBreak, let breakPeriod {
            for candidate in open where candidate.category.isBreak {
                let due = candidate.dueDate
                // Came due while you were away: the break already happened.
                let duringBreak = due >= breakPeriod.start && due <= breakPeriod.end
                // Repeating break reminder due again too soon after a real break.
                let tooSoon = candidate.intervalMinutes.map { interval in
                    due > breakPeriod.end && due < breakPeriod.end.addingTimeInterval(Double(interval) * 60 * 0.75)
                } ?? false
                if duringBreak || tooSoon {
                    plan.autoComplete.append(candidate)
                    handled.insert(candidate.key)
                }
            }
        }

        if settings.catchUp != .quiet, let hold {
            let windowStart = max(hold.start, hold.end.addingTimeInterval(-SmartTimingSettings.catchUpWindow))
            let missed = open.filter {
                !handled.contains($0.key) && $0.dueDate >= windowStart && $0.dueDate < hold.end
            }
            var latest: [UUID: CatchUpCandidate] = [:]
            for candidate in missed where (latest[candidate.reminderID]?.dueDate ?? .distantPast) < candidate.dueDate {
                latest[candidate.reminderID] = candidate
            }
            plan.summarize = latest.values.sorted { $0.dueDate < $1.dueDate }
        }
        return plan
    }

    /// Title and body for the catch-up notification.
    static func summary(for missed: [CatchUpCandidate], reason: HoldReason) -> (title: String, body: String) {
        let title = reason.isAway ? String(localized: "While you were away") : String(localized: "Reminders you missed")
        let names = missed.map(\.title)
        let body: String
        switch names.count {
        case 0: body = ""
        case 1: body = names[0]
        case 2: body = String(localized: "\(names[0]) and \(names[1])")
        case 3: body = String(localized: "\(names[0]), \(names[1]) and \(names[2])")
        default: body = String(localized: "\(names[0]), \(names[1]) and \(names.count - 2) more")
        }
        return (title, body)
    }
}
