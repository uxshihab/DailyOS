import Foundation

/// The view at the top of Today. Each belongs to a part of the day; rain comes now and then.
enum DayView: String, CaseIterable {
    case lake, kite, forest, clouds, night, rain

    static let width = 296, height = 72

    /// One day in six is a rainy one, the same all day.
    static func at(_ now: Date, calendar: Calendar = .current) -> DayView {
        let hour = calendar.component(.hour, from: now)
        if hour >= 20 || hour < 5 { return .night }
        let dayOfYear = calendar.ordinality(of: .day, in: .year, for: now) ?? 1
        if hour >= 10, PixelArt.chance(dayOfYear, calendar.component(.year, from: now)) < 1.0 / 6 { return .rain }
        switch hour {
        case ..<10: return .lake
        case ..<14: return .kite
        case ..<17: return .forest
        default: return .clouds
        }
    }

    /// Text over the view, readable on the part it sits on.
    var ink: Int {
        switch self {
        case .kite: 0x10203A
        case .lake: 0x16294A
        case .clouds: 0x2B1F52
        case .rain: 0x14302F
        case .forest: 0x12352A
        case .night: 0xFFFFFF
        }
    }

    /// The view, `t` seconds in. `sky` adds rows of open sky above it, for a whole screen.
    func draw(_ t: Double, sky: Int = 0) -> PixelArt {
        let art = PixelArt(Self.width, Self.height, top: sky)
        switch self {
        case .kite: Self.kite(art, t)
        case .lake: Self.lake(art, t)
        case .clouds: Self.clouds(art, t)
        case .rain: Self.rain(art, t)
        case .forest: Self.forest(art, t)
        case .night: Self.night(art, t)
        }
        return art
    }

    // MARK: Shared pieces

    private static let w = Double(width)

    private static func chance(_ x: Int, _ y: Int = 0, _ seed: Int = 0) -> Double { PixelArt.chance(x, y, seed) }
    private static func wave(_ x: Double) -> Double { sin(x) }
    private static func noise(_ x: Double, _ seed: Int) -> Double { PixelArt.noise(x, seed) }

    /// Moves along and comes back in on the other side.
    private static func drift(_ x: Double, _ speed: Double, _ t: Double, _ margin: Double) -> Double {
        let span = w + 2 * margin
        let at = (x + speed * t + margin).truncatingRemainder(dividingBy: span) + span
        return at.truncatingRemainder(dividingBy: span) - margin
    }

    private static let white = [0xFFFFFF, 0xFFFFFF, 0xEAF5FF, 0xCFE6FA, 0xB4D3F0]

    /// Clouds for the open sky above a view.
    private static func high(_ k: PixelArt, _ t: Double, _ paint: [Int], _ alpha: Double) {
        var i = 0
        while i * 17 + 12 < k.top {
            let x = drift(chance(i, 71) * w, 0.5 + chance(i, 72) * 0.6, t, 40)
            k.cloud(x, Double(-8 - i * 17), 30 + chance(i, 73) * 34, i + 40, paint, alpha)
            i += 1
        }
    }

    // MARK: Kite

