import Foundation

/// The eight wellness areas DailyOS organises reminders into.
///
/// Shared by the app and its widgets. Presentation details (colour) live in
/// `SharedColors.swift` so this type stays free of UI frameworks.
enum ReminderCategory: String, CaseIterable, Codable, Identifiable, Hashable, Sendable {
    case hydration
    case eyeCare
    case physicalHealth
    case nutrition
    case sleep
    case personalCare
    case productivity
    case mentalWellness

    var id: String { rawValue }

    var title: String {
        switch self {
        case .hydration: "Hydration"
        case .eyeCare: "Eye Care"
        case .physicalHealth: "Physical Health"
        case .nutrition: "Food & Nutrition"
        case .sleep: "Sleep & Rest"
        case .personalCare: "Personal Care"
        case .productivity: "Work & Productivity"
        case .mentalWellness: "Mental Wellness"
        }
    }

    var symbolName: String {
        switch self {
        case .hydration: "drop.fill"
        case .eyeCare: "eye.fill"
        case .physicalHealth: "figure.walk"
        case .nutrition: "fork.knife"
        case .sleep: "moon.zzz.fill"
        case .personalCare: "sparkles"
        case .productivity: "briefcase.fill"
        case .mentalWellness: "brain.head.profile"
        }
    }

    var summary: String {
        switch self {
        case .hydration: "Stay hydrated with regular water breaks throughout the day."
        case .eyeCare: "Rest your eyes from the screen and reduce digital eye strain."
        case .physicalHealth: "Move, stretch and keep good posture while you work."
        case .nutrition: "Keep regular, balanced meals and mindful snacks."
        case .sleep: "Wind down on time and protect a consistent sleep schedule."
        case .personalCare: "Medication, vitamins, skincare and everyday self-care."
        case .productivity: "Plan, focus and close the day with intention."
        case .mentalWellness: "Pause, breathe and check in with how you feel."
        }
    }

    /// Default notification body when a reminder has no notes.
    var nudge: String {
        switch self {
        case .hydration: "Time for a glass of water."
        case .eyeCare: "Look at something 20 feet away for 20 seconds."
        case .physicalHealth: "Stand up, stretch and move a little."
        case .nutrition: "Take a moment to eat something nourishing."
        case .sleep: "Start winding down for a restful night."
        case .personalCare: "A small moment of self-care."
        case .productivity: "Check in with your priorities."
        case .mentalWellness: "Take a slow, deep breath."
        }
    }
}
