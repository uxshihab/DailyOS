import Foundation

enum HabitColor: String, CaseIterable, Codable, Identifiable {
    case blue, teal, green, mint, orange, red, pink, purple, indigo, yellow
    var id: String { rawValue }
}

/// Editable value copy of a habit used by the habit editor.
struct HabitDraft: Equatable {
    static let nameLimit = 60
    static let targetRange = 1...20
    static let symbolOptions = [
        "checkmark.circle.fill", "drop.fill", "figure.walk", "figure.run", "dumbbell.fill",
        "bicycle", "figure.mind.and.body", "heart.fill", "bed.double.fill", "moon.stars.fill",
        "sun.max.fill", "leaf.fill", "carrot.fill", "fork.knife", "cup.and.saucer.fill",
        "pills.fill", "book.fill", "pencil", "music.note", "brain.head.profile",
        "eye.fill", "sparkles", "timer", "hand.raised.fill",
    ]

    var name = ""
    var symbolName = "checkmark.circle.fill"
    var color: HabitColor = .blue
    var targetCount = 1
    var unit = ""
    var weekdays: Set<Int> = Weekday.all

    enum Issue: Hashable, Identifiable {
        case emptyName, nameTooLong, noDays, invalidTarget
        var id: Self { self }

        var message: String {
            switch self {
            case .emptyName: "Give your habit a name."
            case .nameTooLong: "Keep the name under \(HabitDraft.nameLimit) characters."
            case .noDays: "Choose at least one day."
            case .invalidTarget: "Choose a daily goal between 1 and 20."
            }
        }
    }

    var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    func validate() -> [Issue] {
        var issues: [Issue] = []
        if trimmedName.isEmpty { issues.append(.emptyName) }
        if trimmedName.count > Self.nameLimit { issues.append(.nameTooLong) }
        if weekdays.isEmpty { issues.append(.noDays) }
        if !Self.targetRange.contains(targetCount) { issues.append(.invalidTarget) }
        return issues
    }
}