    private static func kite(_ k: PixelArt, _ t: Double) {
        k.sky([0x5DB7F5, 0x76C5F8, 0x94D4FA, 0xB5E3FB, 0xD6F1FB, 0xEEFAF6], bottom: 58)
        high(k, t, white, 1)
        k.cloud(drift(262, 1.1, t, 40), 30, 62, 3, white)
        k.cloud(drift(146, 0.8, t, 40), 19, 36, 8, white)
        k.cloud(drift(12, 0.6, t, 40), 45, 46, 5, [0xFFFFFF, 0xF6FCFF, 0xE4F4FC, 0xD4ECFA], 0.9)
        func far(_ x: Double) -> Double { 54 - 5 * wave(x / 47 + 1) - 3 * noise(x / 19, 4) }
        func middle(_ x: Double) -> Double { 60 - 7 * wave(x / 71 - 0.9) - 1.6 * noise(x / 9, 6) }
        func near(_ x: Double) -> Double { 69 - 5 * wave(x / 90 + 2.2) - noise(x / 7, 8) }
        k.hill(far, [0xBFE8C8, 0xA6DDB8, 0x93D2AC], 1, 0.02)
        for i in 0..<16 {
            let at = Double(6 + i * 19) + chance(i, 2) * 9
            k.tree(at, far(at) + 1, 2 + chance(i, 3) * 1.6, [0x8FD0A0, 0x76C08E, 0x62AF80], trunk: 0x7FA58C)
        }
        k.hill(middle, [0xC5F07A, 0x9FE063, 0x7DD157, 0x62C250], 2, 0.05)
        k.tree(268, middle(268) + 2, 7, [0x7EDB62, 0x52BF55, 0x35A34E, 0x23864A])
        k.blades(middle, 0xB5EC72, t, 60, 11, 2)
        let x = 182.0, y = middle(188) + 1
        let kx = 223 + wave(t * 0.7) * 5, ky = 12 + wave(t * 1.1) * 2.5
        k.line(x + 11, y - 12, kx, ky + 5, 0xFFFFFF, sag: 7, 0.9)
        for j in -6...7 {
            let row = Double(j)
            let half = j < 0 ? 6 + row : (7 - row) * 0.8
            var i = Double(-Int((half + 0.5).rounded(.down)))
            while i <= half {
                k.set(kx + i + row * 0.25, ky + row, (i < 0) == (j < 0) ? 0xFF5C6C : 0xFFD23F)
                i += 1
            }
        }
        for i in 0..<15 {
            let n = Double(i)
            let flutter = wave(n * 0.8 - t * 4) * 1.6
            k.set(kx - 2 - n * 1.1, ky + 8 + n * 0.7 + flutter, i % 5 == 4 ? 0xFF5C6C : 0xFFFFFF)
        }
        k.who(.stretch, x, y, t, lean: wave(t * 0.7))
        k.who(.meals, 148, middle(154) + 2, t)
        k.who(.water, 212, middle(218) + 2, t, flip: true)
        k.hill(near, [0x8FDD5B, 0x63C653, 0x45B04F, 0x33984A], 3, 0.07)
        k.blades(near, 0xA4E566, t, 90, 21, 4)
        let petals = [0xFFFFFF, 0xFF9EC4, 0xFFD23F, 0xB9A6FF]
        for i in 0..<22 {
            let u = chance(i, 41) * w
            k.flower(u, near(u) + 1 + chance(i, 42) * 3, petals[i % 4], t, 2 + i % 3)
        }
        k.bird(drift(120, 5, t, 10), 22 + wave(t) * 2, t, 0x3E6C93)
        k.bird(drift(128, 5, t, 10), 25 + wave(t + 1) * 2, t + 0.4, 0x3E6C93)
    }

    // MARK: Lake

    private static func mountain(_ s: Int, _ tall: Double, _ wide: Double, _ foot: Double) -> (Double) -> Double {
        { x in
            let place = (x + Double(s)).truncatingRemainder(dividingBy: wide)
            let along = (place + wide).truncatingRemainder(dividingBy: wide) / wide
            let slope = 1 - min(1, abs(along - 0.5) * 2)
            return foot - tall * pow(slope, 0.9) - 2.4 * noise(x / 4, s)
        }
    }

