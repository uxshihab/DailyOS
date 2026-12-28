using System.Globalization;

namespace DailyOS.Core;

public static class Friends
{
    public static readonly Friend[] All = Enum.GetValues<Friend>();
    /// <summary>The six that are always on Today. The seventh joins when it has something to bring.</summary>
    public static readonly Friend[] Regulars = [Friend.Water, Friend.Eyes, Friend.Stretch, Friend.Meals, Friend.Calm, Friend.Sleep];

    public static Friend Of(ReminderCategory category) => category switch
    {
        ReminderCategory.Hydration => Friend.Water, ReminderCategory.EyeCare => Friend.Eyes, ReminderCategory.PhysicalHealth => Friend.Stretch, ReminderCategory.Nutrition => Friend.Meals,
        ReminderCategory.MentalWellness => Friend.Calm, ReminderCategory.Sleep => Friend.Sleep, _ => Friend.Other,
    };
    /// <summary>Who brings it.</summary>
    public static Friend Who(this Reminder reminder) => Of(reminder.Kind);

    /// <summary>What a new reminder of theirs is filed under.</summary>
    public static ReminderCategory Category(this Friend friend) => friend switch
    {
        Friend.Water => ReminderCategory.Hydration, Friend.Eyes => ReminderCategory.EyeCare, Friend.Stretch => ReminderCategory.PhysicalHealth, Friend.Meals => ReminderCategory.Nutrition,
        Friend.Calm => ReminderCategory.MentalWellness, Friend.Sleep => ReminderCategory.Sleep, _ => ReminderCategory.PersonalCare,
    };

    /// <summary>What their new reminders sound like, when they have a sound of their own.</summary>
    public static ReminderSound? OwnSound(this Friend friend) => friend == Friend.Water ? ReminderSound.Bottle : null;

    public static IEnumerable<Template> Ideas(this Friend friend) => Template.All.Where(t => Of(t.Category) == friend);

    /// <summary>What's next, in the middle of a sentence. A dentist or a call has only its own name.</summary>
    public static string Phrase(this Friend friend, string title) => friend switch
    {
        Friend.Water => L.T("water"), Friend.Eyes => L.T("a rest for your eyes"), Friend.Stretch => L.T("a stretch"), Friend.Meals => L.T("a meal"), Friend.Calm => L.T("a calm minute"), Friend.Sleep => L.T("time to wind down"), _ => title,
    };

    /// <summary>Named by what they bring, so nobody has to learn who is who.</summary>
    public static string Title(this Friend friend) => friend switch
    {
        Friend.Water => L.T("Water"), Friend.Eyes => L.T("Eyes"), Friend.Stretch => L.T("Stretch"), Friend.Meals => L.T("Meals"), Friend.Calm => L.T("Calm"), Friend.Sleep => L.T("Sleep"), _ => L.T("Other"),
    };
}

/// <summary>One friend's day: what they bring, and what came and is still to come.</summary>
public sealed record FriendDay(Friend Friend, IReadOnlyList<Reminder> Reminders, IReadOnlyList<Occurrence> Today, bool IsOff)
{
    /// <summary>The friends to show on Today, in their usual order.</summary>
    public static List<FriendDay> Of(IEnumerable<Reminder> reminders, IReadOnlyCollection<Occurrence> today, IReadOnlySet<Friend> off)
    {
        var mine = reminders.ToLookup(r => r.Who());
        var visits = today.ToLookup(o => o.Reminder.Who());
        return [.. Friends.All.Where(f => f != Friend.Other || mine[f].Any()).Select(f => new FriendDay(f, [.. mine[f]], [.. visits[f].OrderBy(o => o.DueDate)], off.Contains(f)))];
    }

