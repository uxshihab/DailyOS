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

/// How a card looks: the friend in a small landscape beside the words, everything in square pixels, or
/// a plain card with the friend sitting on its edge.
enum CardStyle: String, CaseIterable, Identifiable {
    case scene, pixel, onTop

    var id: String { rawValue }
    var title: String {
        switch self {
        case .scene: String(localized: "Small scene")
        case .pixel: String(localized: "All pixel")
        case .onTop: String(localized: "Sitting on top")
        }
    }
}

struct PopupLayout: Equatable {
    var corner = PopupCorner.topRight
    var size = PopupSize.regular
    var style = CardStyle.scene
}

/// The colours of a card in square pixels: each friend's own, with the same dark edge and words around them all.
struct CardPaint: Equatable {
    let fill, edge, drop, words, quiet: Int

    private static let papers = [0x9CD2FF, 0xA3E9EC, 0xFFCE9E, 0xB4EC9F, 0xFFBBCF, 0xCCC7FF, 0xD9E4F2]

    static func of(_ friend: Friend, dark: Bool) -> CardPaint {
        let paper = papers[friend.rawValue]
        return dark
            ? CardPaint(fill: mix(0x171C2B, paper, 0.13), edge: mix(0x171C2B, paper, 0.62), drop: 0x05070D, words: 0xFFFFFF, quiet: mix(0x171C2B, 0xFFFFFF, 0.78))
            : CardPaint(fill: paper, edge: 0x14203D, drop: 0x0A1226, words: 0x14203D, quiet: mix(paper, 0x14203D, 0.84))
    }

    private static func mix(_ a: Int, _ b: Int, _ t: Double) -> Int {
        [16, 8, 0].reduce(0) { sum, shift in
            let x = Double(a >> shift & 255), y = Double(b >> shift & 255)
            return sum | Int((x + (y - x) * t + 0.5).rounded(.down)) << shift
        }
    }
}
