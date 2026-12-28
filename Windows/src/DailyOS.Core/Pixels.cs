namespace DailyOS.Core;

/// <summary>Who brings a reminder. Several kinds of reminder can share one.</summary>
public enum Friend { Water, Eyes, Stretch, Meals, Calm, Sleep, Other }

/// <summary>The friends' shapes, twelve pixels wide.</summary>
public static class Sprites
{
    sealed record Sprite(int Body, int Light, int Shade, string[] Rows);
    static readonly Sprite[] all =
    [
        Make(0x2F86FF, 0x8CC4FF, 0x1660D6, ".....XX.....|.....XX.....|....XXXX....|....LXXX....|...LLXXXX...|...LXXXXX...|..LXXXXXXX..|.LXXXXXXXXX.|.XXEXXXXEXX.|.XXEXXXXEXX.|.XXXXXXXXXX.|.DXXXXXXXXD.|..DDXXXXDD..|....DDDD...."),
        Make(0x17B3C1, 0x7FE3E6, 0x0B8794, "...XXXXXX...|.LLXXXXXXXX.|LXXXWWWWXXXX|XXXWWEEWWXXX|XXXWWEEWWXXX|XXXXWWWWXXXX|DXXXXXXXXXXD|.DDXXXXXXDD.|...DDDDDD...|..DD....DD.."),
        Make(0xFF7F1F, 0xFFB47A, 0xD95B00, "X..........X|XX........XX|.XX.XXXX.XX.|..XXLLXXXX..|...LXXXXX...|...XEXXEX...|...XEXXEX...|...XXXXXX...|...XXXXXX...|...XXXXXX...|...DXXXXD...|...XX..XX...|...DD..DD..."),
        Make(0x35C15A, 0x96E6A9, 0x1E9440, "......DD....|.....D......|..XXX.XXXX..|.LLXXXXXXXX.|.LXXXXXXXXX.|XXXXXXXXXXXX|XXXEXXXXEXXX|XXXEXXXXEXXX|XXXXXXXXXXXX|.XXXXXXXXXD.|.DXXXXXXXDD.|..DDXX.DDD.."),
        Make(0xFF4D7D, 0xFFC04D, 0xD42A5B, ".....X......|....XX......|....XXX..X..|..X.XXXXXX..|..XXXXXXXXX.|.XXXXLLXXXX.|.XXXLLLLXXX.|.XXELLLLEXX.|.XXELLLLEXX.|.DXXLLLLXXD.|..DXXXXXXD..|...DDDDDD..."),
        Make(0x7C70FF, 0xC4BEFF, 0x5247D6, "....XXXX....|..LLXXX.....|.LLXXX......|.LXXXX......|LXXXXX......|XEEXXXX.....|XXXXXXXX...X|XXXXXXXXXXXX|.XXXXXXXXXX.|.DXXXXXXXXX.|..DDXXXXXD..|....DDDD...."),
        Make(0xFFB31A, 0xFFD666, 0xF28A00, ".....XX.....|.X...XX...X.|..X......X..|....LLXX....|..LLXXXXXX..|.LXXXXXXXXX.|XXXEXXXXEXXX|XXXEXXXXEXXX|XXXXXXXXXXXX|DDDDDDDDDDDD"),
    ];
    static Sprite Make(int body, int light, int shade, string rows) => new(body, light, shade, rows.Split('|'));

    public static int Color(Friend friend) => all[(int)friend].Body;
    public static int Height(Friend friend) => all[(int)friend].Rows.Length;
    public static char Cell(Friend friend, int x, int y) => all[(int)friend].Rows[y][x];
    public static int Paint(Friend friend, char cell) => cell switch { 'L' => all[(int)friend].Light, 'D' => all[(int)friend].Shade, 'E' => 0x15161C, 'W' => 0xFFFFFF, _ => all[(int)friend].Body };

    /// <summary>The friend alone on nothing, one pixel per cell.</summary>
    public static PixelArt Icon(Friend friend)
    {
        var art = new PixelArt(12, Height(friend));
        for (var y = 0; y < art.Height; y++) for (var x = 0; x < 12; x++) if (Cell(friend, x, y) is not '.' and var cell) art.Set(x, y, Paint(friend, cell));
        return art;
    }
}