    public bool HasReminders => Reminders.Any(r => r.IsEnabled);
    /// <summary>The next visit that will really pop up: after a pause, and not in quiet hours.</summary>
    public Occurrence? Next(DateTimeOffset now, QuietHours quiet) => IsOff ? null : Today.FirstOrDefault(o => !o.IsResolved && o.DueDate > now && !o.IsSilenced(quiet));
    public int Came(DateTimeOffset now, QuietHours quiet) => Today.Count(o => o.Date <= now && !o.IsSilenced(quiet));
    public int Done(DateTimeOffset now) => Today.Count(o => o.Date <= now && o.IsDone);
    /// <summary>One that was skipped ahead of its time, so it can be brought back.</summary>
    public Occurrence? SkippedAhead(DateTimeOffset now) => Today.FirstOrDefault(o => o.IsSkipped && o.Date > now);

    /// <summary>"Every hour" for one reminder, or how many there are.</summary>
    public string Summary
    {
        get
        {
            var active = Reminders.Where(r => r.IsEnabled).ToList();
            if (active.Count != 1) return active.Count == 0 ? L.T("No reminders") : L.T("%lld reminders", active.Count);
            var schedule = active[0].Schedule;
            return schedule.Kind == RepeatKind.Interval ? Fmt.Interval(schedule.IntervalMinutes) : schedule.Summary();
        }
    }
}

/// <summary>What belongs to one day on this PC: friends who have the day off, and breaks taken.
/// Written as "2026-12-27|Water,Eyes", and forgotten the day after.</summary>
public static class DayNote
{
    static string For(DateOnly day) => day.ToString("yyyy-MM-dd", CultureInfo.InvariantCulture) + "|";
    public static string Read(string note, DateOnly day) => note.StartsWith(For(day), StringComparison.Ordinal) ? note[11..] : "";
    public static string Write(DateOnly day, string text) => For(day) + text;

    public static HashSet<Friend> Off(string note, DateOnly day) => [.. Read(note, day).Split(',').Where(n => Enum.TryParse<Friend>(n, out _) && !char.IsDigit(n[0])).Select(Enum.Parse<Friend>)];
    public static string Off(DateOnly day, IEnumerable<Friend> friends) => Write(day, string.Join(',', friends.Distinct().Order()));
    public static int Breaks(string note, DateOnly day) => int.TryParse(Read(note, day), out var count) ? count : 0;
}

/// <summary>How long a card stays before it leaves by itself.</summary>
public static class CardStay
{
    public static readonly int[] Options = [3, 5, 8, 12];
    public static double Seconds(int chosen) => Math.Clamp(chosen, 2, 60);
    /// <summary>A reminder that waits for its answer stays, and so does the weekly summary, which is there to be read.</summary>
    public static bool LeavesByItself(this PopupCard card) => !card.WaitsForAnswer && card.Weekly is null;
}

/// <summary>The colours of a card in square pixels: each friend's own, with the same dark edge and words around them all.</summary>
public readonly record struct CardPaint(int Fill, int Edge, int Drop, int Words, int Quiet)
{
    static readonly int[] papers = [0x9CD2FF, 0xA3E9EC, 0xFFCE9E, 0xB4EC9F, 0xFFBBCF, 0xCCC7FF, 0xD9E4F2];

    public static CardPaint Of(Friend friend, bool dark)
    {
        var paper = papers[(int)friend];
        return dark ? new(Mix(0x171C2B, paper, 0.13), Mix(0x171C2B, paper, 0.62), 0x05070D, 0xFFFFFF, Mix(0x171C2B, 0xFFFFFF, 0.78))
            : new(paper, 0x14203D, 0x0A1226, 0x14203D, Mix(paper, 0x14203D, 0.84));
    }

    static int Mix(int a, int b, double t)
    {
        int Part(int shift) { int x = a >> shift & 255, y = b >> shift & 255; return (int)Math.Floor(x + (y - x) * t + 0.5) << shift; }
        return Part(16) | Part(8) | Part(0);
    }
}

