namespace Dayglim.Core;

/// <summary>The sidebar's icons, white squares on a solid tile, fourteen by fourteen. The same as in the Mac app.</summary>
public sealed record PixelIcon(int Tint, string Rows)
{
    // X is white and D a little darker, for depth. Dots show the tile.
    public static readonly PixelIcon
        Today = new(0xFF9500, "......XX......|......XX......|..X........X..|...X.XXXX.X...|....XXXXXX....|...XXXXXXXX...|XX.XXXXXXXX.XX|XX.XXXXXXXD.XX|...XXXXXXXD...|....XXXXDD....|...X.XDDD.X...|..X........X..|......XX......|......XX......"),
        Reminders = new(0x007AFF, "......XX......|.....XXXX.....|....XXXXXX....|...XXXXXXXX...|...XXXXXXXX...|...XXXXXXXX...|...XXXXXXXD...|...XXXXXXXD...|..XXXXXXXXXD..|..XXXXXXXXXD..|.XXXXXXXXXXXX.|.DDDDDDDDDDDD.|.....XXXX.....|......DD......"),
        Schedule = new(0xFF3B30, "...X......X...|...X......X...|.XXXXXXXXXXXX.|.XXXXXXXXXXXX.|.XXXXXXXXXXXX.|.X..........X.|.X.XX.XX.XX.X.|.X.XX.XX.XX.X.|.X..........X.|.X.XX.XX....X.|.X.XX.XX....X.|.X..........X.|.XXXXXXXXXXXX.|.............."),
        Habits = new(0x2FBF55, "..............|..XXXXXXXXXX..|.XXXXXXXXXXXX.|.XXXXXXXXXXXX.|.XXXXXXXX..XX.|.XXXXXXX...XX.|.XX.XXX...XXX.|.XX..X...XXXX.|.XX.....XXXXX.|.XXX...XXXXXX.|.XXXX.XXXXXXX.|.DXXXXXXXXXXD.|..DDDDDDDDDD..|.............."),
        Report = new(0xAF52DE, "..............|.........XXXX.|.........XXXD.|.........XXXD.|.....XXXXXXXD.|.....XXXDXXXD.|.....XXXDXXXD.|.XXXXXXXDXXXD.|.XXXDXXXDXXXD.|.XXXDXXXDXXXD.|.XXXDXXXDXXXD.|.XXXDXXXDXXXD.|.DDDDDDDDDDDD.|.............."),
        Settings = new(0x8E8E93, "......XX......|..X..XXXX..X..|.XXXXXXXXXXXX.|..XXXXXXXXXX..|...XXX..XXX...|..XXX....XXD..|XXXX......XXXX|XXXX......XXDD|..XXX....XXD..|...XXX..XXD...|..XXXXXXXXDD..|.XXXXXXXXXDDD.|..X..XXDD..D..|......DD......");

    public PixelArt Art()
    {
        var art = new PixelArt(14, 14);
        var rows = Rows.Split('|');
        for (var y = 0; y < 14; y++) for (var x = 0; x < 14; x++) if (rows[y][x] is not '.' and var cell) art.Set(x, y, cell == 'D' ? Shade : 0xFFFFFF);
        return art;
    }

    /// <summary>White with a third of the tile in it.</summary>
    int Shade => new[] { 16, 8, 0 }.Sum(bits => (int)Math.Round(255 * 0.68 + (Tint >> bits & 255) * 0.32) << bits);
}