    private static func lake(_ k: PixelArt, _ t: Double) {
        k.sky([0x9FC9F2, 0xB9D6F4, 0xD6E0F5, 0xF3E1EC, 0xFFE3D3, 0xFFEBC9], bottom: 42)
        high(k, t, [0xFFFFFF, 0xFFF9F8, 0xEFEFF8, 0xDCE4F4], 0.85)
        k.halo(214, 33, 34, 0xFFF6D8, 0.85)
        k.disc(214, 33, 6, 0xFFFDF0)
        k.cloud(drift(120, 0.5, t, 40), 14, 48, 2, [0xFFFFFF, 0xFFF6F4, 0xF7E8F0, 0xE6DDF0], 0.9)
        k.cloud(drift(262, 0.4, t, 40), 21, 40, 6, [0xFFFFFF, 0xFFF6F0, 0xFBE6E6, 0xEBDCEA], 0.9)
        k.hill(mountain(4, 21, 122, 42), [0xFFFFFF, 0xD3DDF2, 0xB4C5E8, 0xA3B8E0], 1, 0.03)
        k.hill(mountain(84, 13, 84, 43), [0xC3D9E4, 0x9CC3CF, 0x84B2C2, 0x74A4B8], 2, 0.03)
        for x in stride(from: 0, to: width, by: 3) {
            let tall = 4 + chance(x, 7) * 6 + 3 * noise(Double(x) / 17, 3)
            k.pine(Double(x) + chance(x, 8) * 2, 44, tall, [0x5FA38C, 0x438877, 0x327065], bare: true)
        }
        k.mirror(45, 0x8CC5DE, 0.26, t)
        k.glints(45, 0xFFFFFF, 34, 9, t)
        for y in stride(from: 46, to: height, by: 2) {
            let half = 3 + Double(y - 45) * 0.5
            var i = -half
            while i < half {
                if chance(Int(i), y, Int(t * 3)) < 0.5 { k.set(214 + i, Double(y), 0xFFF8DC, 0.8) }
                i += 1
            }
        }
        let bx = 158 + wave(t * 0.12) * 26, by = 60 + wave(t * 1.3) * 0.8
        k.who(.eyes, bx + 1, by, t)
        k.who(.water, bx + 15, by + 1, t + 1, flip: true)
        for j in 0..<5 {
            for i in j..<(32 - j) {
                k.set(bx - 2 + Double(i), by - 1 + Double(j), j < 1 ? 0xFFB36B : (j < 3 ? 0xE8743F : 0xB9502C))
            }
        }
        for i in 0..<30 { k.set(bx + Double(i), by + 5 + (i % 7 == 0 ? 1 : 0), 0xFFFFFF, 0.55) }
        k.line(bx + 29, by - 8, bx + 35, by + 5, 0x8A5A3A)
        func shore(_ x: Double) -> Double {
            let right = 9 * max(0, (x - 236) / 60)
            let left = 11 * max(0, (34 - x) / 40)
            return 73 - right - left - noise(x / 5, 2)
        }
        k.hill(shore, [0xB9E58C, 0x8CCB76, 0x6AB36B, 0x529C62], 4, 0.06)
        for i in 0..<26 {
            let u = i < 11 ? chance(i, 5) * 34 : 240 + chance(i, 5) * 56
            let tall = 5 + chance(i, 6) * 9
            let sway = wave(t * 1.2 + u * 0.2) * 1.5
            var q = 0.0
            while q < tall {
                k.set(u + sway * q / tall, shore(u) + 2 - q, q > tall - 4 && i % 3 == 0 ? 0x8A5A3A : 0x4C9A5E)
                q += 1
            }
        }
        k.who(.sleep, 262, shore(268) + 2, t)
    }

    // MARK: Clouds

