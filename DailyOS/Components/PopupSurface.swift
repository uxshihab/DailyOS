import SwiftUI

private struct OnCardKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// Set inside floating cards, where the main button is black or white instead of teal.
    var isOnCard: Bool {
        get { self[OnCardKey.self] }
        set { self[OnCardKey.self] = newValue }
    }
}

extension View {
    /// The plain rounded surface of a floating card.
    func popupSurface(cornerRadius: CGFloat = 18) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        return environment(\.isOnCard, true)
            .background(shape.fill(Color.dsPopup))
            .clipShape(shape)
            .overlay(shape.strokeBorder(Color.dsCardBorder))
    }
}
