import SwiftUI

// Colours shared by the app and its widgets.

extension ReminderCategory {
    var color: Color {
        switch self {
        case .hydration: .blue
        case .eyeCare: .cyan
        case .physicalHealth: .orange
        case .nutrition: .green
        case .sleep: .indigo
        case .personalCare: .pink
        case .productivity: .purple
        case .mentalWellness: .mint
        }
    }
}

extension HabitColor {
    var color: Color {
        switch self {
        case .blue: .blue
        case .teal: .teal
        case .green: .green
        case .mint: .mint
        case .orange: .orange
        case .red: .red
        case .pink: .pink
        case .purple: .purple
        case .indigo: .indigo
        case .yellow: .yellow
        }
    }
}
