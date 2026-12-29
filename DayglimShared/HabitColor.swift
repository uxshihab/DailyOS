import Foundation

enum HabitColor: String, CaseIterable, Codable, Identifiable {
    case blue, teal, green, mint, orange, red, pink, purple, indigo, yellow
    var id: String { rawValue }
}

extension HabitColor {
    var title: String {
        switch self {
        case .blue: String(localized: "Blue")
        case .teal: String(localized: "Teal")
        case .green: String(localized: "Green")
        case .mint: String(localized: "Mint")
        case .orange: String(localized: "Orange")
        case .red: String(localized: "Red")
        case .pink: String(localized: "Pink")
        case .purple: String(localized: "Purple")
        case .indigo: String(localized: "Indigo")
        case .yellow: String(localized: "Yellow")
        }
    }
}