    private static func clouds(_ k: PixelArt, _ t: Double) {
        k.sky([0xA9B8FF, 0xC3BEFF, 0xDDC6FB, 0xF5CDEB, 0xFFD6D6, 0xFFE4C4], bottom: 60)
        high(k, t, [0xFFFFFF, 0xF4EEFF, 0xDFD8FB, 0xC9C4F6], 0.8)
        k.halo(232, 42, 40, 0xFFF3CF, 0.8)
        k.disc(232, 42, 9, 0xFFFBEA)
        let near = [0xFFFFFF, 0xFFF4F6, 0xFFDDE8, 0xF1C3E2, 0xD5ADE0]
        let middle = [0xFFFFFF, 0xFFEFF3, 0xFBD5E6, 0xE3BBE4, 0xC3A4E0]
        for i in 0..<6 {
            k.cloud(drift(Double(i * 62), 0.5, t, 40), 50 + chance(i, 1) * 4, 60, i + 20, [0xFFEFF0, 0xFADCEA, 0xEBC9EC, 0xD9BCEE], 0.85)
        }
        let bx = 222 + wave(t * 0.25) * 5, by = 17 + wave(t * 0.5) * 2.5
        balloon(k, bx, by)
        k.line(bx - 5, by + 10, bx - 4, by + 17, 0x8A5A4A)
        k.line(bx + 5, by + 10, bx + 4, by + 17, 0x8A5A4A)
        k.who(.meals, bx - 6, by + 23, t)
        for j in 0..<5 {
            for i in -6...6 { k.set(bx + Double(i), by + 18 + Double(j), (i + j) & 1 == 1 ? 0xB97A4B : 0x96603A) }
        }
        func ride(_ x: Double, _ y: Double, _ wide: Double, _ seed: Int, _ who: Friend, flip: Bool = false) {
            let v = y + wave(t * 0.8 + Double(seed)) * 1.6
            k.who(who, x - 6, v - wide * 0.2, t + Double(seed), flip: flip)
            k.cloud(x, v + 3, wide, seed, near)
        }
        ride(136 + wave(t * 0.2) * 5, 44, 40, 31, .sleep)
        ride(180 + wave(t * 0.17 + 2) * 5, 32, 38, 47, .water, flip: true)
        ride(268 + wave(t * 0.15) * 5, 50, 40, 36, .eyes)
        for i in 0..<9 { k.cloud(drift(Double(i * 40 + 8), 1.2, t, 34), 66 + chance(i, 4) * 5, 58, i + 60, middle) }
        for i in 0..<9 { k.cloud(drift(Double(i * 41 - 9), 2, t, 34), 78 + chance(i, 8) * 3, 62, i + 80, near) }
        k.bird(drift(90, 4, t, 10), 38 + wave(t), t, 0x7A5FA8)
        k.bird(drift(98, 4, t, 10), 41 + wave(t + 1), t + 0.5, 0x7A5FA8)
    }

    private static func balloon(_ k: PixelArt, _ bx: Double, _ by: Double) {
        for j in -11...11 {
            for i in -10...10 {
                let u = Double(i), v = Double(j)
                let across = u / 10, down = (v + 1) / 10.6
                if (across * across + down * down).squareRoot() > 1 { continue }
                if j > 7, abs(i) > 11 - j + 1 { continue }
                let bulge = max(0.05, 1 - v / 11.5 * (v / 11.5)).squareRoot()
                let angle = asin(min(max(u / (10 * bulge), -1), 1))
                let stripe = Int(((angle / Double.pi + 0.5) * 6).rounded(.down)) % 2
                let color = i > 5 ? (stripe == 0 ? 0xE0475F : 0xE9B33A) : (stripe == 0 ? 0xFF6B7E : 0xFFD45C)
                k.set(bx + u, by + v, color)
            }
        }
    }

    // MARK: Rain

