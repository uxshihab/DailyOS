using static Dayglim.Core.PixelArt;

namespace Dayglim.Core;

/// <summary>The view at the top of Today. Each belongs to a part of the day; rain comes now and then.</summary>
public enum DayView { Lake, Kite, Forest, Clouds, Night, Rain }

public static class Views
{
    public const int Width = 296, Height = 72;

    /// <summary>One day in six is a rainy one, the same all day.</summary>
    public static DayView At(DateTimeOffset now)
    {
        var local = Cal.Local(now);
        var hour = local.Hour;
        if (hour is >= 20 or < 5) return DayView.Night;
        if (hour >= 10 && Chance(local.DayOfYear, local.Year) < 1 / 6.0) return DayView.Rain;
        return hour switch { < 10 => DayView.Lake, < 14 => DayView.Kite, < 17 => DayView.Forest, _ => DayView.Clouds };
    }

    /// <summary>Text over the view, readable on the part it sits on.</summary>
    public static int Ink(this DayView view) => view switch
    { DayView.Kite => 0x10203A, DayView.Lake => 0x16294A, DayView.Clouds => 0x2B1F52, DayView.Rain => 0x14302F, DayView.Forest => 0x12352A, _ => 0xFFFFFF };

    /// <summary>The view, `t` seconds in. `sky` adds rows of open sky above it, for a whole screen.</summary>
    public static PixelArt Draw(DayView view, double t, int sky = 0)
    {
        var art = new PixelArt(Width, Height, sky);
        switch (view)
        {
            case DayView.Kite: Kite(art, t, sky); break;
            case DayView.Lake: Lake(art, t, sky); break;
            case DayView.Clouds: Clouds(art, t, sky); break;
            case DayView.Rain: Rain(art, t, sky); break;
            case DayView.Forest: Forest(art, t); break;
            default: Night(art, t, sky); break;
        }
        return art;
    }

    static double Drift(double x, double speed, double t, double margin) => ((x + speed * t + margin) % (Width + 2 * margin) + Width + 2 * margin) % (Width + 2 * margin) - margin;
    static readonly int[] white = [0xFFFFFF, 0xFFFFFF, 0xEAF5FF, 0xCFE6FA, 0xB4D3F0];
    /// <summary>Clouds for the open sky above a view.</summary>
    static void High(PixelArt k, double t, int sky, int[] paint, double alpha)
    { for (var i = 0; i * 17 + 12 < sky; i++) k.Cloud(Drift(Chance(i, 71) * Width, 0.5 + Chance(i, 72) * 0.6, t, 40), -8 - i * 17, 30 + Chance(i, 73) * 34, i + 40, paint, alpha); }

