import Foundation

// Pausing reminders, waiting for a gap in typing, and guided breaks. Plain Foundation so
// the rules can be unit tested.

/// How long to pause every reminder for.
enum PauseOption: String, CaseIterable, Identifiable {
    case halfHour, hour, untilTomorrow

    var id: String { rawValue }
    var title: String {
        switch self {
        case .halfHour: "For 30 Minutes"
        case .hour: "For 1 Hour"
        case .untilTomorrow: "Until Tomorrow"
        }
    }

    func end(from now: Date, calendar: Calendar = .current) -> Date {
        switch self {
        case .halfHour: return now.addingTimeInterval(30 * 60)
        case .hour: return now.addingTimeInterval(60 * 60)
        case .untilTomorrow:
            let today = calendar.startOfDay(for: now)
            return calendar.date(byAdding: .day, value: 1, to: today) ?? now.addingTimeInterval(86_400)
        }
    }
}

/// Holds a popup back while you're typing, so it lands in a pause instead of mid-sentence.
enum TypingPause {
    /// No key pressed for this long counts as a pause.
    static let quietSeconds: TimeInterval = 3
    /// A popup never waits longer than this.
    static let longestWait: TimeInterval = 60

    static func shouldWait(sinceLastKey: TimeInterval, overdueBy: TimeInterval) -> Bool {
        sinceLastKey < quietSeconds && overdueBy < longestWait
    }
}

/// A break DailyOS can lead on screen, with a countdown and short instructions.
enum BreakGuide: String {
    case eyes, movement, breathing

    /// The guide for a reminder, or `nil` when a countdown wouldn't help: a glass of water
    /// needs no timer, and a walk happens away from the screen.
    static func guide(for category: ReminderCategory, title: String) -> BreakGuide? {
        switch category {
        case .eyeCare: .eyes
        case .physicalHealth: title.localizedCaseInsensitiveContains("walk") ? nil : .movement
        case .mentalWellness: title.localizedCaseInsensitiveContains("breath") ? .breathing : nil
        default: nil
        }
    }

    static let eyeOptions = [20, 30, 60]
    static let movementOptions = [60, 120, 300]
    static let breathIn: TimeInterval = 4
    static let breathOut: TimeInterval = 6
    /// Five slow breaths.
    static let breathingSeconds = 50

    var steps: [String] {
        switch self {
        case .eyes: ["Look at something 20 feet away", "Let your eyes relax, and blink slowly"]
        case .movement: ["Stand up and shake out your arms", "Roll your shoulders back, slowly",
                         "Reach both arms up and stretch", "Tilt your head gently from side to side"]
        case .breathing: ["Breathe in", "Breathe out"]
        }
    }

    /// The instruction to show after `elapsed` seconds of a break lasting `duration`.
    func step(at elapsed: TimeInterval, of duration: TimeInterval) -> String {
        if self == .breathing {
            let phase = max(elapsed, 0).truncatingRemainder(dividingBy: Self.breathIn + Self.breathOut)
            return phase < Self.breathIn ? steps[0] : steps[1]
        }
        guard duration > 0 else { return steps[0] }
        let index = Int(max(elapsed, 0) / duration * Double(steps.count))
        return steps[min(index, steps.count - 1)]
    }

    /// How full the lungs are, 0 to 1, for the breathing circle.
    static func breath(at elapsed: TimeInterval) -> Double {
        let phase = max(elapsed, 0).truncatingRemainder(dividingBy: breathIn + breathOut)
        let progress = phase < breathIn ? phase / breathIn : 1 - (phase - breathIn) / breathOut
        return (1 - cos(progress * .pi)) / 2
    }
}

/// A guided break in progress.
struct BreakSession: Identifiable, Equatable {
    var id = UUID()
    var card: PopupCard
    var guide: BreakGuide
    var start: Date
    var duration: TimeInterval
    var isFinished = false

    func elapsed(at date: Date) -> TimeInterval { min(max(date.timeIntervalSince(start), 0), duration) }

    /// "20", or "1:05" from a minute up. Counts down to 1 before finishing, never showing an early 0.
    func remainingText(at date: Date) -> String {
        let seconds = Int((duration - elapsed(at: date)).rounded(.up))
        return duration > 60 ? String(format: "%d:%02d", seconds / 60, seconds % 60) : "\(seconds)"
    }
}
