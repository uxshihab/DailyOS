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
        case .hydration: String(localized: "Hydration")
        case .eyeCare: String(localized: "Eye Care")
        case .physicalHealth: String(localized: "Physical Health")
        case .nutrition: String(localized: "Food & Nutrition")
        case .sleep: String(localized: "Sleep & Rest")
        case .personalCare: String(localized: "Personal Care")
        case .productivity: String(localized: "Work & Productivity")
        case .mentalWellness: String(localized: "Mental Wellness")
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
        case .hydration: String(localized: "Stay hydrated with regular water breaks throughout the day.")
        case .eyeCare: String(localized: "Rest your eyes from the screen and reduce digital eye strain.")
        case .physicalHealth: String(localized: "Move, stretch and keep good posture while you work.")
        case .nutrition: String(localized: "Keep regular, balanced meals and mindful snacks.")
        case .sleep: String(localized: "Wind down on time and protect a consistent sleep schedule.")
        case .personalCare: String(localized: "Medication, vitamins, skincare and everyday self-care.")
        case .productivity: String(localized: "Plan, focus and close the day with intention.")
        case .mentalWellness: String(localized: "Pause, breathe and check in with how you feel.")
        }
    }

    /// Default notification body when a reminder has no notes.
    var nudge: String {
        switch self {
        case .hydration: String(localized: "Time for a glass of water.")
        case .eyeCare: String(localized: "Look at something 20 feet away for 20 seconds.")
        case .physicalHealth: String(localized: "Stand up, stretch and move a little.")
        case .nutrition: String(localized: "Take a moment to eat something nourishing.")
        case .sleep: String(localized: "Start winding down for a restful night.")
        case .personalCare: String(localized: "A small moment of self-care.")
        case .productivity: String(localized: "Check in with your priorities.")
        case .mentalWellness: String(localized: "Take a slow, deep breath.")
        }
    }
}

extension ReminderCategory {
    /// For spreadsheets, whose columns are the same whatever language DailyOS shows.
    var exportName: String {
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
}