/// <summary>The font made of square pixels. It has the letters of English and its neighbours, and no Bangla.</summary>
public static class PixelFont
{
    public static bool CanWrite(string text) => text.All(c => c is >= ' ' and <= '~' or >= '\u00BF' and <= '\u0107' or '\u2013' or '\u2014' or '\u2018' or '\u2019' or '\u201C' or '\u201D' or '\u2026');
}

/// <summary>A friend in a little landscape, acting out the reminder: 120 by 164, for cards and lists.</summary>
public static class FriendScene
{
    public const int Width = 120, Height = 164;
    const int Ground = 144;

    static readonly (int Sky, (int Color, string Blocks)[] Land)[] lands =
    [
        (0xBFE4FF, [(0xFFFFFF, "2,3,4,1 1,4,6,1 10,6,4,1"), (0x5DB4F7, "0,16,15,5 1,15,3,1 7,15,3,1 12,15,2,1"), (0x2F86E8, "0,19,15,2 3,18,3,1 9,18,4,1")]),
        (0xD3F4F6, [(0xFFFFFF, "9,2,4,1 8,3,6,1"), (0xA9DEDD, "2,8,1,1 1,9,3,1 0,10,5,1 0,11,6,9 10,6,1,1 9,7,3,1 8,8,5,1 7,9,7,1 6,10,9,10"), (0x4FBE8A, "0,17,15,4 3,16,4,1 11,16,3,1")]),
        (0xCDE8FF, [(0xFFD84D, "11,1,2,1 10,2,4,2 11,4,2,1"), (0xFFFFFF, "1,3,5,1 2,2,2,1"), (0xA79BEA, "0,12,4,6 4,13,5,5 9,11,6,7"), (0x6FCB63, "0,17,15,4 2,16,3,1 10,16,4,1")]),
        (0xDDF6D0, [(0xFFD84D, "11,2,2,2"), (0xA5E388, "0,13,6,8 6,14,4,7 10,12,5,9"), (0x55C35B, "0,17,15,4 2,16,2,1 11,16,2,1")]),
        (0x4A2F78, [(0xFFD36B, "2,3,1,1 12,2,1,1 9,5,1,1"), (0x6B4497, "0,13,6,8 6,12,9,9"), (0x33205E, "0,17,15,4 3,16,4,1 11,16,3,1")]),
        (0x23246B, [(0xFFE9A8, "2,3,1,1 7,1,1,1 12,4,1,1 4,6,1,1 13,9,1,1"), (0x34358A, "0,13,5,8 5,14,4,7 9,12,6,9"), (0x15164A, "0,17,15,4 3,16,3,1 10,16,3,1")]),
        (0xD6ECFF, [(0xFFFFFF, "1,3,4,1 9,5,5,1 10,4,3,1"), (0xF7B9C9, "0,13,5,6 5,12,5,7 10,14,5,5"), (0x7CCB74, "0,17,15,4 1,16,3,1 8,16,5,1")]),
    ];

    /// <summary>0 up to 1 and back, in steps, each way taking `seconds`.</summary>
    static double Sway(double t, double seconds, int steps) { var p = t / seconds % 2; return Math.Floor((p < 1 ? p : 2 - p) * steps + 0.5) / steps; }
    static int Whole(double value) => (int)Math.Floor(value + 0.5);

    /// <summary>Of a friend without their landscape, who stands at the bottom edge.</summary>
    public const int AloneHeight = Ground + 4;