    static void Kite(PixelArt k, double t, int sky)
    {
        k.Sky([0x5DB7F5, 0x76C5F8, 0x94D4FA, 0xB5E3FB, 0xD6F1FB, 0xEEFAF6], 58);
        High(k, t, sky, white, 1);
        k.Cloud(Drift(262, 1.1, t, 40), 30, 62, 3, white); k.Cloud(Drift(146, 0.8, t, 40), 19, 36, 8, white); k.Cloud(Drift(12, 0.6, t, 40), 45, 46, 5, [0xFFFFFF, 0xF6FCFF, 0xE4F4FC, 0xD4ECFA], 0.9);
        double Far(double x) => 54 - 5 * Math.Sin(x / 47 + 1) - 3 * Noise(x / 19, 4);
        double Middle(double x) => 60 - 7 * Math.Sin(x / 71 - 0.9) - 1.6 * Noise(x / 9, 6);
        double Near(double x) => 69 - 5 * Math.Sin(x / 90 + 2.2) - Noise(x / 7, 8);
        k.Hill(Far, [0xBFE8C8, 0xA6DDB8, 0x93D2AC], 1, 0.02);
        for (var i = 0; i < 16; i++) { var at = 6 + i * 19 + Chance(i, 2) * 9; k.Tree(at, Far(at) + 1, 2 + Chance(i, 3) * 1.6, [0x8FD0A0, 0x76C08E, 0x62AF80], 0x7FA58C); }
        k.Hill(Middle, [0xC5F07A, 0x9FE063, 0x7DD157, 0x62C250], 2, 0.05);
        k.Tree(268, Middle(268) + 2, 7, [0x7EDB62, 0x52BF55, 0x35A34E, 0x23864A]);
        k.Blades(Middle, 0xB5EC72, t, 60, 11, 2);
        double x = 182, y = Middle(188) + 1, kx = 223 + Math.Sin(t * 0.7) * 5, ky = 12 + Math.Sin(t * 1.1) * 2.5;
        k.Line(x + 11, y - 12, kx, ky + 5, 0xFFFFFF, 7, 0.9);
        for (var j = -6; j <= 7; j++) { var w = j < 0 ? 6 + j : (7 - j) * 0.8; for (var i = -(int)Math.Floor(w + 0.5); i <= w; i++) k.Set(kx + i + j * 0.25, ky + j, i < 0 == j < 0 ? 0xFF5C6C : 0xFFD23F); }
        for (var i = 0; i < 15; i++) k.Set(kx - 2 - i * 1.1, ky + 8 + i * 0.7 + Math.Sin(i * 0.8 - t * 4) * 1.6, i % 5 == 4 ? 0xFF5C6C : 0xFFFFFF);
        k.Who(Friend.Stretch, x, y, t, lean: Math.Sin(t * 0.7));
        k.Who(Friend.Meals, 148, Middle(154) + 2, t); k.Who(Friend.Water, 212, Middle(218) + 2, t, flip: true);
        k.Hill(Near, [0x8FDD5B, 0x63C653, 0x45B04F, 0x33984A], 3, 0.07);
        k.Blades(Near, 0xA4E566, t, 90, 21, 4);
        int[] petals = [0xFFFFFF, 0xFF9EC4, 0xFFD23F, 0xB9A6FF];
        for (var i = 0; i < 22; i++) { var u = Chance(i, 41) * Width; k.Flower(u, Near(u) + 1 + Chance(i, 42) * 3, petals[i % 4], t, 2 + i % 3); }
        k.Bird(Drift(120, 5, t, 10), 22 + Math.Sin(t) * 2, t, 0x3E6C93); k.Bird(Drift(128, 5, t, 10), 25 + Math.Sin(t + 1) * 2, t + 0.4, 0x3E6C93);
    }

    static void Lake(PixelArt k, double t, int sky)
    {
        k.Sky([0x9FC9F2, 0xB9D6F4, 0xD6E0F5, 0xF3E1EC, 0xFFE3D3, 0xFFEBC9], 42);
        High(k, t, sky, [0xFFFFFF, 0xFFF9F8, 0xEFEFF8, 0xDCE4F4], 0.85);
        k.Halo(214, 33, 34, 0xFFF6D8, 0.85); k.Disc(214, 33, 6, 0xFFFDF0);
        k.Cloud(Drift(120, 0.5, t, 40), 14, 48, 2, [0xFFFFFF, 0xFFF6F4, 0xF7E8F0, 0xE6DDF0], 0.9); k.Cloud(Drift(262, 0.4, t, 40), 21, 40, 6, [0xFFFFFF, 0xFFF6F0, 0xFBE6E6, 0xEBDCEA], 0.9);
        static Func<double, double> Mountain(int s, double h, double w, double foot) => x => foot - h * Math.Pow(1 - Math.Min(1, Math.Abs(((x + s) % w + w) % w / w - 0.5) * 2), 0.9) - 2.4 * Noise(x / 4, s);
        k.Hill(Mountain(4, 21, 122, 42), [0xFFFFFF, 0xD3DDF2, 0xB4C5E8, 0xA3B8E0], 1, 0.03); k.Hill(Mountain(84, 13, 84, 43), [0xC3D9E4, 0x9CC3CF, 0x84B2C2, 0x74A4B8], 2, 0.03);
        for (var x = 0; x < Width; x += 3) k.Pine(x + Chance(x, 8) * 2, 44, 4 + Chance(x, 7) * 6 + 3 * Noise(x / 17.0, 3), [0x5FA38C, 0x438877, 0x327065], bare: true);
        k.Mirror(45, 0x8CC5DE, 0.26, t);
        k.Glints(45, 0xFFFFFF, 34, 9, t);
        for (var y = 46; y < Height; y += 2) { var w = 3 + (y - 45) * 0.5; for (var i = -w; i < w; i++) if (Chance((int)i, y, (int)(t * 3)) < 0.5) k.Set(214 + i, y, 0xFFF8DC, 0.8); }
        double bx = 158 + Math.Sin(t * 0.12) * 26, by = 60 + Math.Sin(t * 1.3) * 0.8;
        k.Who(Friend.Eyes, bx + 1, by, t); k.Who(Friend.Water, bx + 15, by + 1, t + 1, flip: true);
        for (var j = 0; j < 5; j++) for (var i = j; i < 32 - j; i++) k.Set(bx - 2 + i, by - 1 + j, j < 1 ? 0xFFB36B : j < 3 ? 0xE8743F : 0xB9502C);
        for (var i = 0; i < 30; i++) k.Set(bx + i, by + 5 + (i % 7 == 0 ? 1 : 0), 0xFFFFFF, 0.55);
        k.Line(bx + 29, by - 8, bx + 35, by + 5, 0x8A5A3A);
        double Shore(double x) => 73 - 9 * Math.Max(0, (x - 236) / 60) - 11 * Math.Max(0, (34 - x) / 40) - Noise(x / 5, 2);
        k.Hill(Shore, [0xB9E58C, 0x8CCB76, 0x6AB36B, 0x529C62], 4, 0.06);
        for (var i = 0; i < 26; i++)
        {
            double u = i < 11 ? Chance(i, 5) * 34 : 240 + Chance(i, 5) * 56, h = 5 + Chance(i, 6) * 9, sway = Math.Sin(t * 1.2 + u * 0.2) * 1.5;
            for (var q = 0; q < h; q++) k.Set(u + sway * q / h, Shore(u) + 2 - q, q > h - 4 && i % 3 == 0 ? 0x8A5A3A : 0x4C9A5E);
        }
        k.Who(Friend.Sleep, 262, Shore(268) + 2, t);
    }