    private static func rain(_ k: PixelArt, _ t: Double) {
        k.sky([0xB7CFD2, 0xC3D9D8, 0xD0E3DC, 0xDDEBDF, 0xE6F0DF], bottom: 54)
        let grey = [0xE3EDEB, 0xD3E1E1, 0xBFD2D5, 0xA9C1C7]
        high(k, t, grey, 0.8)
        for i in 0..<6 {
            k.cloud(drift(Double(i * 63 + 118), 0.7, t, 40), 9 + chance(i, 2) * 9, 44 + chance(i, 9) * 22, i + 5, grey, 0.8)
        }
        func far(_ x: Double) -> Double { 47 - 7 * wave(x / 38 + 0.6) - 3 * noise(x / 13, 2) }
        func middle(_ x: Double) -> Double { 56 - 6 * wave(x / 55 + 2.4) - 2 * noise(x / 9, 5) }
        k.hill(far, [0xBCD8CB, 0xA9CDBD, 0x9CC3B2], 1, 0.02)
        for x in stride(from: 2, to: width, by: 5) where chance(x, 3) < 0.62 {
            k.pine(Double(x), far(Double(x)) + 2, 4 + chance(x, 4) * 5, [0x98C3AE, 0x83B39D, 0x73A48F])
        }
        k.hill(middle, [0x9BD39A, 0x7FC58B, 0x69B47E, 0x589F74], 2, 0.05)
        for i in 0..<6 {
            let x = Double(20 + i * 54) + chance(i, 6) * 18
            if x < 150 || x > 236 { k.tree(x, middle(x) + 2, 4 + chance(i, 7) * 3, [0x7CCB7C, 0x58B06C, 0x409660, 0x307F57]) }
        }
        k.hill({ 63 - 1.6 * noise($0 / 24, 7) }, [0x8FD67C, 0x6CC36C, 0x52AD62, 0x3F975B], 3, 0.07)
        puddle(k, t, 118, 69, 26)
        puddle(k, t, 262, 68, 20)
        puddle(k, t, 38, 70, 18)
        k.who(.water, 178, 66, t)
        k.who(.meals, 193, 67, t + 1, flip: true)
        k.who(.stretch, 216, 67 - abs(wave(t * 2.4)) * 3, t)
        umbrella(k, t)
        for i in 0..<100 {
            let v = 46 + chance(i, 1) * 26
            let y0 = (chance(i, 2) * 90 + t * v).truncatingRemainder(dividingBy: 90) - 8
            let x0 = (chance(i, 3) * 330 - t * v * 0.16 + 3300).truncatingRemainder(dividingBy: 330) - 10
            if y0 > 38, x0 > 170, x0 < 213 { continue }
            k.line(x0, y0, x0 - 0.6, y0 + 3, 0xFFFFFF, 0.62)
        }
    }

    private static func puddle(_ k: PixelArt, _ t: Double, _ x: Int, _ y: Int, _ wide: Int) {
        for j in -2...2 {
            for i in -wide...wide {
                let across = Double(i) / Double(wide), down = Double(j) / 2.4
                if across * across + down * down < 1 { k.set(x + i, y + j, j < 0 ? 0xA7D6DB : 0x8CC5D0) }
            }
        }
        for q in 0..<3 {
            let turn = t * 0.9 + Double(q) / 3 + chance(x, q)
            let p = turn.truncatingRemainder(dividingBy: 1)
            let r = 1 + p * 6
            let u = Double(x) + (chance(q, x, Int(turn)) - 0.5) * Double(wide) * 1.3
            let level = Double(y)
            k.line(u - r, level, u - r * 0.5, level - 1, 0xF2FBFB, 1 - p)
            k.line(u + r * 0.5, level - 1, u + r, level, 0xF2FBFB, 1 - p)
        }
    }

    /// A big leaf over three of them.
    private static func umbrella(_ k: PixelArt, _ t: Double) {
        let sway = (wave(t * 0.9) * 0.6 + 0.5).rounded(.down)
        for i in -23...23 {
            let across = Double(i) / 23.5
            let tall = max(0, 1 - across * across).squareRoot() * 13
            var j = 0.0
            while j < tall {
                let rim = 4 + (1 - Double(abs(i)) / 23) * 9
                if j > tall - rim || j > tall - 3 {
                    let color = i % 8 == 0 ? 0x2F9A57 : (j > tall - 3 ? 0xA6EC82 : (i < 0 ? 0x6BD067 : 0x4CB85C))
                    k.set(191 + Double(i) + sway, 51 - j, color)
                }
                j += 1
            }
        }
        k.line(191, 50, 188, 65, 0x3E9F57)
        k.line(192, 50, 189, 65, 0x2F8A4C)
    }

    // MARK: Forest

