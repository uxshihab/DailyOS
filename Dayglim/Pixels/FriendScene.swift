import Foundation

/// A friend in a little landscape, acting out the reminder: 120 by 164, for cards and lists.
enum FriendScene {
    static let width = 120, height = 164
    static let bannerWidth = 680, bannerHeight = 98
    private static let ground = 144

    private struct Land {
        /// Blocks of eight, as x, y, width and height.
        struct Layer { let color: Int, blocks: [[Int]] }
        let sky: Int
        let layers: [Layer]

        init(_ sky: Int, _ layers: [(Int, String)]) {
            self.sky = sky
            self.layers = layers.map { color, blocks in
                Layer(color: color, blocks: blocks.split(separator: " ").map { $0.split(separator: ",").compactMap { Int($0) } })
            }
        }
    }

    private static let lands: [Land] = [
        Land(0xBFE4FF, [(0xFFFFFF, "2,3,4,1 1,4,6,1 10,6,4,1"), (0x5DB4F7, "0,16,15,5 1,15,3,1 7,15,3,1 12,15,2,1"), (0x2F86E8, "0,19,15,2 3,18,3,1 9,18,4,1")]),
        Land(0xD3F4F6, [(0xFFFFFF, "9,2,4,1 8,3,6,1"), (0xA9DEDD, "2,8,1,1 1,9,3,1 0,10,5,1 0,11,6,9 10,6,1,1 9,7,3,1 8,8,5,1 7,9,7,1 6,10,9,10"), (0x4FBE8A, "0,17,15,4 3,16,4,1 11,16,3,1")]),
        Land(0xCDE8FF, [(0xFFD84D, "11,1,2,1 10,2,4,2 11,4,2,1"), (0xFFFFFF, "1,3,5,1 2,2,2,1"), (0xA79BEA, "0,12,4,6 4,13,5,5 9,11,6,7"), (0x6FCB63, "0,17,15,4 2,16,3,1 10,16,4,1")]),
        Land(0xDDF6D0, [(0xFFD84D, "11,2,2,2"), (0xA5E388, "0,13,6,8 6,14,4,7 10,12,5,9"), (0x55C35B, "0,17,15,4 2,16,2,1 11,16,2,1")]),
        Land(0x4A2F78, [(0xFFD36B, "2,3,1,1 12,2,1,1 9,5,1,1"), (0x6B4497, "0,13,6,8 6,12,9,9"), (0x33205E, "0,17,15,4 3,16,4,1 11,16,3,1")]),
        Land(0x23246B, [(0xFFE9A8, "2,3,1,1 7,1,1,1 12,4,1,1 4,6,1,1 13,9,1,1"), (0x34358A, "0,13,5,8 5,14,4,7 9,12,6,9"), (0x15164A, "0,17,15,4 3,16,3,1 10,16,3,1")]),
        Land(0xD6ECFF, [(0xFFFFFF, "1,3,4,1 9,5,5,1 10,4,3,1"), (0xF7B9C9, "0,13,5,6 5,12,5,7 10,14,5,5"), (0x7CCB74, "0,17,15,4 1,16,3,1 8,16,5,1")]),
    ]

    /// White text is needed on the two dark landscapes.
    static func isDark(_ friend: Friend) -> Bool { friend == .calm || friend == .sleep }

    /// 0 up to 1 and back, in steps, each way taking `seconds`.
    private static func sway(_ t: Double, _ seconds: Double, _ steps: Double) -> Double {
        let p = (t / seconds).truncatingRemainder(dividingBy: 2)
        return ((p < 1 ? p : 2 - p) * steps + 0.5).rounded(.down) / steps
    }

    /// Of a friend without their landscape, who stands at the bottom edge.
    static let aloneHeight = ground + 4

