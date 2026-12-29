import AppKit
import SwiftUI

extension Color {
    /// A colour of the pixel art, written as 0xRRGGBB.
    init(pixel value: Int) {
        self.init(.sRGB, red: Double(value >> 16 & 255) / 255, green: Double(value >> 8 & 255) / 255, blue: Double(value & 255) / 255)
    }
}

/// Covers its space with a pixel picture. What doesn't fit is cut off at the top, and evenly at
/// the sides unless `alignment` says otherwise. Its squares stay sharp, unless there are fewer on screen than in the picture.
struct PixelPicture: View {
    let image: CGImage?
    var alignment = Alignment.bottom
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        GeometryReader { space in
            if let image, space.size.width > 0 {
                let width = CGFloat(image.width), height = CGFloat(image.height)
                let scale = max(space.size.width / width, space.size.height / height)
                Image(decorative: image, scale: 1)
                    .resizable()
                    .interpolation(scale * displayScale >= 0.99 ? .none : .high)
                    .frame(width: width * scale, height: height * scale)
                    .frame(width: space.size.width, height: space.size.height, alignment: alignment)
                    .clipped()
            }
        }
        .accessibilityHidden(true)
    }
}

/// The friends and their landscapes, drawn once and kept.
@MainActor
enum FriendImages {
    private static var icons: [Friend: CGImage] = [:]
    private static var scenes: [Friend: CGImage] = [:]
    private static var alone: [Friend: CGImage] = [:]
    private static var banners: [Friend: CGImage] = [:]

    static func icon(_ friend: Friend) -> CGImage? { keep(&icons, friend) { FriendScene.icon($0) } }
    static func scene(_ friend: Friend) -> CGImage? { keep(&scenes, friend) { FriendScene.draw($0, at: nil) } }
    static func alone(_ friend: Friend) -> CGImage? { keep(&alone, friend) { FriendScene.draw($0, at: nil, alone: true) } }
    static func banner(_ friend: Friend) -> CGImage? { keep(&banners, friend) { FriendScene.banner($0) } }

    private static func keep(_ kept: inout [Friend: CGImage], _ friend: Friend, _ draw: (Friend) -> PixelArt) -> CGImage? {
        if let image = kept[friend] { return image }
        let image = draw(friend).image
        kept[friend] = image
        return image
    }
}

/// A friend alone, two points for each of their pixels.
struct FriendIcon: View {
    let friend: Friend
    var cell: CGFloat = 2

    var body: some View {
        PixelPicture(image: FriendImages.icon(friend))
            .frame(width: 12 * cell, height: CGFloat(Sprite.of(friend).height) * cell)
    }
}

/// A friend standing still in their landscape, with rounded corners.
struct FriendTile: View {
    let friend: Friend
    var size: CGFloat = 40
    var radius: CGFloat = 9

    var body: some View {
        PixelPicture(image: FriendImages.scene(friend))
            .frame(width: size, height: size)
            .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
    }
}

/// A friend in their landscape or without it, acting the reminder out since `start`, or standing still.
struct FriendPicture: View {
    let friend: Friend
    var start: Date?
    var alone = false

    var body: some View {
        if let start {
            TimelineView(.animation(minimumInterval: 1 / 12)) { context in
                PixelPicture(image: FriendScene.draw(friend, at: max(context.date.timeIntervalSince(start), 0), alone: alone).image)
            }
        } else {
            PixelPicture(image: alone ? FriendImages.alone(friend) : FriendImages.scene(friend))
        }
    }
}

/// A box with stepped corners, as if it were drawn in large square pixels.
struct PixelBox: Shape {
    /// One square, and how many of them a corner has.
    var pixel: CGFloat = 4
    var steps = 2

    func path(in rect: CGRect) -> Path {
        var corner = [CGPoint(x: rect.maxX - CGFloat(steps) * pixel, y: rect.minY)]
        for k in 1...steps {
            let y = rect.minY + CGFloat(k) * pixel
            corner.append(CGPoint(x: rect.maxX - CGFloat(steps - k + 1) * pixel, y: y))
            corner.append(CGPoint(x: rect.maxX - CGFloat(steps - k) * pixel, y: y))
        }
        // The top right corner, and its mirror images around the box.
        func acrossX(_ p: CGPoint) -> CGPoint { CGPoint(x: rect.minX + rect.maxX - p.x, y: p.y) }
        func acrossY(_ p: CGPoint) -> CGPoint { CGPoint(x: p.x, y: rect.minY + rect.maxY - p.y) }
        var path = Path()
        path.addLines(corner + corner.reversed().map(acrossY) + corner.map { acrossX(acrossY($0)) } + corner.reversed().map(acrossX))
        path.closeSubpath()
        return path
    }
}