/// <summary>A picture made of square pixels, drawn cell by cell. Rows above 0, if any, are extra sky.</summary>
public sealed class PixelArt(int width, int height, int top = 0)
{
    public int Width => width;
    public int Height => height + top;
    /// <summary>Red, green, blue and alpha, row by row.</summary>
    public byte[] Data { get; } = new byte[width * (height + top) * 4];

    static readonly double[] pattern = [.. new[] { 0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5 }.Select(v => (v + 0.5) / 16)];
    public static double Weave(double x, double y) => pattern[((int)y & 3) * 4 + ((int)x & 3)];

    /// <summary>The same number every time for the same place, from 0 to 1.</summary>
    public static double Chance(int x, int y = 0, int seed = 0)
    {
        unchecked
        {
            var n = (int)((long)x * 374761393 + (long)y * 668265263 + (long)seed * 2147483647);
            n = (n ^ (int)((uint)n >> 13)) * 1274126177;
            return ((uint)(n ^ (int)((uint)n >> 16))) / 4294967296.0;
        }
    }

    public static double Noise(double x, int seed)
    {
        var i = (int)Math.Floor(x);
        var (f, e) = (x - i, (x - i) * (x - i) * (3 - 2 * (x - i)));
        _ = f;
        return Chance(i, 0, seed) * (1 - e) + Chance(i + 1, 0, seed) * e;
    }

    static int Round(double value) => (int)Math.Floor(value + 0.5);
    static byte Level(double value) => (byte)Math.Clamp(Math.Round(value), 0, 255);

    public void Set(double x, double y, int color, double alpha = 1) => Blend(x, y, color >> 16 & 255, color >> 8 & 255, color & 255, alpha);
    void Blend(double px, double py, double r, double g, double b, double alpha)
    {
        int x = Round(px), y = Round(py) + top;
        if (x < 0 || y < 0 || x >= width || y >= height + top) return;
        var i = (y * width + x) * 4;
        if (alpha < 1 && Data[i + 3] == 0) { (Data[i], Data[i + 1], Data[i + 2], Data[i + 3]) = (Level(r), Level(g), Level(b), Level(alpha * 255)); return; } // On nothing.
        if (alpha == 1) (Data[i], Data[i + 1], Data[i + 2]) = (Level(r), Level(g), Level(b));
        else (Data[i], Data[i + 1], Data[i + 2]) = (Level(Data[i] * (1 - alpha) + r * alpha), Level(Data[i + 1] * (1 - alpha) + g * alpha), Level(Data[i + 2] * (1 - alpha) + b * alpha));
        Data[i + 3] = 255;
    }

    public void Block(double x, double y, double w, double h, int color) { for (var j = 0; j < h; j++) for (var i = 0; i < w; i++) Set(x + i, y + j, color); }

    public void Sky(int[] stops, int bottom)
    {
        for (var y = -top; y < height; y++)
            for (var x = 0; x < width; x++)
            {
                if (y < 0 || y >= bottom) { Set(x, y, stops[y < 0 ? 0 : ^1]); continue; }
                var f = (double)y / bottom * (stops.Length - 1);
                var k = (int)Math.Floor(f);
                var e = (f - k - 0.5) * 2.1 + 0.5 + (Noise(x / 26.0, k + 9) - 0.5) * 0.5;
                Set(x, y, stops[Math.Min(stops.Length - 1, k + (e > Weave(x, y) ? 1 : 0))]);
            }
    }