    static void Clouds(PixelArt k, double t, int sky)
    {
        k.Sky([0xA9B8FF, 0xC3BEFF, 0xDDC6FB, 0xF5CDEB, 0xFFD6D6, 0xFFE4C4], 60);
        High(k, t, sky, [0xFFFFFF, 0xF4EEFF, 0xDFD8FB, 0xC9C4F6], 0.8);
        k.Halo(232, 42, 40, 0xFFF3CF, 0.8); k.Disc(232, 42, 9, 0xFFFBEA);
        int[] near = [0xFFFFFF, 0xFFF4F6, 0xFFDDE8, 0xF1C3E2, 0xD5ADE0], middle = [0xFFFFFF, 0xFFEFF3, 0xFBD5E6, 0xE3BBE4, 0xC3A4E0];
        for (var i = 0; i < 6; i++) k.Cloud(Drift(i * 62, 0.5, t, 40), 50 + Chance(i, 1) * 4, 60, i + 20, [0xFFEFF0, 0xFADCEA, 0xEBC9EC, 0xD9BCEE], 0.85);
        double bx = 222 + Math.Sin(t * 0.25) * 5, by = 17 + Math.Sin(t * 0.5) * 2.5;
        for (var j = -11; j <= 11; j++)
            for (var i = -10; i <= 10; i++)
            {
                if (Math.Sqrt(i / 10.0 * (i / 10.0) + (j + 1) / 10.6 * ((j + 1) / 10.6)) > 1 || j > 7 && Math.Abs(i) > 11 - j + 1) continue;
                var stripe = (int)Math.Floor((Math.Asin(Math.Clamp(i / (10 * Math.Sqrt(Math.Max(0.05, 1 - j / 11.5 * (j / 11.5)))), -1, 1)) / Math.PI + 0.5) * 6) % 2;
                k.Set(bx + i, by + j, i > 5 ? stripe == 0 ? 0xE0475F : 0xE9B33A : stripe == 0 ? 0xFF6B7E : 0xFFD45C);
            }
        k.Line(bx - 5, by + 10, bx - 4, by + 17, 0x8A5A4A); k.Line(bx + 5, by + 10, bx + 4, by + 17, 0x8A5A4A);
        k.Who(Friend.Meals, bx - 6, by + 23, t);
        for (var j = 0; j < 5; j++) for (var i = -6; i <= 6; i++) k.Set(bx + i, by + 18 + j, ((i + j) & 1) == 1 ? 0xB97A4B : 0x96603A);
        void Ride(double x, double y, double w, int seed, Friend who, bool flip = false) { var v = y + Math.Sin(t * 0.8 + seed) * 1.6; k.Who(who, x - 6, v - w * 0.2, t + seed, flip); k.Cloud(x, v + 3, w, seed, near); }
        Ride(136 + Math.Sin(t * 0.2) * 5, 44, 40, 31, Friend.Sleep); Ride(180 + Math.Sin(t * 0.17 + 2) * 5, 32, 38, 47, Friend.Water, true); Ride(268 + Math.Sin(t * 0.15) * 5, 50, 40, 36, Friend.Eyes);
        for (var i = 0; i < 9; i++) k.Cloud(Drift(i * 40 + 8, 1.2, t, 34), 66 + Chance(i, 4) * 5, 58, i + 60, middle);
        for (var i = 0; i < 9; i++) k.Cloud(Drift(i * 41 - 9, 2, t, 34), 78 + Chance(i, 8) * 3, 62, i + 80, near);
        k.Bird(Drift(90, 4, t, 10), 38 + Math.Sin(t), t, 0x7A5FA8); k.Bird(Drift(98, 4, t, 10), 41 + Math.Sin(t + 1), t + 0.5, 0x7A5FA8);
    }