    private static func trunks(_ k: PixelArt, _ n: Int, _ seed: Int, _ paint: [Int], _ wide: Double, _ clear: Double) {
        for i in 0..<n {
            let x = Double(i) * w / Double(n) + chance(i, seed) * 14
            let thick = wide * (0.7 + chance(i, seed, 2) * 0.7)
            if x > clear, x < 128 { continue }
            for y in 0..<height {
                let bend = wave(Double(y) / 20 + Double(i)) * 0.8
                var j = 0.0
                while j < thick {
                    k.set(x + j + bend, Double(y), j < thick * 0.3 ? paint[0] : (j > thick * 0.7 ? paint[2] : paint[1]))
                    j += 1
                }
            }
        }
    }

    private static func forest(_ k: PixelArt, _ t: Double) {
        k.sky([0xCDEFB6, 0xD8F4BE, 0xE5F8C8, 0xF1FBD6, 0xF8FCE2], bottom: 62)
        k.halo(120, 18, 70, 0xFFFFEC, 0.8)
        trunks(k, 30, 3, [0xC6E6B0, 0xB7DDA6, 0xA9D39C], 3, 4)
        for i in 0..<26 {
            let x = Double(i * 12) + chance(i, 5) * 8
            if x > 118 { k.puff([PixelArt.Blob(x, 6 + chance(i, 6) * 8, 9 + chance(i, 7) * 4)], bottom: 40, [0xC9EBA9, 0xB3E09B, 0x9DD48F]) }
        }
        trunks(k, 17, 9, [0x8FC58A, 0x78B57C, 0x66A471], 5, 6)
        func near(_ x: Double) -> Double { 66 - 3 * wave(x / 63 + 1) - noise(x / 6, 6) }
        k.hill({ 58 - 3 * wave($0 / 40) - 2 * noise($0 / 10, 4) }, [0xB6E77E, 0x96D974, 0x7ECB6C, 0x69BB66], 2, 0.06)
        trunks(k, 9, 14, [0x6E8F5F, 0x54784F, 0x3F6345], 8, 0)
        for i in 0..<22 {
            let x = Double(i * 14) + chance(i, 25) * 8
            if x > 132 { k.puff([PixelArt.Blob(x, chance(i, 26) * 5 - 1, 8 + chance(i, 27) * 6)], bottom: 30, [0xA5E070, 0x7BCB62, 0x55B159, 0x3B9552]) }
        }
        sunbeams(k, t)
        k.hill(near, [0x8ADA5F, 0x5FC257, 0x43AB52, 0x30934B], 3, 0.08)
        for n in 0..<12 {
            let x = Double(8 + n * 26) + chance(n, 33) * 10
            fern(k, t, x, near(x) + 2, 6 + chance(n, 34) * 4, n & 1 == 1 ? 0x2F9A4E : 0x47B457)
        }
        for (x, s) in [(142, 1), (150, 0), (286, 1)] { mushroom(k, Double(x), near(Double(x)) + 1, s) }
        k.who(.eyes, 174, near(180) + 2, t)
        k.who(.calm, 238, near(244) + 2, t + 2)
        k.who(.meals, 206, near(212) + 3, t + 1)
        butterflies(k, t)
        for i in 0..<30 {
            let x = drift(chance(i, 51) * w, 1.5 + chance(i, 52) * 2, t, 4)
            let y = 10 + chance(i, 53) * 52 + wave(t * 0.7 + Double(i)) * 3
            k.set(x, y, 0xFFFFF0, 0.5 + 0.5 * wave(t * 1.3 + Double(i)))
        }
    }

    private static func sunbeams(_ k: PixelArt, _ t: Double) {
        for q in 0..<5 {
            let n = Double(q)
            let s = 142 + n * 34 + wave(t * 0.15 + n) * 4
            let a = 0.3 + 0.1 * wave(t * 0.4 + n * 1.7)
            for y in 0..<66 {
                let alpha = max(0.05, a * (1 - Double(y) / 90))
                for i in 0..<(9 + q % 3 * 4) {
                    let x = s - Double(y) * 0.62 + Double(i)
                    if PixelArt.weave(Int(x), y) < 0.86 { k.set(x, Double(y), 0xFFFFDD, alpha) }
                }
            }
        }
    }

