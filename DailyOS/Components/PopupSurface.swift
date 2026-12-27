import SwiftUI

extension View {
    /// The plain rounded surface of a floating card.
    func popupSurface(cornerRadius: CGFloat = 18) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        return background(shape.fill(Color.dsPopup))
            .clipShape(shape)
            .overlay(shape.strokeBorder(Color.dsCardBorder))
    }
}
