import Foundation

enum HabitColor: String, CaseIterable, Codable, Identifiable {
    case blue, teal, green, mint, orange, red, pink, purple, indigo, yellow
    var id: String { rawValue }
}