    static void Rain(PixelArt k, double t, int sky)
    {
        k.Sky([0xB7CFD2, 0xC3D9D8, 0xD0E3DC, 0xDDEBDF, 0xE6F0DF], 54);
        int[] grey = [0xE3EDEB, 0xD3E1E1, 0xBFD2D5, 0xA9C1C7];
        High(k, t, sky, grey, 0.8);
        for (var i = 0; i < 6; i++) k.Cloud(Drift(i * 63 + 118, 0.7, t, 40), 9 + Chance(i, 2) * 9, 44 + Chance(i, 9) * 22, i + 5, grey, 0.8);
        double Far(double x) => 47 - 7 * Math.Sin(x / 38 + 0.6) - 3 * Noise(x / 13, 2);
        double Middle(double x) => 56 - 6 * Math.Sin(x / 55 + 2.4) - 2 * Noise(x / 9, 5);
        k.Hill(Far, [0xBCD8CB, 0xA9CDBD, 0x9CC3B2], 1, 0.02);
        for (var x = 2; x < Width; x += 5) if (Chance(x, 3) < 0.62) k.Pine(x, Far(x) + 2, 4 + Chance(x, 4) * 5, [0x98C3AE, 0x83B39D, 0x73A48F]);
        k.Hill(Middle, [0x9BD39A, 0x7FC58B, 0x69B47E, 0x589F74], 2, 0.05);
        for (var i = 0; i < 6; i++) { var x = 20 + i * 54 + Chance(i, 6) * 18; if (x is < 150 or > 236) k.Tree(x, Middle(x) + 2, 4 + Chance(i, 7) * 3, [0x7CCB7C, 0x58B06C, 0x409660, 0x307F57]); }
        k.Hill(x => 63 - 1.6 * Noise(x / 24, 7), [0x8FD67C, 0x6CC36C, 0x52AD62, 0x3F975B], 3, 0.07);
        foreach (var (x, y, w) in new[] { (118, 69, 26), (262, 68, 20), (38, 70, 18) })
        {
            for (var j = -2; j <= 2; j++) for (var i = -w; i <= w; i++) if ((double)i / w * ((double)i / w) + j / 2.4 * (j / 2.4) < 1) k.Set(x + i, y + j, j < 0 ? 0xA7D6DB : 0x8CC5D0);
            for (var q = 0; q < 3; q++)
            {
                var turn = t * 0.9 + q / 3.0 + Chance(x, q);
                double p = turn % 1, r = 1 + p * 6, u = x + (Chance(q, x, (int)turn) - 0.5) * w * 1.3;
                k.Line(u - r, y, u - r * 0.5, y - 1, 0xF2FBFB, 0, 1 - p); k.Line(u + r * 0.5, y - 1, u + r, y, 0xF2FBFB, 0, 1 - p);
            }
        }
        k.Who(Friend.Water, 178, 66, t); k.Who(Friend.Meals, 193, 67, t + 1, flip: true); k.Who(Friend.Stretch, 216, 67 - Math.Abs(Math.Sin(t * 2.4)) * 3, t);
        for (var i = -23; i <= 23; i++)
        {
            double h = Math.Sqrt(Math.Max(0, 1 - i / 23.5 * (i / 23.5))) * 13, sway = Math.Floor(Math.Sin(t * 0.9) * 0.6 + 0.5);
            for (var j = 0; j < h; j++) if (j > h - 4 - (1 - Math.Abs(i) / 23.0) * 9 || j > h - 3) k.Set(191 + i + sway, 51 - j, Math.Abs(i % 8) < 1 ? 0x2F9A57 : j > h - 3 ? 0xA6EC82 : i < 0 ? 0x6BD067 : 0x4CB85C);
        }
        k.Line(191, 50, 188, 65, 0x3E9F57); k.Line(192, 50, 189, 65, 0x2F8A4C);
        for (var i = 0; i < 100; i++)
        {
            double v = 46 + Chance(i, 1) * 26, y0 = (Chance(i, 2) * 90 + t * v) % 90 - 8, x0 = (Chance(i, 3) * 330 - t * v * 0.16 + 3300) % 330 - 10;
            if (y0 > 38 && x0 > 170 && x0 < 213) continue;
            k.Line(x0, y0, x0 - 0.6, y0 + 3, 0xFFFFFF, 0, 0.62);
        }
    }

