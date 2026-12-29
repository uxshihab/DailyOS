import CoreGraphics
import Foundation

/// The friends' shapes, twelve pixels wide.
struct Sprite {
    let body, light, shade: Int
    let rows: [[UInt8]]
    /// An eye.
    static let eye = UInt8(ascii: "E")

    var height: Int { rows.count }

    init(_ body: Int, _ light: Int, _ shade: Int, _ rows: String) {
        self.body = body
        self.light = light
        self.shade = shade
        self.rows = rows.split(separator: "|").map { Array($0.utf8) }
    }

    /// The colour of a cell, or `nil` where there's nothing.
    func paint(_ cell: UInt8) -> Int? {
        switch cell {
        case UInt8(ascii: "."): nil
        case UInt8(ascii: "L"): light
        case UInt8(ascii: "D"): shade
        case Self.eye: 0x15161C
        case UInt8(ascii: "W"): 0xFFFFFF
        default: body
        }
    }

    static func of(_ friend: Friend) -> Sprite { all[friend.rawValue] }

    private static let all: [Sprite] = [
        Sprite(0x2F86FF, 0x8CC4FF, 0x1660D6, ".....XX.....|.....XX.....|....XXXX....|....LXXX....|...LLXXXX...|...LXXXXX...|..LXXXXXXX..|.LXXXXXXXXX.|.XXEXXXXEXX.|.XXEXXXXEXX.|.XXXXXXXXXX.|.DXXXXXXXXD.|..DDXXXXDD..|....DDDD...."),
        Sprite(0x17B3C1, 0x7FE3E6, 0x0B8794, "...XXXXXX...|.LLXXXXXXXX.|LXXXWWWWXXXX|XXXWWEEWWXXX|XXXWWEEWWXXX|XXXXWWWWXXXX|DXXXXXXXXXXD|.DDXXXXXXDD.|...DDDDDD...|..DD....DD.."),
        Sprite(0xFF7F1F, 0xFFB47A, 0xD95B00, "X..........X|XX........XX|.XX.XXXX.XX.|..XXLLXXXX..|...LXXXXX...|...XEXXEX...|...XEXXEX...|...XXXXXX...|...XXXXXX...|...XXXXXX...|...DXXXXD...|...XX..XX...|...DD..DD..."),
        Sprite(0x35C15A, 0x96E6A9, 0x1E9440, "......DD....|.....D......|..XXX.XXXX..|.LLXXXXXXXX.|.LXXXXXXXXX.|XXXXXXXXXXXX|XXXEXXXXEXXX|XXXEXXXXEXXX|XXXXXXXXXXXX|.XXXXXXXXXD.|.DXXXXXXXDD.|..DDXX.DDD.."),
        Sprite(0xFF4D7D, 0xFFC04D, 0xD42A5B, ".....X......|....XX......|....XXX..X..|..X.XXXXXX..|..XXXXXXXXX.|.XXXXLLXXXX.|.XXXLLLLXXX.|.XXELLLLEXX.|.XXELLLLEXX.|.DXXLLLLXXD.|..DXXXXXXD..|...DDDDDD..."),
        Sprite(0x7C70FF, 0xC4BEFF, 0x5247D6, "....XXXX....|..LLXXX.....|.LLXXX......|.LXXXX......|LXXXXX......|XEEXXXX.....|XXXXXXXX...X|XXXXXXXXXXXX|.XXXXXXXXXX.|.DXXXXXXXXX.|..DDXXXXXD..|....DDDD...."),
        Sprite(0xFFB31A, 0xFFD666, 0xF28A00, ".....XX.....|.X...XX...X.|..X......X..|....LLXX....|..LLXXXXXX..|.LXXXXXXXXX.|XXXEXXXXEXXX|XXXEXXXXEXXX|XXXXXXXXXXXX|DDDDDDDDDDDD"),
    ]
}

/// A picture made of square pixels, drawn cell by cell. Rows above 0, if any, are extra sky.
/// The same maths as in the Windows app, so both show the same pictures.
final class PixelArt {
    struct Blob {
        let x, y, r: Double
        init(_ x: Double, _ y: Double, _ r: Double) { (self.x, self.y, self.r) = (x, y, r) }
    }

    let width: Int
    /// Rows from 0 down, without the extra sky.
    let base: Int
    let top: Int
    /// Red, green, blue and alpha, row by row.
    private(set) var data: [UInt8]

    var height: Int { base + top }

    init(_ width: Int, _ base: Int, top: Int = 0) {
        self.width = width
        self.base = base
        self.top = top
        data = [UInt8](repeating: 0, count: width * (base + top) * 4)
    }

