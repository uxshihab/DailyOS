import SwiftUI

extension AlertAnimation {
    /// How a card comes and goes, from the edges nearest its corner.
    func transition(reduceMotion: Bool, corner: PopupCorner = .topRight) -> AnyTransition {
        if reduceMotion { return self == .none ? .identity : .opacity }
        switch self {
        case .gentle: return .opacity.combined(with: .offset(x: corner.isRight ? 28 : -28))
            .combined(with: .scale(scale: 0.97, anchor: corner.anchor))
        case .slide: return .move(edge: corner.isTop ? .top : .bottom).combined(with: .opacity)
        case .bounce: return .scale(scale: 0.7, anchor: corner.anchor).combined(with: .opacity)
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

extension PopupCorner {
    var anchor: UnitPoint {
        switch self {
        case .topRight: .topTrailing
        case .topLeft: .topLeading
        case .bottomRight: .bottomTrailing
        case .bottomLeft: .bottomLeading
        }
    }

    var alignment: Alignment { Alignment(horizontal: isRight ? .trailing : .leading, vertical: isTop ? .top : .bottom) }

    /// Space around the cards inside their window, for shadows and movement: little on the
    /// sides that touch the screen's edges, more on the others.
    var margin: EdgeInsets {
        EdgeInsets(top: isTop ? 12 : 40, leading: isRight ? 40 : 14, bottom: isTop ? 44 : 24, trailing: isRight ? 14 : 40)
    }
}

extension PopupSize {
    struct Metrics {
        var width, tile, title, body, padding, spacing, control, radius: CGFloat
    }

    var metrics: Metrics {
        switch self {
        case .compact: Metrics(width: 320, tile: 36, title: 14, body: 12, padding: 14, spacing: 12, control: 28, radius: 20)
        case .regular: Metrics(width: 380, tile: 48, title: 17, body: 13, padding: 18, spacing: 16, control: 32, radius: 24)
        case .large: Metrics(width: 460, tile: 60, title: 21, body: 15, padding: 22, spacing: 20, control: 40, radius: 28)
        }
    }
}
