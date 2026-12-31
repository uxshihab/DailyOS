import SwiftUI

/// The sidebar's icons, white squares on a solid tile, fourteen by fourteen. The same as in the Windows app.
enum PixelIcon: CaseIterable {
    case today, reminders, schedule, habits, report, settings

    /// The tile behind it.
    var tint: Int {
        switch self {
        case .today: 0xFF9500
        case .reminders: 0x007AFF
        case .schedule: 0xFF3B30
        case .habits: 0x2FBF55
        case .report: 0xAF52DE
        case .settings: 0x8E8E93
        }
    }

    /// `X` is white and `D` a little darker, for depth. Dots show the tile.
    var rows: String {
        switch self {
        case .today: "......XX......|......XX......|..X........X..|...X.XXXX.X...|....XXXXXX....|...XXXXXXXX...|XX.XXXXXXXX.XX|XX.XXXXXXXD.XX|...XXXXXXXD...|....XXXXDD....|...X.XDDD.X...|..X........X..|......XX......|......XX......"
        case .reminders: "......XX......|.....XXXX.....|....XXXXXX....|...XXXXXXXX...|...XXXXXXXX...|...XXXXXXXX...|...XXXXXXXD...|...XXXXXXXD...|..XXXXXXXXXD..|..XXXXXXXXXD..|.XXXXXXXXXXXX.|.DDDDDDDDDDDD.|.....XXXX.....|......DD......"
        case .schedule: "...X......X...|...X......X...|.XXXXXXXXXXXX.|.XXXXXXXXXXXX.|.XXXXXXXXXXXX.|.X..........X.|.X.XX.XX.XX.X.|.X.XX.XX.XX.X.|.X..........X.|.X.XX.XX....X.|.X.XX.XX....X.|.X..........X.|.XXXXXXXXXXXX.|.............."
        case .habits: "..............|..XXXXXXXXXX..|.XXXXXXXXXXXX.|.XXXXXXXXXXXX.|.XXXXXXXX..XX.|.XXXXXXX...XX.|.XX.XXX...XXX.|.XX..X...XXXX.|.XX.....XXXXX.|.XXX...XXXXXX.|.XXXX.XXXXXXX.|.DXXXXXXXXXXD.|..DDDDDDDDDD..|.............."
        case .report: "..............|.........XXXX.|.........XXXD.|.........XXXD.|.....XXXXXXXD.|.....XXXDXXXD.|.....XXXDXXXD.|.XXXXXXXDXXXD.|.XXXDXXXDXXXD.|.XXXDXXXDXXXD.|.XXXDXXXDXXXD.|.XXXDXXXDXXXD.|.DDDDDDDDDDDD.|.............."
        case .settings: "......XX......|..X..XXXX..X..|.XXXXXXXXXXXX.|..XXXXXXXXXX..|...XXX..XXX...|..XXX....XXD..|XXXX......XXXX|XXXX......XXDD|..XXX....XXD..|...XXX..XXD...|..XXXXXXXXDD..|.XXXXXXXXXDDD.|..X..XXDD..D..|......DD......"
        }
    }

    var art: PixelArt {
        let art = PixelArt(14, 14)
        for (y, row) in rows.split(separator: "|").enumerated() {
            for (x, cell) in row.enumerated() where cell != "." { art.set(Double(x), Double(y), cell == "D" ? shade : 0xFFFFFF) }
        }
        return art
    }

    /// White with a third of the tile in it.
    private var shade: Int {
        [16, 8, 0].reduce(0) { sum, bits in sum | Int((255 * 0.68 + Double(tint >> bits & 255) * 0.32).rounded()) << bits }
    }
}

/// A pixel icon on its tile. Each of its squares is one point, so they stay sharp.
struct PixelTile: View {
    let icon: PixelIcon
    var size: CGFloat = 22

    var body: some View {
        PixelPicture(image: icon.art.image)
            .frame(width: 14, height: 14)
            .frame(width: size, height: size)
            .background(TileBackground(tint: Color(pixel: icon.tint), size: size))
            .accessibilityHidden(true)
    }
}