    var image: CGImage? {
        guard let provider = CGDataProvider(data: Data(data) as CFData),
              let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        return CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4, space: space,
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.last.rawValue), provider: provider,
                       decode: nil, shouldInterpolate: false, intent: .defaultIntent)
    }

    // MARK: Chance and texture

    private static let pattern: [Double] = [0.0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5].map { ($0 + 0.5) / 16 }

    static func weave(_ x: Int, _ y: Int) -> Double { pattern[(y & 3) * 4 + (x & 3)] }

    /// The same number every time for the same place, from 0 to 1.
    static func chance(_ x: Int, _ y: Int = 0, _ seed: Int = 0) -> Double {
        let sum = Int64(x) &* 374_761_393 &+ Int64(y) &* 668_265_263 &+ Int64(seed) &* 2_147_483_647
        var n = Int32(truncatingIfNeeded: sum)
        n = (n ^ Int32(bitPattern: UInt32(bitPattern: n) >> 13)) &* 1_274_126_177
        let bits = UInt32(bitPattern: n ^ Int32(bitPattern: UInt32(bitPattern: n) >> 16))
        return Double(bits) / 4_294_967_296
    }

    static func noise(_ x: Double, _ seed: Int) -> Double {
        let floor = x.rounded(.down)
        let f = x - floor
        let e = f * f * (3 - 2 * f)
        let i = Int(floor)
        return chance(i, 0, seed) * (1 - e) + chance(i + 1, 0, seed) * e
    }

    /// `sin` has a version for each kind of number, which slows the compiler down in long sums.
    private func wave(_ x: Double) -> Double { sin(x) }

    static func whole(_ value: Double) -> Int { Int((value + 0.5).rounded(.down)) }

    private static func level(_ value: Double) -> UInt8 { UInt8(min(max(value.rounded(.toNearestOrEven), 0), 255)) }

    // MARK: Cells

    func set(_ x: Int, _ y: Int, _ color: Int, _ alpha: Double = 1) {
        blend(x, y, Double(color >> 16 & 255), Double(color >> 8 & 255), Double(color & 255), alpha)
    }

    func set(_ x: Double, _ y: Double, _ color: Int, _ alpha: Double = 1) {
        set(Self.whole(x), Self.whole(y), color, alpha)
    }

    private func blend(_ x: Int, _ baseY: Int, _ r: Double, _ g: Double, _ b: Double, _ alpha: Double) {
        let y = baseY + top
        guard x >= 0, y >= 0, x < width, y < height else { return }
        let i = (y * width + x) * 4
        if alpha < 1, data[i + 3] == 0 {
            // On nothing.
            data[i] = Self.level(r)
            data[i + 1] = Self.level(g)
            data[i + 2] = Self.level(b)
            data[i + 3] = Self.level(alpha * 255)
            return
        }
        if alpha == 1 {
            data[i] = UInt8(r)
            data[i + 1] = UInt8(g)
            data[i + 2] = UInt8(b)
        } else {
            let rest = 1 - alpha
            data[i] = Self.level(Double(data[i]) * rest + r * alpha)
            data[i + 1] = Self.level(Double(data[i + 1]) * rest + g * alpha)
            data[i + 2] = Self.level(Double(data[i + 2]) * rest + b * alpha)
        }
        data[i + 3] = 255
    }

    func block(_ x: Int, _ y: Int, _ w: Int, _ h: Int, _ color: Int) {
        guard w > 0, h > 0 else { return }
        for j in 0..<h { for i in 0..<w { set(x + i, y + j, color) } }
    }

    // MARK: Shapes

    func sky(_ stops: [Int], bottom: Int) {
        for y in -top..<base {
            for x in 0..<width {
                if y < 0 { set(x, y, stops[0]); continue }
                if y >= bottom { set(x, y, stops[stops.count - 1]); continue }
                let f = Double(y) / Double(bottom) * Double(stops.count - 1)
                let k = Int(f.rounded(.down))
                let slope = (f - Double(k) - 0.5) * 2.1 + 0.5
                let e = slope + (Self.noise(Double(x) / 26, k + 9) - 0.5) * 0.5
                set(x, y, stops[min(stops.count - 1, k + (e > Self.weave(x, y) ? 1 : 0))])
            }
        }
    }

    /// Round shapes lit from above, sharing one flat bottom.
    func puff(_ blobs: [Blob], bottom: Double, _ paint: [Int], _ alpha: Double = 1) {
        let left = blobs.map { $0.x - $0.r }.min() ?? 0
        let right = blobs.map { $0.x + $0.r }.max() ?? 0
        let high = blobs.map { $0.y - $0.r }.min() ?? 0
        let count = Double(paint.count)
        var y = high.rounded(.down)
        while y <= bottom {
            var x = left.rounded(.down)
            while x <= right {
                var best = -1.0
                var light = 0.0
                for blob in blobs {
                    let u = (x - blob.x) / blob.r
                    let v = (y - blob.y) / blob.r
                    let m = 1 - (u * u + v * v).squareRoot()
                    if m > 0, m * blob.r > best {
                        best = m * blob.r
                        light = -u * 0.42 - v * 0.86
                    }
                }
                if best >= 0 {
                    let dark = (1 - (light + 1) / 2) * count
                    let grain = (Self.weave(Int(x), Int(y)) - 0.5) * 0.8
                    let shade = max(0, min(count - 0.01, dark + grain + (bottom - y < 2 ? 1 : 0)))
                    set(x, y, paint[Int(shade)], alpha)
                }
                x += 1
            }
            y += 1
        }
    }

    func cloud(_ x: Double, _ bottom: Double, _ w: Double, _ seed: Int, _ paint: [Int], _ alpha: Double = 1) {
        let n = max(3, Self.whole(w / 9))
        let blobs = (0..<n).map { i -> Blob in
            let u = (Double(i) + 0.5) / Double(n)
            let arch = wave(u * Double.pi)
            let r = w * (0.11 + 0.13 * arch) * (0.75 + Self.chance(i, seed) * 0.5)
            let lift = arch * w * 0.07 * Self.chance(i, seed + 3)
            return Blob(x + (u - 0.5) * w * 0.86, bottom - r * 0.55 - lift, r)
        }
        puff(blobs, bottom: bottom, paint, alpha)
    }

    func hill(_ edge: (Double) -> Double, _ paint: [Int], _ seed: Int = 1, _ tufts: Double = 0.05) {
        let deep = paint.count > 3 ? paint[3] : paint[2]
        for x in 0..<width {
            let start = Self.whole(edge(Double(x)))
            guard max(0, start) < base else { continue }
            for y in max(0, start)..<base {
                let k = Double(y - start)
                let grain = Self.weave(x, y)
                var color = deep
                if k < 1 { color = paint[0] } else if k < 3 + grain * 3 { color = paint[1] } else if k < 11 + grain * 7 { color = paint[2] }
                let chance = Self.chance(x, y, seed)
                if k > 1, chance < tufts { color = paint[1] } else if k > 1, chance > 1 - tufts { color = deep }
                set(x, y, color)
            }
        }
    }

    func blades(_ edge: (Double) -> Double, _ color: Int, _ t: Double, _ count: Int, _ seed: Int, _ tall: Double = 3) {
        for i in 0..<count {
            let x = Self.chance(i, seed) * Double(width)
            let y = edge(x) + Self.chance(i, seed, 5) * 5
            let sway = wave(t * 1.6 + x * 0.06) * 1.3
            let h = 1 + Self.chance(i, seed, 2) * tall
            var k = 0.0
            while k < h {
                set(x + sway * k / tall, y - k, color)
                k += 1
            }
        }
    }

    func flower(_ x0: Double, _ y0: Double, _ color: Int, _ t: Double, _ stem: Int) {
        let sway = wave(t * 1.6 + x0 * 0.06) * 0.8
        for k in 0..<stem { set(x0 + sway * Double(k) / Double(stem), y0 - Double(k), 0x2E8B4A) }
        let x = x0 + sway, y = y0 - Double(stem)
        set(x, y - 1, color)
        set(x - 1, y, color)
        set(x + 1, y, color)
        set(x, y + 1, color)
        set(x, y, 0xFFE27A)
    }

    func pine(_ x: Double, _ y0: Double, _ h: Double, _ paint: [Int], bare: Bool = false) {
        var y = y0
        if bare {
            y += 2
        } else {
            set(x, y, 0x4A3728)
            set(x, y - 1, 0x4A3728)
        }
        var k = 0
        while Double(k) < h {
            let w = Double(k % 4) * 0.55 + Double(k) * 0.3
            var i = Double(-Self.whole(w))
            while i <= w {
                let color = i < -w * 0.25 ? paint[0] : (i > w * 0.45 ? paint[2] : paint[1])
                set(x + i, y - 1 - h + Double(k), color)
                i += 1
            }
            k += 1
        }
    }

    func tree(_ x: Double, _ y: Double, _ r: Double, _ paint: [Int], trunk: Int = 0x6B4A34) {
        var k = 0.0
        while k < r * 1.1 {
            var i = 0.0
            while i < max(1, r / 5) {
                set(x + i, y - k, trunk)
                i += 1
            }
            k += 1
        }
        puff([Blob(x, y - r * 1.7, r), Blob(x - r * 0.75, y - r * 1.25, r * 0.72), Blob(x + r * 0.8, y - r * 1.2, r * 0.7),
              Blob(x + r * 0.2, y - r * 2.2, r * 0.6)], bottom: y - r * 0.6, paint)
    }

    /// A friend standing at y. They blink now and then, each at a moment of their own.
    func who(_ friend: Friend, _ px: Double, _ py: Double, _ t: Double = 0, flip: Bool = false, lean: Double = 0) {
        let sprite = Sprite.of(friend)
        let own: Double = switch friend {
        case .eyes, .other: 3
        case .stretch: 7
        case .meals, .calm: 5
        case .water, .sleep: 4
        }
        let isShut = (t + own * 0.7 + px * 0.01).truncatingRemainder(dividingBy: 4.1) < 0.16
        let x = Self.whole(px), y = Self.whole(py) - sprite.height
        for j in 0..<sprite.height {
            for i in 0..<12 {
                let column = flip ? 11 - i : i
                let cell = sprite.rows[j][column]
                guard var color = sprite.paint(cell) else { continue }
                if cell == Sprite.eye, isShut, friend != .sleep {
                    if friend == .eyes {
                        color = 0xFFFFFF
                    } else if j + 1 < sprite.height, sprite.rows[j + 1][column] == Sprite.eye {
                        color = sprite.body
                    }
                }
                set(x + i + (j < 4 ? Self.whole(lean) : 0), y + j, color)
            }
        }
    }

    func line(_ x0: Double, _ y0: Double, _ x1: Double, _ y1: Double, _ color: Int, sag: Double = 0, _ alpha: Double = 1) {
        let dx = x1 - x0, dy = y1 - y0
        let n = (dx * dx + dy * dy).squareRoot().rounded(.up)
        guard n > 0 else { return }
        var i = 0.0
        while i <= n {
            let u = i / n
            set(x0 + dx * u, y0 + dy * u + wave(u * Double.pi) * sag, color, alpha)
            i += 1
        }
    }

    func disc(_ x: Double, _ y: Double, _ r: Double, _ color: Int) {
        let edge = Int(r.rounded(.up))
        for j in -edge...edge {
            for i in -edge...edge where Double(i) <= r && Double(j) <= r {
                if Double(i * i + j * j) <= r * r + r * 0.3 { set(x + Double(i), y + Double(j), color) }
            }
        }
    }

    func halo(_ x: Int, _ y: Int, _ r: Int, _ color: Int, _ strength: Double) {
        for j in -r...r {
            for i in -r...r {
                let m = 1 - Double(i * i + j * j).squareRoot() / Double(r)
                guard m > 0 else { continue }
                let glow = m * m * strength + (Self.weave(x + i, y + j) - 0.5) * 0.05
                set(x + i, y + j, color, (glow * 12 + 0.5).rounded(.down) / 12)
            }
        }
    }

    /// Water from y down: what's above it, upside down and rippling.
    func mirror(_ y0: Int, _ tint: Int, _ strength: Double, _ t: Double) {
        let source = data
        for y in y0..<base {
            let k = Double(y - y0)
            let from = max(0, y0 - 1 - Self.whole(k * 1.15))
            let offset = Self.whole(wave(Double(y) * 1.7 + t * 1.8) * (0.35 + k * 0.05))
            for x in 0..<width {
                let q = ((from + top) * width + min(max(x + offset, 0), width - 1)) * 4
                blend(x, y, Double(source[q]), Double(source[q + 1]), Double(source[q + 2]), 1)
                set(x, y, tint, strength + k * 0.006)
            }
        }
    }

    func glints(_ y0: Int, _ color: Int, _ count: Int, _ seed: Int, _ t: Double) {
        for i in 0..<count {
            let p = (t * 0.35 + Self.chance(i, seed, 1)).truncatingRemainder(dividingBy: 1)
            if p > 0.62 { continue }
            let y = Double(y0) + 1 + pow(Self.chance(i, seed), 0.8) * Double(base - y0 - 2)
            let w = 2 + (y - Double(y0)) * 0.28 * (0.5 + Self.chance(i, seed, 2))
            let x = Self.chance(i, seed, 3) * Double(width) + p * 3
            var k = 0.0
            while k < w {
                set(x + k, y, color, 0.75)
                k += 1
            }
        }
    }

    func bird(_ x: Double, _ y: Double, _ t: Double, _ color: Int) {
        let u: Double = wave(t * 5 + x) > 0 ? -1 : 1
        set(x, y, color)
        set(x - 1, y + u * 0.6 - 0.4, color)
        set(x + 1, y + u * 0.6 - 0.4, color)
        set(x - 2, y + u, color)
        set(x + 2, y + u, color)
    }
}