    /// `t` seconds after they came up. `nil` draws them standing still. `alone` leaves out the landscape.
    static func draw(_ friend: Friend, at t: Double?, alone: Bool = false) -> PixelArt {
        let art = PixelArt(width, alone ? aloneHeight : height)
        if !alone {
            let land = lands[friend.rawValue]
            art.block(0, 0, width, height, land.sky)
            for layer in land.layers {
                for b in layer.blocks { art.block(b[0] * 8, b[1] * 8 - 4, b[2] * 8, b[3] * 8, layer.color) }
            }
        }

        let time = t ?? 1.4
        let moves = t != nil
        // They jump up from below, a little too high, and settle.
        let rise = moves && time < 0.5 ? time / 0.5 - 1 : 0
        let spring = 2.70158 * rise * rise * rise + 1.70158 * rise * rise
        let drop = PixelArt.whole(-120 * spring)
        let act = max(0, time - 0.6)
        var tall = 1.0, lean = 0.0
        if moves {
            switch friend {
            case .water: lean = -sway(act, 1.1, 2)
            case .eyes: break
            case .stretch: tall = 1 + 0.2 * sway(act, 1, 4)
            case .meals: tall = 1 - 0.08 * sway(act, 0.42, 1)
            case .calm: tall = 1 + 0.08 * sway(act, 0.5, 2)
            case .sleep: lean = -1.4 * sway(act, 1.7, 4)
            case .other: tall = 1 + 0.06 * sway(act, 0.8, 2)
            }
        }

        let sprite = Sprite.of(friend)
        let size = switch friend {
        case .eyes, .stretch, .calm, .other: 7
        case .water, .meals, .sleep: 6
        }
        let left = switch friend {
        case .water, .meals, .sleep: 7
        case .eyes, .stretch, .calm, .other: 60 - 6 * size
        }
        let rows = sprite.height
        func topOf(_ row: Int) -> Int { ground - PixelArt.whole(Double((rows - row) * size) * tall) + drop }
        func cell(_ x: Int, _ row: Int, _ shiftX: Int, _ shiftY: Int, _ color: Int) {
            let y = topOf(row)
            let bend = PixelArt.whole(lean * Double(rows - row) / Double(rows) * Double(size))
            art.block(left + (x + shiftX) * size + bend, y + shiftY * size, size, topOf(row + 1) - y, color)
        }

        let isShut = moves && time.truncatingRemainder(dividingBy: 3.4) > 3.2
        // The eye looks one way, then at something far off.
        let glance = friend == .eyes && moves ? act.truncatingRemainder(dividingBy: 3.4) : 0
        let look: (x: Int, y: Int) = glance < 0.7 ? (0, 0) : (glance < 1.5 ? (-1, 0) : (1, -1))
        let raysRest = friend == .other && moves && sway(act, 0.6, 1) > 0
        for y in 0..<rows {
            for x in 0..<12 {
                let mark = sprite.rows[y][x]
                guard let paint = sprite.paint(mark), !(raysRest && y < 3) else { continue }
                cell(x, y, 0, 0, mark == Sprite.eye ? (friend == .eyes ? 0xFFFFFF : sprite.body) : paint)
            }
        }
        for y in 0..<rows {
            for x in 0..<12 where sprite.rows[y][x] == Sprite.eye {
                if isShut, friend == .eyes || (y + 1 < rows && sprite.rows[y + 1][x] == Sprite.eye) { continue }
                cell(x, y, look.x, look.y, 0x15161C)
            }
        }

        switch friend {
        case .water:
            glass(art, 84, 110 + drop, moves ? act.truncatingRemainder(dividingBy: 6) : 0, moves ? sway(act, 1.1, 2) : 0)
        case .meals: sandwich(art, 80, 122 + drop, moves ? act.truncatingRemainder(dividingBy: 5) : 0)
        case .calm: notebook(art, 38, 122 + drop, moves ? act.truncatingRemainder(dividingBy: 6) : 6)
        case .sleep: snore(art, 84, 66 + drop, moves ? act : 0.9, alone ? sprite.body : 0xFFFFFF)
        case .eyes, .stretch, .other: break
        }
        return art
    }

