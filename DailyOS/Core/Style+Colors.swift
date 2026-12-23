import SwiftUI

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

extension AlertAnimation {
    func transition(reduceMotion: Bool) -> AnyTransition {
        if reduceMotion { return self == .none ? .identity : .opacity }
        switch self {
        case .gentle: return .opacity.combined(with: .scale(scale: 0.96, anchor: .top))
        case .slide: return .move(edge: .top).combined(with: .opacity)
        case .bounce: return .scale(scale: 0.7, anchor: .top).combined(with: .opacity)
        case .pulse: return .opacity
        case .none: return .identity
        }
    }

    func animation(reduceMotion: Bool) -> Animation? {
        if self == .none { return nil }
        if reduceMotion { return .easeInOut(duration: 0.2) }
        switch self {
        case .gentle: return .easeOut(duration: 0.32)
        case .slide: return .spring(response: 0.42, dampingFraction: 0.86)
        case .bounce: return .spring(response: 0.45, dampingFraction: 0.55)
        case .pulse: return .easeInOut(duration: 0.3)
        case .none: return nil
        }
    }
}
