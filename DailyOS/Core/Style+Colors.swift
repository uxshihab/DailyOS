import SwiftUI

extension AlertAnimation {
    func transition(reduceMotion: Bool) -> AnyTransition {
        if reduceMotion { return self == .none ? .identity : .opacity }
        switch self {
        case .gentle: return .opacity.combined(with: .offset(x: 28)).combined(with: .scale(scale: 0.97, anchor: .topTrailing))
        case .slide: return .move(edge: .top).combined(with: .opacity)
        case .bounce: return .scale(scale: 0.7, anchor: .topTrailing).combined(with: .opacity)
        case .pulse: return .opacity
        case .none: return .identity
        }
    }

    func animation(reduceMotion: Bool) -> Animation? {
        if self == .none { return nil }
        if reduceMotion { return .easeInOut(duration: 0.2) }
        switch self {
        case .gentle: return .spring(response: 0.55, dampingFraction: 0.9)
        case .slide: return .spring(response: 0.42, dampingFraction: 0.86)
        case .bounce: return .spring(response: 0.45, dampingFraction: 0.55)
        case .pulse: return .easeInOut(duration: 0.3)
        case .none: return nil
        }
    }
}