    /// <summary>Round shapes lit from above, sharing one flat bottom.</summary>
    public void Puff(ReadOnlySpan<(double X, double Y, double R)> blobs, double bottom, int[] paint, double alpha = 1)
    {
        double left = 1e9, right = -1e9, high = 1e9;
        foreach (var (x, y, r) in blobs) (left, right, high) = (Math.Min(left, x - r), Math.Max(right, x + r), Math.Min(high, y - r));
        for (var y = Math.Floor(high); y <= bottom; y++)
            for (var x = Math.Floor(left); x <= right; x++)
            {
                double best = -1, light = 0;
                foreach (var (bx, by, r) in blobs)
                {
                    double u = (x - bx) / r, v = (y - by) / r, m = 1 - Math.Sqrt(u * u + v * v);
                    if (m > 0 && m * r > best) (best, light) = (m * r, -u * 0.42 - v * 0.86);
                }
                if (best < 0) continue;
                var shade = Math.Max(0, Math.Min(paint.Length - 0.01, (1 - (light + 1) / 2) * paint.Length + (Weave(x, y) - 0.5) * 0.8 + (bottom - y < 2 ? 1 : 0)));
                Set(x, y, paint[(int)shade], alpha);
            }
    }

    public void Cloud(double x, double bottom, double w, int seed, int[] paint, double alpha = 1)
    {
        var n = Math.Max(3, Round(w / 9));
        var blobs = new (double, double, double)[n];
        for (var i = 0; i < n; i++)
        {
            double u = (i + 0.5) / n, r = w * (0.11 + 0.13 * Math.Sin(u * Math.PI)) * (0.75 + Chance(i, seed) * 0.5);
            blobs[i] = (x + (u - 0.5) * w * 0.86, bottom - r * 0.55 - Math.Sin(u * Math.PI) * w * 0.07 * Chance(i, seed + 3), r);
        }
        Puff(blobs, bottom, paint, alpha);
    }

    public void Hill(Func<double, double> edge, int[] paint, int seed = 1, double tufts = 0.05)
    {
        for (var x = 0; x < width; x++)
        {
            var start = Round(edge(x));
            for (var y = Math.Max(0, start); y < height; y++)
            {
                var k = y - start;
                var deep = paint.Length > 3 ? paint[3] : paint[2];
                var color = k < 1 ? paint[0] : k < 3 + Weave(x, y) * 3 ? paint[1] : k < 11 + Weave(x, y) * 7 ? paint[2] : deep;
                var chance = Chance(x, y, seed);
                if (k > 1 && chance < tufts) color = paint[1]; else if (k > 1 && chance > 1 - tufts) color = deep;
                Set(x, y, color);
            }
        }
    }

    public void Blades(Func<double, double> edge, int color, double t, int count, int seed, double tall = 3)
    {
        for (var i = 0; i < count; i++)
        {
            double x = Chance(i, seed) * width, y = edge(x) + Chance(i, seed, 5) * 5, sway = Math.Sin(t * 1.6 + x * 0.06) * 1.3, h = 1 + Chance(i, seed, 2) * tall;
            for (var k = 0; k < h; k++) Set(x + sway * k / tall, y - k, color);
        }
    }

    public void Flower(double x, double y, int color, double t, int stem)
    {
        var sway = Math.Sin(t * 1.6 + x * 0.06) * 0.8;
        for (var k = 0; k < stem; k++) Set(x + sway * k / stem, y - k, 0x2E8B4A);
        (x, y) = (x + sway, y - stem);
        Set(x, y - 1, color); Set(x - 1, y, color); Set(x + 1, y, color); Set(x, y + 1, color);
        Set(x, y, 0xFFE27A);
    }

    public void Pine(double x, double y, double h, int[] paint, bool bare = false)
    {
        if (bare) y += 2; else { Set(x, y, 0x4A3728); Set(x, y - 1, 0x4A3728); }
        for (var k = 0; k < h; k++)
        {
            var w = k % 4 * 0.55 + k * 0.3;
            for (var i = -Round(w); i <= w; i++) Set(x + i, y - 1 - h + k, i < -w * 0.25 ? paint[0] : i > w * 0.45 ? paint[2] : paint[1]);
        }
    }

    public void Tree(double x, double y, double r, int[] paint, int trunk = 0x6B4A34)
    {
        for (var k = 0; k < r * 1.1; k++) for (var i = 0; i < Math.Max(1, r / 5); i++) Set(x + i, y - k, trunk);
        Puff([(x, y - r * 1.7, r), (x - r * 0.75, y - r * 1.25, r * 0.72), (x + r * 0.8, y - r * 1.2, r * 0.7), (x + r * 0.2, y - r * 2.2, r * 0.6)], y - r * 0.6, paint);
    }