    private static func fern(_ k: PixelArt, _ t: Double, _ x: Double, _ y: Double, _ r: Double, _ color: Int) {
        for q in -3...3 {
            let side = Double(q), spread = abs(side)
            var i = 0
            while Double(i) < r {
                let n = Double(i), u = n / r
                let px = x + side * n * 0.42 + wave(t + side) * u
                let py = y - n * (1 - spread * 0.16) + u * u * spread * 2.4
                k.set(px, py, color)
                if i & 1 == 1 {
                    k.set(px + 1, py + 1, color)
                    k.set(px - 1, py + 1, color)
                }
                i += 1
            }
        }
    }

    private static func mushroom(_ k: PixelArt, _ x: Double, _ y: Double, _ s: Int) {
        for j in 0..<(3 + s) {
            k.set(x, y - Double(j), 0xFFF6E0)
            k.set(x + 1, y - Double(j), 0xEAD9BE)
        }
        for i in (-3 - s)...(4 + s) {
            for j in 0..<(3 + s) {
                let reach = 4.6 + Double(s) - Double(j) * 1.2
                guard abs(Double(i) - 0.5) < reach else { continue }
                k.set(x + Double(i), y - Double(3 + s + j), (i + j * 2) % 4 == 0 ? 0xFFFFFF : 0xFF5C5C)
            }
        }
    }

    private static func butterflies(_ k: PixelArt, _ t: Double) {
        let wings = [0xFF9A3D, 0x7C9BFF, 0xFF7FB0]
        for i in 0..<3 {
            let n = Double(i)
            let x = drift(90 + n * 74, 3 + n, t, 8)
            let y = 34 + n * 7 + wave(t * 1.4 + n * 2) * 6
            let isOpen = wave(t * 9 + n) > 0
            k.set(x, y, 0x2A2A35)
            k.set(x, y + 1, 0x2A2A35)
            for s in [-1.0, 1.0] {
                k.set(x + s, y - 1, wings[i])
                k.set(x + s, y, wings[i])
                if isOpen {
                    k.set(x + 2 * s, y - 2, wings[i])
                    k.set(x + 2 * s, y - 1, wings[i])
                    k.set(x + 2 * s, y + 1, wings[i])
                }
            }
        }
    }

    // MARK: Night