    /// <summary>`t` seconds after they came up. Null draws them standing still. `alone` leaves out the landscape.</summary>
    public static PixelArt Draw(Friend friend, double? t, bool alone = false)
    {
        var art = new PixelArt(Width, alone ? AloneHeight : Height);
        if (!alone)
        {
            var (sky, land) = lands[(int)friend];
            art.Block(0, 0, Width, Height, sky);
            foreach (var (color, blocks) in land)
                foreach (var block in blocks.Split(' '))
                { var b = block.Split(',').Select(int.Parse).ToArray(); art.Block(b[0] * 8, b[1] * 8 - 4, b[2] * 8, b[3] * 8, color); }
        }

        var time = t ?? 1.4;
        var moves = t is not null;
        // They jump up from below, a little too high, and settle.
        var rise = moves && time < 0.5 ? time / 0.5 - 1 : 0;
        var drop = Whole(120 * -(2.70158 * rise * rise * rise + 1.70158 * rise * rise));
        double tall = 1, lean = 0;
        var act = Math.Max(0, time - 0.6);
        if (moves)
            (tall, lean) = friend switch
            {
                Friend.Water => (1.0, -Sway(act, 1.1, 2)), Friend.Stretch => (1 + 0.2 * Sway(act, 1, 4), 0.0), Friend.Meals => (1 - 0.08 * Sway(act, 0.42, 1), 0.0),
                Friend.Calm => (1 + 0.08 * Sway(act, 0.5, 2), 0.0), Friend.Sleep => (1.0, -1.4 * Sway(act, 1.7, 4)), Friend.Other => (1 + 0.06 * Sway(act, 0.8, 2), 0.0), _ => (1.0, 0.0),
            };

        var size = friend is Friend.Eyes or Friend.Stretch or Friend.Calm or Friend.Other ? 7 : 6;
        var left = friend is Friend.Water or Friend.Meals or Friend.Sleep ? 7 : 60 - 6 * size;
        var rows = Sprites.Height(friend);
        int Top(int row) => Ground - Whole((rows - row) * size * tall) + drop;
        void Cell(int x, int row, int shiftX, int shiftY, int color)
        { var y = Top(row); art.Block(left + (x + shiftX) * size + Whole(lean * (rows - row) / rows * size), y + shiftY * size, size, Top(row + 1) - y, color); }

        var shut = moves && time % 3.4 > 3.2;
        // The eye looks one way, then at something far off.
        var glance = friend == Friend.Eyes && moves ? act % 3.4 : 0;
        var (gx, gy) = glance is 0 or < 0.7 ? (0, 0) : glance < 1.5 ? (-1, 0) : (1, -1);
        for (var y = 0; y < rows; y++)
            for (var x = 0; x < 12; x++)
            {
                var cell = Sprites.Cell(friend, x, y);
                if (cell == '.' || friend == Friend.Other && y < 3 && moves && Sway(act, 0.6, 1) > 0) continue;
                Cell(x, y, 0, 0, cell == 'E' ? friend == Friend.Eyes ? 0xFFFFFF : Sprites.Color(friend) : Sprites.Paint(friend, cell));
            }
        for (var y = 0; y < rows; y++)
            for (var x = 0; x < 12; x++)
            {
                if (Sprites.Cell(friend, x, y) != 'E' || shut && (friend == Friend.Eyes || y + 1 < rows && Sprites.Cell(friend, x, y + 1) == 'E')) continue;
                Cell(x, y, gx, gy, 0x15161C);
            }

        switch (friend)
        {
            case Friend.Water: Glass(art, 84, 110 + drop, moves ? act % 6 : 0, moves ? Sway(act, 1.1, 2) : 0); break;
            case Friend.Meals: Sandwich(art, 80, 122 + drop, moves ? act % 5 : 0); break;
            case Friend.Calm: Notebook(art, 38, 122 + drop, moves ? act % 6 : 6); break;
            case Friend.Sleep: Snore(art, 84, 66 + drop, moves ? act : 0.9, alone ? Sprites.Color(friend) : 0xFFFFFF); break;
        }
        return art;
    }

    public const int BannerWidth = 680, BannerHeight = 98;
    /// <summary>White text is needed on the two dark landscapes.</summary>
    public static bool IsDark(Friend friend) => friend is Friend.Calm or Friend.Sleep;