    static void Forest(PixelArt k, double t)
    {
        k.Sky([0xCDEFB6, 0xD8F4BE, 0xE5F8C8, 0xF1FBD6, 0xF8FCE2], 62);
        k.Halo(120, 18, 70, 0xFFFFEC, 0.8);
        void Trunks(int n, int seed, int[] paint, double wide, double clear)
        {
            for (var i = 0; i < n; i++)
            {
                double x = i * (double)Width / n + Chance(i, seed) * 14, w = wide * (0.7 + Chance(i, seed, 2) * 0.7);
                if (x > clear && x < 128) continue;
                for (var y = 0; y < Height; y++) for (var j = 0; j < w; j++) k.Set(x + j + Math.Sin(y / 20.0 + i) * 0.8, y, j < w * 0.3 ? paint[0] : j > w * 0.7 ? paint[2] : paint[1]);
            }
        }
        Trunks(30, 3, [0xC6E6B0, 0xB7DDA6, 0xA9D39C], 3, 4);
        for (var i = 0; i < 26; i++) { var x = i * 12 + Chance(i, 5) * 8; if (x > 118) k.Puff([(x, 6 + Chance(i, 6) * 8, 9 + Chance(i, 7) * 4)], 40, [0xC9EBA9, 0xB3E09B, 0x9DD48F]); }
        Trunks(17, 9, [0x8FC58A, 0x78B57C, 0x66A471], 5, 6);
        double Near(double x) => 66 - 3 * Math.Sin(x / 63 + 1) - Noise(x / 6, 6);
        k.Hill(x => 58 - 3 * Math.Sin(x / 40) - 2 * Noise(x / 10, 4), [0xB6E77E, 0x96D974, 0x7ECB6C, 0x69BB66], 2, 0.06);
        Trunks(9, 14, [0x6E8F5F, 0x54784F, 0x3F6345], 8, 0);
        for (var i = 0; i < 22; i++) { var x = i * 14 + Chance(i, 25) * 8; if (x > 132) k.Puff([(x, Chance(i, 26) * 5 - 1, 8 + Chance(i, 27) * 6)], 30, [0xA5E070, 0x7BCB62, 0x55B159, 0x3B9552]); }
        for (var q = 0; q < 5; q++)
        {
            double s = 142 + q * 34 + Math.Sin(t * 0.15 + q) * 4, a = 0.3 + 0.1 * Math.Sin(t * 0.4 + q * 1.7);
            for (var y = 0; y < 66; y++) for (var i = 0; i < 9 + q % 3 * 4; i++) { var x = s - y * 0.62 + i; if (Weave((int)x, y) < 0.86) k.Set(x, y, 0xFFFFDD, Math.Max(0.05, a * (1 - y / 90.0))); }
        }
        k.Hill(Near, [0x8ADA5F, 0x5FC257, 0x43AB52, 0x30934B], 3, 0.08);
        for (var n = 0; n < 12; n++)
        {
            double x = 8 + n * 26 + Chance(n, 33) * 10, y = Near(x) + 2, r = 6 + Chance(n, 34) * 4;
            var color = (n & 1) == 1 ? 0x2F9A4E : 0x47B457;
            for (var q = -3; q <= 3; q++)
                for (var i = 0; i < r; i++)
                {
                    double u = i / r, px = x + q * i * 0.42 + Math.Sin(t + q) * u, py = y - i * (1 - Math.Abs(q) * 0.16) + u * u * Math.Abs(q) * 2.4;
                    k.Set(px, py, color);
                    if ((i & 1) == 1) { k.Set(px + 1, py + 1, color); k.Set(px - 1, py + 1, color); }
                }
        }
        foreach (var (x, s) in new[] { (142, 1), (150, 0), (286, 1) })
        {
            var y = Near(x) + 1;
            for (var j = 0; j < 3 + s; j++) { k.Set(x, y - j, 0xFFF6E0); k.Set(x + 1, y - j, 0xEAD9BE); }
            for (var i = -3 - s; i <= 4 + s; i++) for (var j = 0; j < 3 + s; j++) if (Math.Abs(i - 0.5) < 4.6 + s - j * 1.2) k.Set(x + i, y - 3 - s - j, (i + j * 2) % 4 == 0 ? 0xFFFFFF : 0xFF5C5C);
        }
        k.Who(Friend.Eyes, 174, Near(180) + 2, t); k.Who(Friend.Calm, 238, Near(244) + 2, t + 2); k.Who(Friend.Meals, 206, Near(212) + 3, t + 1);
        int[] wings = [0xFF9A3D, 0x7C9BFF, 0xFF7FB0];
        for (var i = 0; i < 3; i++)
        {
            double x = Drift(90 + i * 74, 3 + i, t, 8), y = 34 + i * 7 + Math.Sin(t * 1.4 + i * 2) * 6;
            var open = Math.Sin(t * 9 + i) > 0;
            k.Set(x, y, 0x2A2A35); k.Set(x, y + 1, 0x2A2A35);
            foreach (var s in new[] { -1, 1 })
            {
                k.Set(x + s, y - 1, wings[i]); k.Set(x + s, y, wings[i]);
                if (open) { k.Set(x + 2 * s, y - 2, wings[i]); k.Set(x + 2 * s, y - 1, wings[i]); k.Set(x + 2 * s, y + 1, wings[i]); }
            }
        }
        for (var i = 0; i < 30; i++) k.Set(Drift(Chance(i, 51) * Width, 1.5 + Chance(i, 52) * 2, t, 4), 10 + Chance(i, 53) * 52 + Math.Sin(t * 0.7 + i) * 3, 0xFFFFF0, 0.5 + 0.5 * Math.Sin(t * 1.3 + i));
    }