    /// <summary>A friend standing at y. They blink now and then.</summary>
    public void Who(Friend who, double px, double py, double t = 0, bool flip = false, double lean = 0)
    {
        // Friends blink at different moments: by the length of their first names, as in the design.
        var name = who switch { Friend.Eyes => 3, Friend.Stretch => 7, Friend.Meals or Friend.Calm => 5, Friend.Other => 3, _ => 4 };
        var rows = Sprites.Height(who);
        var shut = (t + name * 0.7 + px * 0.01) % 4.1 < 0.16;
        int x = Round(px), y = Round(py) - rows;
        for (var j = 0; j < rows; j++)
            for (var i = 0; i < 12; i++)
            {
                var cell = Sprites.Cell(who, flip ? 11 - i : i, j);
                if (cell == '.') continue;
                var color = Sprites.Paint(who, cell);
                if (cell == 'E' && shut && who != Friend.Sleep) color = who == Friend.Eyes ? 0xFFFFFF : j + 1 < rows && Sprites.Cell(who, flip ? 11 - i : i, j + 1) == 'E' ? Sprites.Color(who) : 0x15161C;
                Set(x + i + (j < 4 ? Round(lean) : 0), y + j, color);
            }
    }

    public void Line(double x0, double y0, double x1, double y1, int color, double sag = 0, double alpha = 1)
    {
        var n = Math.Ceiling(Math.Sqrt((x1 - x0) * (x1 - x0) + (y1 - y0) * (y1 - y0)));
        for (var i = 0; i <= n; i++) { var u = i / n; Set(x0 + (x1 - x0) * u, y0 + (y1 - y0) * u + Math.Sin(u * Math.PI) * sag, color, alpha); }
    }

    public void Disc(double x, double y, double r, int color)
    { for (var j = -Math.Ceiling(r); j <= r; j++) for (var i = -Math.Ceiling(r); i <= r; i++) if (i * i + j * j <= r * r + r * 0.3) Set(x + i, y + j, color); }

    public void Halo(double x, double y, int r, int color, double strength)
    {
        for (var j = -r; j <= r; j++)
            for (var i = -r; i <= r; i++)
                if (1 - Math.Sqrt(i * i + j * j) / r is > 0 and var m) Set(x + i, y + j, color, Math.Floor((m * m * strength + (Weave(x + i, y + j) - 0.5) * 0.05) * 12 + 0.5) / 12);
    }

    /// <summary>Water from y down: what's above it, upside down and rippling.</summary>
    public void Mirror(int y0, int tint, double strength, double t)
    {
        var source = (byte[])Data.Clone();
        for (var y = y0; y < height; y++)
        {
            var k = y - y0;
            int from = Math.Max(0, y0 - 1 - Round(k * 1.15)), offset = Round(Math.Sin(y * 1.7 + t * 1.8) * (0.35 + k * 0.05));
            for (var x = 0; x < width; x++)
            {
                var q = ((from + top) * width + Math.Clamp(x + offset, 0, width - 1)) * 4;
                Blend(x, y, source[q], source[q + 1], source[q + 2], 1);
                Set(x, y, tint, strength + k * 0.006);
            }
        }
    }

    public void Glints(int y0, int color, int count, int seed, double t)
    {
        for (var i = 0; i < count; i++)
        {
            var p = (t * 0.35 + Chance(i, seed, 1)) % 1;
            if (p > 0.62) continue;
            double y = y0 + 1 + Math.Pow(Chance(i, seed), 0.8) * (height - y0 - 2), w = 2 + (y - y0) * 0.28 * (0.5 + Chance(i, seed, 2)), x = Chance(i, seed, 3) * width + p * 3;
            for (var k = 0; k < w; k++) Set(x + k, y, color, 0.75);
        }
    }

    public void Bird(double x, double y, double t, int color)
    {
        var u = Math.Sin(t * 5 + x) > 0 ? -1 : 1;
        Set(x, y, color); Set(x - 1, y + u * 0.6 - 0.4, color); Set(x + 1, y + u * 0.6 - 0.4, color); Set(x - 2, y + u, color); Set(x + 2, y + u, color);
    }
}