    /// Emptied in six sips.
    private static func glass(_ art: PixelArt, _ x: Int, _ y: Int, _ t: Double, _ tip: Double) {
        let full = 20 - min(6, Int(t / 0.6)) * 20 / 6
        for row in 0..<32 {
            let shift = -Int(tip * 8 * Double(31 - row) / 31)
            art.block(x + shift, y + row, 4, 1, 0x14203D)
            art.block(x + shift + 20, y + row, 4, 1, 0x14203D)
            art.block(x + shift + 4, y + row, 16, 1, row >= 28 ? 0x14203D : (row >= 28 - full ? 0x2F9BFF : 0xEAF7FF))
        }
    }

    private static func sandwich(_ art: PixelArt, _ x: Int, _ y: Int, _ t: Double) {
        let eaten = min(5, Int(t / 0.8)) * 7
        let layers: [(x: Int, y: Int, w: Int, h: Int, color: Int)] = [(2, 0, 32, 6, 0xE3A85B), (0, 6, 36, 4, 0x6FCB63), (2, 10, 32, 5, 0xFF7A6B), (2, 15, 32, 6, 0xE3A85B)]
        for layer in layers {
            let from = max(layer.x, eaten)
            art.block(x + from, y + layer.y, layer.x + layer.w - from, layer.h, layer.color)
        }
    }

    /// Three good things, written down one after another.
    private static func notebook(_ art: PixelArt, _ x: Int, _ y: Int, _ t: Double) {
        art.block(x, y, 44, 24, 0xFFFFFF)
        art.block(x + 21, y, 2, 24, 0xC9BFE0)
        for i in 0..<3 {
            art.block(x + 4, y + 5 + i * 6, 13, 2, 0xB9ACD6)
            let written = Int((t - 0.5 - Double(i) * 1.2) * 13)
            art.block(x + 27, y + 5 + i * 6, min(max(written, 0), 13), 2, 0xFF4D7D)
        }
    }

    private static func snore(_ art: PixelArt, _ x: Int, _ y: Int, _ t: Double, _ color: Int) {
        let letter: [(x: Int, y: Int, w: Int)] = [(0, 0, 12), (8, 4, 4), (4, 8, 4), (0, 12, 12)]
        for i in 0..<2 {
            let p = (t / 2.6 + Double(i) * 0.5).truncatingRemainder(dividingBy: 1)
            let alpha = p < 0.2 ? p * 5 : 1 - (p - 0.2) / 0.8
            let zx = x + Int(p * 12), zy = y - Int(p * 34)
            for part in letter {
                for j in 0..<4 { for k in 0..<part.w { art.set(zx + part.x + k, zy + part.y + j, color, alpha) } }
            }
        }
    }

    /// A friend at the left of a wide landscape, with room beside them for text.
    static func banner(_ friend: Friend) -> PixelArt {
        let art = PixelArt(bannerWidth, bannerHeight)
        let land = lands[friend.rawValue]
        art.block(0, 0, bannerWidth, bannerHeight, land.sky)
        for layer in land.layers {
            for b in layer.blocks {
                let isSky = b[1] + b[3] <= 8
                for tile in 0...(bannerWidth / 120) {
                    let x = tile * 120 + b[0] * 8
                    // The sky keeps clear of the text, and isn't the same all the way along.
                    if !isSky {
                        art.block(x, b[1] * 8 - 70, b[2] * 8, bannerHeight, layer.color)
                    } else if tile >= 2, (tile + b[0]) % 2 == 0 {
                        art.block(x, b[1] * 8 - 4, b[2] * 8, b[3] * 8, layer.color)
                    }
                }
            }
        }
        let sprite = Sprite.of(friend)
        for y in 0..<sprite.height {
            for x in 0..<12 {
                if let paint = sprite.paint(sprite.rows[y][x]) { art.block(26 + x * 5, 88 - (sprite.height - y) * 5, 5, 5, paint) }
            }
        }
        return art
    }

    /// The friend alone on nothing, one pixel per cell.
    static func icon(_ friend: Friend) -> PixelArt {
        let sprite = Sprite.of(friend)
        let art = PixelArt(12, sprite.height)
        for y in 0..<sprite.height {
            for x in 0..<12 { if let paint = sprite.paint(sprite.rows[y][x]) { art.set(x, y, paint) } }
        }
        return art
    }
}
