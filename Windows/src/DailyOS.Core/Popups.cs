namespace DailyOS.Core;

/// <summary>Something waiting to pop up. Without a reminder it's a summary.</summary>
public sealed record PopupItem(string Id, Guid? Reminder, DateTimeOffset Occurrence, DateTimeOffset FireDate, string Title = "", string Body = "")
{
    public const string PlannedPrefix = "occ.", SnoozePrefix = "snooze.", CatchUpId = "catchup.", WeeklyId = "weekly.summary";
    public static string PlannedId(Guid reminder, DateTimeOffset occurrence) => PlannedPrefix + OccurrenceKey.Make(reminder, occurrence);
    public static string SnoozeId(Guid reminder, DateTimeOffset occurrence) => SnoozePrefix + OccurrenceKey.Make(reminder, occurrence);
}

/// <summary>The popups still to come.</summary>
public sealed class PopupQueue
{
    readonly Dictionary<string, PopupItem> pending = [];
    public IReadOnlyCollection<PopupItem> Pending => pending.Values;
    public DateTimeOffset? NextFire => pending.Count == 0 ? null : pending.Values.Min(i => i.FireDate);
    /// <summary>The next reminder, leaving out summaries.</summary>
    public PopupItem? NextReminder => pending.Values.Where(i => i.Reminder is not null).OrderBy(i => i.FireDate).ThenBy(i => i.Id).FirstOrDefault();

    public void Add(PopupItem item) => pending[item.Id] = item;
    public void Clear() => pending.Clear();
    void RemoveWhere(Func<PopupItem, bool> matches) { foreach (var id in pending.Values.Where(matches).Select(i => i.Id).ToList()) pending.Remove(id); }

    /// <summary>Drops what's due later, and keeps what's already waiting to be shown.</summary>
    public void RemoveUpcoming(DateTimeOffset now) => RemoveWhere(i => i.FireDate > now);
    public void RemoveWithPrefix(string prefix) => RemoveWhere(i => i.Id.StartsWith(prefix, StringComparison.Ordinal));
    public void RemoveAll(Guid reminder) => RemoveWhere(i => i.Reminder == reminder);
    public void Remove(Guid reminder, DateTimeOffset occurrence) { pending.Remove(PopupItem.PlannedId(reminder, occurrence)); pending.Remove(PopupItem.SnoozeId(reminder, occurrence)); }

    /// <summary>Replaces planned times. Snoozes, summaries and anything already due are left alone.</summary>
    public void ReplacePlanned(IEnumerable<PopupItem> items, DateTimeOffset now)
    {
        RemoveWhere(i => i.Id.StartsWith(PopupItem.PlannedPrefix, StringComparison.Ordinal) && i.FireDate > now);
        foreach (var item in items) Add(item);
    }

    /// <summary>Takes out what's due, oldest first. After sleep a reminder may be due several times; only its latest is returned.</summary>
    public List<PopupItem> TakeDue(DateTimeOffset now)
    {
        var due = pending.Values.Where(i => i.FireDate <= now).OrderBy(i => i.FireDate).ThenBy(i => i.Id).ToList();
        foreach (var item in due) pending.Remove(item.Id);
        return [.. due.Where((item, index) => item.Reminder is null || !due.Skip(index + 1).Any(later => later.Reminder == item.Reminder))];
    }
}

/// <summary>How a card looks: the friend in a small landscape beside the words, everything in square pixels, or
/// a plain card with the friend sitting on its edge.</summary>
public enum CardStyle { Scene, Pixel, OnTop }

/// <summary>One popup.</summary>
public sealed record PopupCard
{
    public Guid Id { get; init; } = Guid.NewGuid();
    public Guid? Reminder { get; init; }
    public DateTimeOffset Occurrence { get; init; }
    public string Title { get; init; } = "";
    public string Body { get; init; } = "";
    public ReminderCategory Category { get; init; }
    public int SnoozeMinutes { get; init; } = 10;
    public AlertAnimation Animation { get; init; } = AlertAnimation.Gentle;
    public bool IsPreview { get; init; }
    public bool WaitsForAnswer { get; init; }
    public WeeklySummary? Weekly { get; init; }

    /// <summary>Played when the card first shows.</summary>
    public ReminderSound? Sound { get; init; }

    /// <summary>One card shows at a time, and this is the order they take turns in: a sample someone asked for, then
    /// those that leave by themselves, first come first served. One that waits for its answer can wait, so it lets them go first.</summary>
    public static IEnumerable<PopupCard> InTurn(IEnumerable<PopupCard> cards) => cards.OrderBy(c => c.IsPreview ? 0 : c.LeavesByItself() ? 1 : 2);