    static void Night(PixelArt k, double t, int sky)
    {
        k.Sky([0x0F1440, 0x151C54, 0x1D2868, 0x29387E, 0x3B4C94, 0x5566A8], 50);
        for (var i = 0; i < sky; i++) k.Set(Chance(i, 81) * Width, -1 - Chance(i, 82) * sky, i % 9 == 0 ? 0xFFE9B0 : 0xDDE5FF, 0.35 + 0.65 * Math.Abs(Math.Sin(t * (0.4 + Chance(i, 83)) + i)));
        for (var x = 98; x < Width; x++) for (var y = 0; y < 44; y++) { var d = (y - 40 + x * 0.15) / 9; if (x > 98 && Math.Exp(-(d * d)) * Noise(x / 11.0 + y / 23.0, 3) > 0.32 + Weave(x, y) * 0.5) k.Set(x, y, 0x5C6CC4, 0.4); }
        for (var i = 0; i < 120; i++)
        {
            double b = 0.35 + 0.65 * Math.Abs(Math.Sin(t * (0.4 + Chance(i, 4)) + i)), x = Chance(i, 1) * Width, y = Math.Pow(Chance(i, 2), 1.3) * 44;
            if (x < 94 && y > 5 && y < 36) continue;
            k.Set(x, y, i % 9 != 0 ? 0xDDE5FF : 0xFFE9B0, b);
            if (i % 23 == 0) { k.Set(x + 1, y, 0xDDE5FF, b * 0.5); k.Set(x - 1, y, 0xDDE5FF, b * 0.5); k.Set(x, y + 1, 0xDDE5FF, b * 0.5); k.Set(x, y - 1, 0xDDE5FF, b * 0.5); }
        }
        if (t % 9 / 0.8 is < 1 and var shot) k.Line(140 + shot * 60, 4 + shot * 14, 130 + shot * 60, 1.5 + shot * 14, 0xFFFFFF, 0, 1 - shot);
        k.Halo(222, 14, 28, 0xCFDCFF, 0.42); k.Disc(222, 14, 7, 0xF6F3DC); k.Disc(220, 12, 1.4, 0xDDD8BC); k.Disc(225, 16, 1.8, 0xDDD8BC);
        k.Hill(x => 42 - 9 * Math.Sin(x / 41 + 2) - 5 * Noise(x / 15, 3), [0x5163AE, 0x3F4F98, 0x364488], 1, 0.02);
        k.Hill(x => 48 - 3 * Math.Sin(x / 33) - 2 * Noise(x / 8, 5), [0x2E3C7C, 0x263370, 0x202B62], 2, 0.02);
        for (var x = 1; x < Width; x += 4) k.Pine(x + Chance(x, 5) * 2, 51, 4 + Chance(x, 6) * 7, [0x27356F, 0x1E2A5E, 0x18224F], bare: true);
        k.Mirror(52, 0x1C2A6C, 0.32, t);
        k.Glints(52, 0x9FB2F0, 22, 7, t);
        for (var y = 53; y < Height; y += 2) for (var i = -4; i < 5; i++) if (Chance(i, y, (int)(t * 3)) < 0.4) k.Set(262 + i, y, 0xF6F3DC, 0.7);
        double Shore(double x) { var d = (x - 190) / 70; return 63 - 4 * Math.Exp(-(d * d)) + 14 * Math.Max(0, (x - 236) / 60) - Noise(x / 6, 6); }
        k.Hill(Shore, [0x3C6B62, 0x2B5552, 0x214546, 0x18363C], 3, 0.06);
        k.Halo(190, 58, 40, 0xFF9A4A, 0.5 + 0.06 * Math.Sin(t * 9));
        k.Tree(20, Shore(20) + 2, 9, [0x2F6A5B, 0x235548, 0x1A443D, 0x133634], 0x2A2330);
        for (var j = 0; j < 17; j++) for (var i = -j; i <= j; i++) k.Set(112 + i * 0.95, 46 + j, Math.Abs(i) < j * 0.28 ? 0xFFD98A : i < 0 ? 0xE8743F : 0xB9502C);
        k.Line(184, 61, 197, 63, 0x7A4A2E); k.Line(184, 63, 197, 61, 0x96603A);
        k.Who(Friend.Calm, 184, 62 + (Math.Sin(t * 8) > 0.3 ? 0 : 1), t); k.Who(Friend.Water, 156, Shore(162) + 2, t + 1); k.Who(Friend.Stretch, 210, Shore(216) + 2, t + 2); k.Who(Friend.Sleep, 134, Shore(140) + 2, t);
        for (var i = 0; i < 9; i++) { var q = (t * 0.5 + i / 9.0) % 1; k.Set(190 + Math.Sin(i * 5 + t * 2) * 4 * q, 50 - q * 24, q < 0.5 ? 0xFFD36B : 0xFF8A4A, 1 - q); }
        for (var i = 0; i < 16; i++) k.Set(Chance(i, 61) * 240 + Math.Sin(t * 0.6 + i) * 6, 50 + Chance(i, 62) * 18 + Math.Cos(t * 0.8 + i * 2) * 3, 0xF4FF9A, Math.Max(0, Math.Sin(t * 1.4 + i * 2.1)));
    }
}