    /// <summary>A friend at the left of a wide landscape, with room beside them for text.</summary>
    public static PixelArt Banner(Friend friend)
    {
        var art = new PixelArt(BannerWidth, BannerHeight);
        var (sky, land) = lands[(int)friend];
        art.Block(0, 0, BannerWidth, BannerHeight, sky);
        foreach (var (color, blocks) in land)
            foreach (var block in blocks.Split(' '))
            {
                var b = block.Split(',').Select(int.Parse).ToArray();
                var isSky = b[1] + b[3] <= 8;
                for (var tile = 0; tile * 120 < BannerWidth; tile++)
                    // The sky keeps clear of the text, and isn't the same all the way along.
                    if (!isSky) art.Block(tile * 120 + b[0] * 8, b[1] * 8 - 70, b[2] * 8, BannerHeight, color);
                    else if (tile >= 2 && (tile + b[0]) % 2 == 0) art.Block(tile * 120 + b[0] * 8, b[1] * 8 - 4, b[2] * 8, b[3] * 8, color);
            }
        var icon = Sprites.Height(friend);
        for (var y = 0; y < icon; y++)
            for (var x = 0; x < 12; x++)
                if (Sprites.Cell(friend, x, y) is not '.' and var cell) art.Block(26 + x * 5, 88 - (icon - y) * 5, 5, 5, Sprites.Paint(friend, cell));
        return art;
    }

    /// <summary>Emptied in six sips.</summary>
    static void Glass(PixelArt art, int x, int y, double t, double tip)
    {
        var full = 20 - Math.Min(6, (int)(t / 0.6)) * 20 / 6;
        for (var row = 0; row < 32; row++)
        {
            var shift = -(int)(tip * 8 * (31 - row) / 31);
            art.Block(x + shift, y + row, 4, 1, 0x14203D); art.Block(x + shift + 20, y + row, 4, 1, 0x14203D);
            art.Block(x + shift + 4, y + row, 16, 1, row >= 28 ? 0x14203D : row >= 28 - full ? 0x2F9BFF : 0xEAF7FF);
        }
    }

    static void Sandwich(PixelArt art, int x, int y, double t)
    {
        var eaten = Math.Min(5, (int)(t / 0.8)) * 7;
        (int X, int Y, int W, int H, int Color)[] layers = [(2, 0, 32, 6, 0xE3A85B), (0, 6, 36, 4, 0x6FCB63), (2, 10, 32, 5, 0xFF7A6B), (2, 15, 32, 6, 0xE3A85B)];
        foreach (var (lx, ly, w, h, color) in layers) { var from = Math.Max(lx, eaten); if (from < lx + w) art.Block(x + from, y + ly, lx + w - from, h, color); }
    }

    /// <summary>Three good things, written down one after another.</summary>
    static void Notebook(PixelArt art, int x, int y, double t)
    {
        art.Block(x, y, 44, 24, 0xFFFFFF); art.Block(x + 21, y, 2, 24, 0xC9BFE0);
        for (var i = 0; i < 3; i++)
        {
            art.Block(x + 4, y + 5 + i * 6, 13, 2, 0xB9ACD6);
            art.Block(x + 27, y + 5 + i * 6, Math.Clamp((int)((t - 0.5 - i * 1.2) * 13), 0, 13), 2, 0xFF4D7D);
        }
    }

    static void Snore(PixelArt art, int x, int y, double t, int color)
    {
        for (var i = 0; i < 2; i++)
        {
            var p = (t / 2.6 + i * 0.5) % 1;
            var alpha = p < 0.2 ? p * 5 : 1 - (p - 0.2) / 0.8;
            int zx = x + (int)(p * 12), zy = y - (int)(p * 34);
            foreach (var (bx, by, w) in new[] { (0, 0, 12), (8, 4, 4), (4, 8, 4), (0, 12, 12) }) for (var j = 0; j < 4; j++) for (var k = 0; k < w; k++) art.Set(zx + bx + k, zy + by + j, color, alpha);
        }
    }
}