/// The font made of square pixels. It has the letters of English and its neighbours, and no Bangla.
enum PixelFont {
    /// `nil` if the file in the app couldn't be used.
    static let name: String? = {
        let name = "Jersey10-Regular"
        guard let file = Bundle.main.url(forResource: name, withExtension: "ttf") else { return nil }
        CTFontManagerRegisterFontsForURL(file as CFURL, .process, nil)
        return NSFont(name: name, size: 12) == nil ? nil : name
    }()

    static func canWrite(_ text: String) -> Bool {
        text.unicodeScalars.allSatisfy { letter in
            switch letter.value {
            case 0x20...0x7E, 0xBF...0x107, 0x2013, 0x2014, 0x2018, 0x2019, 0x201C, 0x201D, 0x2026: true
            default: false
            }
        }
    }

    /// The pixel font, if it has all of the text's letters.
    static func font(for text: String, size: CGFloat, otherwise other: Font) -> Font {
        guard let name, canWrite(text) else { return other }
        return .custom(name, fixedSize: size)
    }
}

/// A moving landscape. It rests while its window is behind others, to spare the battery, and
/// doesn't move at all with Reduce Motion or with Dayglim's own animations turned off.
struct DayViewPicture: View {
    let view: DayView
    /// Rows of open sky above it, for a whole screen.
    var sky = 0
    var restsInBackground = true

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.controlActiveState) private var activeState
    @AppStorage(Prefs.animationsEnabled) private var animates = true

    private static let opened = Date()

    var body: some View {
        if reduceMotion || !animates {
            PixelPicture(image: view.draw(5, sky: sky).image)
        } else {
            TimelineView(.animation(minimumInterval: 1 / 12, paused: restsInBackground && activeState == .inactive)) { context in
                PixelPicture(image: view.draw(4 + context.date.timeIntervalSince(Self.opened), sky: sky).image)
            }
        }
    }
}

/// A countdown such as 0:14, in square pixels.
struct PixelDigits: View {
    let text: String
    var cell: CGFloat = 12

    private static let shapes: [Character: [String]] = [
        "0": ["01110", "10001", "10001", "10001", "10001", "10001", "01110"], "1": ["00100", "01100", "00100", "00100", "00100", "00100", "01110"],
        "2": ["01110", "10001", "00001", "00110", "01000", "10000", "11111"], "3": ["11110", "00001", "00001", "01110", "00001", "00001", "11110"],
        "4": ["00010", "00110", "01010", "10010", "11111", "00010", "00010"], "5": ["11111", "10000", "11110", "00001", "00001", "10001", "01110"],
        "6": ["00110", "01000", "10000", "11110", "10001", "10001", "01110"], "7": ["11111", "00001", "00010", "00100", "01000", "01000", "01000"],
        "8": ["01110", "10001", "10001", "01110", "10001", "10001", "01110"], "9": ["01110", "10001", "10001", "01111", "00001", "00010", "01100"],
        ":": ["0", "0", "1", "0", "1", "0", "0"],
    ]

    /// Whether every letter has a shape. Bangla numbers don't, and are written as text.
    static func canDraw(_ text: String) -> Bool { text.allSatisfy { shapes[$0] != nil } }

    private var glyphs: [[String]] { text.compactMap { Self.shapes[$0] } }
    private var columns: Int { glyphs.reduce(0) { $0 + $1[0].count + 1 } - 1 }

    var body: some View {
        Canvas { context, _ in
            var x: CGFloat = 0
            for glyph in glyphs {
                for (row, line) in glyph.enumerated() {
                    for (column, mark) in line.enumerated() where mark == "1" {
                        let square = CGRect(x: x + CGFloat(column) * cell, y: CGFloat(row) * cell, width: cell, height: cell)
                        context.fill(Path(square), with: .foreground)
                    }
                }
                x += CGFloat(glyph[0].count + 1) * cell
            }
        }
        .frame(width: CGFloat(max(columns, 1)) * cell, height: 7 * cell)
    }
}