    private static func night(_ k: PixelArt, _ t: Double) {
        k.sky([0x0F1440, 0x151C54, 0x1D2868, 0x29387E, 0x3B4C94, 0x5566A8], bottom: 50)
        for i in 0..<k.top {
            let glow = abs(wave(t * (0.4 + chance(i, 83)) + Double(i)))
            k.set(chance(i, 81) * w, -1 - chance(i, 82) * Double(k.top), i % 9 == 0 ? 0xFFE9B0 : 0xDDE5FF, 0.35 + 0.65 * glow)
        }
        stars(k, t)
        let shot = t.truncatingRemainder(dividingBy: 9) / 0.8
        if shot < 1 { k.line(140 + shot * 60, 4 + shot * 14, 130 + shot * 60, 1.5 + shot * 14, 0xFFFFFF, 1 - shot) }
        k.halo(222, 14, 28, 0xCFDCFF, 0.42)
        k.disc(222, 14, 7, 0xF6F3DC)
        k.disc(220, 12, 1.4, 0xDDD8BC)
        k.disc(225, 16, 1.8, 0xDDD8BC)
        k.hill({ 42 - 9 * wave($0 / 41 + 2) - 5 * noise($0 / 15, 3) }, [0x5163AE, 0x3F4F98, 0x364488], 1, 0.02)
        k.hill({ 48 - 3 * wave($0 / 33) - 2 * noise($0 / 8, 5) }, [0x2E3C7C, 0x263370, 0x202B62], 2, 0.02)
        for x in stride(from: 1, to: width, by: 4) {
            k.pine(Double(x) + chance(x, 5) * 2, 51, 4 + chance(x, 6) * 7, [0x27356F, 0x1E2A5E, 0x18224F], bare: true)
        }
        k.mirror(52, 0x1C2A6C, 0.32, t)
        k.glints(52, 0x9FB2F0, 22, 7, t)
        for y in stride(from: 53, to: height, by: 2) {
            for i in -4..<5 where chance(i, y, Int(t * 3)) < 0.4 { k.set(262 + i, y, 0xF6F3DC, 0.7) }
        }
        func shore(_ x: Double) -> Double {
            let d = (x - 190) / 70
            let right = 14 * max(0, (x - 236) / 60)
            return 63 - 4 * exp(-(d * d)) + right - noise(x / 6, 6)
        }
        k.hill(shore, [0x3C6B62, 0x2B5552, 0x214546, 0x18363C], 3, 0.06)
        k.halo(190, 58, 40, 0xFF9A4A, 0.5 + 0.06 * wave(t * 9))
        k.tree(20, shore(20) + 2, 9, [0x2F6A5B, 0x235548, 0x1A443D, 0x133634], trunk: 0x2A2330)
        for j in 0..<17 {
            for i in -j...j {
                let color = Double(abs(i)) < Double(j) * 0.28 ? 0xFFD98A : (i < 0 ? 0xE8743F : 0xB9502C)
                k.set(112 + Double(i) * 0.95, Double(46 + j), color)
            }
        }
        k.line(184, 61, 197, 63, 0x7A4A2E)
        k.line(184, 63, 197, 61, 0x96603A)
        k.who(.calm, 184, 62 + (wave(t * 8) > 0.3 ? 0 : 1), t)
        k.who(.water, 156, shore(162) + 2, t + 1)
        k.who(.stretch, 210, shore(216) + 2, t + 2)
        k.who(.sleep, 134, shore(140) + 2, t)
        for i in 0..<9 {
            let q = (t * 0.5 + Double(i) / 9).truncatingRemainder(dividingBy: 1)
            k.set(190 + wave(Double(i * 5) + t * 2) * 4 * q, 50 - q * 24, q < 0.5 ? 0xFFD36B : 0xFF8A4A, 1 - q)
        }
        for i in 0..<16 {
            let n = Double(i)
            let x = chance(i, 61) * 240 + wave(t * 0.6 + n) * 6
            let y = 50 + chance(i, 62) * 18 + cos(t * 0.8 + n * 2) * 3
            k.set(x, y, 0xF4FF9A, max(0, wave(t * 1.4 + n * 2.1)))
        }
    }

    private static func stars(_ k: PixelArt, _ t: Double) {
        // The Milky Way.
        for x in 99..<width {
            for y in 0..<44 {
                let d = (Double(y - 40) + Double(x) * 0.15) / 9
                let haze = exp(-(d * d)) * noise(Double(x) / 11 + Double(y) / 23, 3)
                if haze > 0.32 + PixelArt.weave(x, y) * 0.5 { k.set(x, y, 0x5C6CC4, 0.4) }
            }
        }
        for i in 0..<120 {
            let b = 0.35 + 0.65 * abs(wave(t * (0.4 + chance(i, 4)) + Double(i)))
            let x = chance(i, 1) * w
            let y = pow(chance(i, 2), 1.3) * 44
            if x < 94, y > 5, y < 36 { continue }
            k.set(x, y, i % 9 != 0 ? 0xDDE5FF : 0xFFE9B0, b)
            guard i % 23 == 0 else { continue }
            k.set(x + 1, y, 0xDDE5FF, b * 0.5)
            k.set(x - 1, y, 0xDDE5FF, b * 0.5)
            k.set(x, y + 1, 0xDDE5FF, b * 0.5)
            k.set(x, y - 1, 0xDDE5FF, b * 0.5)
        }
    }
}