    /// <summary>Adds a card. A reminder never has two: a newer time takes the older one's place, and the
    /// same time again changes nothing. Returns whether there is anything new to show.</summary>
    public static bool Present(List<PopupCard> cards, PopupCard card)
    {
        var index = cards.FindIndex(c => c.Reminder == card.Reminder && c.IsPreview == card.IsPreview && c.Weekly is null == card.Weekly is null);
        if (index < 0) { cards.Add(card); return true; }
        if (!card.IsPreview && cards[index].Reminder is not null && cards[index].Occurrence == card.Occurrence) return false;
        cards[index] = card;
        return true;
    }
}

public enum PauseOption { HalfHour, Hour, UntilTomorrow }

public static class Pause
{
    public static string Title(this PauseOption option) => option switch
    { PauseOption.HalfHour => L.T("For 30 Minutes"), PauseOption.Hour => L.T("For 1 Hour"), _ => L.T("Until Tomorrow") };

    public static DateTimeOffset End(this PauseOption option, DateTimeOffset now) => option switch
    { PauseOption.HalfHour => now.AddMinutes(30), PauseOption.Hour => now.AddHours(1), _ => Cal.End(Cal.Day(now)) };
}

/// <summary>Holds a popup back while you're typing, so it lands in a pause instead of mid-sentence.</summary>
public static class TypingPause
{
    public static readonly TimeSpan Quiet = TimeSpan.FromSeconds(3), LongestWait = TimeSpan.FromSeconds(60);
    public static bool ShouldWait(TimeSpan sinceLastKey, TimeSpan overdue) => sinceLastKey < Quiet && overdue < LongestWait;
}

public enum BreakKind { Eyes, Movement, Breathing }

/// <summary>A break Dayglim can lead on screen, with a countdown and short instructions.</summary>
public static class BreakGuide
{
    public static readonly int[] EyeOptions = [20, 30, 60], MovementOptions = [60, 120, 300];
    public const double BreathIn = 4, BreathOut = 6;
    public const int BreathingSeconds = 50;

    /// <summary>Null when a countdown wouldn't help: water needs no timer, and a walk happens away from the screen.</summary>
    public static BreakKind? For(ReminderCategory category, string title)
    {
        bool Mentions(params string[] words) => words.Any(word => title.Contains(word, StringComparison.OrdinalIgnoreCase));
        return category switch
        {
            ReminderCategory.EyeCare => BreakKind.Eyes,
            ReminderCategory.PhysicalHealth => Mentions("walk", "হাঁট") ? null : BreakKind.Movement,
            ReminderCategory.MentalWellness => Mentions("breath", "শ্বাস") ? BreakKind.Breathing : null,
            _ => null,
        };
    }

    public static string[] Steps(BreakKind kind) => kind switch
    {
        BreakKind.Eyes => [L.T("Look at something 20 feet away"), L.T("Let your eyes relax, and blink slowly")],
        BreakKind.Movement => [L.T("Stand up and shake out your arms"), L.T("Roll your shoulders back, slowly"), L.T("Reach both arms up and stretch"), L.T("Tilt your head gently from side to side")],
        _ => [L.T("Breathe in"), L.T("Breathe out")],
    };

    public static string Step(BreakKind kind, double elapsed, double duration)
    {
        var steps = Steps(kind);
        if (kind == BreakKind.Breathing) return Math.Max(elapsed, 0) % (BreathIn + BreathOut) < BreathIn ? steps[0] : steps[1];
        return duration <= 0 ? steps[0] : steps[Math.Min((int)(Math.Max(elapsed, 0) / duration * steps.Length), steps.Length - 1)];
    }

    /// <summary>How full the lungs are, 0 to 1, for the breathing circle.</summary>
    public static double Breath(double elapsed)
    {
        var phase = Math.Max(elapsed, 0) % (BreathIn + BreathOut);
        return (1 - Math.Cos((phase < BreathIn ? phase / BreathIn : 1 - (phase - BreathIn) / BreathOut) * Math.PI)) / 2;
    }

    /// <summary>"20", or "1:05" from a minute up. Never shows an early 0.</summary>
    public static string Remaining(double elapsed, double duration)
    {
        var seconds = (int)Math.Ceiling(duration - Math.Clamp(elapsed, 0, duration));
        return duration <= 60 ? L.N(seconds) : L.Digits($"{seconds / 60}:{seconds % 60:00}");
    }
}

/// <summary>Today at a glance, for the tray icon.</summary>
public static class DayStatus
{
    /// <summary>What the tray icon says when pointed at.</summary>
    public static string Tip(Occurrence? next, DateTimeOffset now) => next is null || Cal.Day(next.DueDate) != Cal.Day(now) ? L.T("Dayglim, nothing more today")
        : L.T("Dayglim, next: %@ %@", next.Reminder.Title, Fmt.Countdown(now, next.DueDate));
}
