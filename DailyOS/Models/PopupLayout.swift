import Foundation

/// The corner of the screen reminder popups float in.
enum PopupCorner: String, CaseIterable, Identifiable {
    case topRight, topLeft, bottomRight, bottomLeft

    var id: String { rawValue }
    var title: String {
        switch self {
        case .topRight: String(localized: "Top right")
        case .topLeft: String(localized: "Top left")
        case .bottomRight: String(localized: "Bottom right")
        case .bottomLeft: String(localized: "Bottom left")
        }
    }

    var isTop: Bool { self == .topRight || self == .topLeft }
    var isRight: Bool { self == .topRight || self == .bottomRight }

    /// Where a window of `size` goes inside `area`, the part of the screen clear of the menu
    /// bar and Dock. The origin is at the bottom left, as everywhere in AppKit.
    func frame(for size: CGSize, in area: CGRect) -> CGRect {
        let height = min(size.height, area.height)
        return CGRect(x: isRight ? area.maxX - size.width : area.minX,
                      y: isTop ? area.maxY - height : area.minY,
                      width: size.width, height: height)
    }
}

enum PopupSize: String, CaseIterable, Identifiable {
    case compact, regular, large

    var id: String { rawValue }
    var title: String {
        switch self {
        case .compact: String(localized: "Compact")
        case .regular: String(localized: "Regular")
        case .large: String(localized: "Large")
        }
    }
}

struct PopupLayout: Equatable {
    var corner = PopupCorner.topRight
    var size = PopupSize.regular
}
