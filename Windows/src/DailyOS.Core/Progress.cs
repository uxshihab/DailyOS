namespace DailyOS.Core;

/// <summary>Streaks and completion for one habit.</summary>
public sealed class HabitProgress(Habit habit, IReadOnlyDictionary<DateOnly, int> counts)
{
    public bool IsScheduled(DateOnly day) => habit.Weekdays.Contains(Cal.Weekday(day));
    public int Count(DateOnly day) => counts.GetValueOrDefault(day);
    public bool IsComplete(DateOnly day) => Count(day) >= habit.Goal;
    public double Ratio(DateOnly day) => Math.Min(1, (double)Count(day) / habit.Goal);

    /// <summary>Completed scheduled days in a row up to today. An unfinished today doesn't break it.</summary>
    public int CurrentStreak(DateOnly today)
    {
        var streak = 0;
        for (var i = 0; i < 3650; i++)
        {
            var day = today.AddDays(-i);
            if (!IsScheduled(day)) continue;
            if (IsComplete(day)) streak++; else if (i > 0) break;
        }
        return streak;
    }

    public int LongestStreak(DateOnly today)
    {
        var day = Cal.Day(habit.CreatedAt);
        if (counts.Count > 0 && counts.Keys.Min() is var first && first < day) day = first;
        int best = 0, run = 0;
        for (var i = 0; day <= today && i < 3650; i++, day = day.AddDays(1))
        {
            if (!IsScheduled(day)) continue;
            if (IsComplete(day)) best = Math.Max(best, ++run); else if (day != today) run = 0;
        }
        return best;
    }

    /// <summary>Share of scheduled days completed over the last days, since the habit existed.</summary>
    public double CompletionRate(int days, DateOnly today)
    {
        var scheduled = Cal.Days(today.AddDays(1 - days), days).Where(d => d >= Cal.Day(habit.CreatedAt) && IsScheduled(d)).ToList();
        return scheduled.Count == 0 ? 0 : (double)scheduled.Count(IsComplete) / scheduled.Count;
    }
}

public sealed record DaySummary(DateOnly Day, int Scheduled, int Completed, int Skipped)
{ public double Rate => Scheduled == 0 ? 0 : Math.Min(1, (double)Completed / Scheduled); }
public sealed record CategoryPerformance(ReminderCategory Category, int Scheduled, int Completed)
{ public double Rate => Scheduled == 0 ? 0 : Math.Min(1, (double)Completed / Scheduled); }
public sealed record Outcomes(int Completed, int Skipped, int Missed) { public int Total => Completed + Skipped + Missed; }
public sealed record WeekConsistency(DateOnly WeekStart, double Rate, int ActiveDays);

/// <summary>Analytics from schedules and history.</summary>
public sealed class Insights
{
    readonly List<Reminder> reminders;
    readonly List<ReminderLog> logs;
    readonly Dictionary<string, ReminderLog> index = [];
    readonly ILookup<DateOnly, ReminderLog> byDay;

    public Insights(IEnumerable<Reminder> reminders, IEnumerable<ReminderLog> logs)
    {
        this.reminders = [.. reminders.Where(r => r.IsEnabled)];
        this.logs = [.. logs];
        foreach (var log in this.logs) index[log.Key] = log;
        byDay = this.logs.ToLookup(l => Cal.Day(l.Occurrence));
    }

    IEnumerable<(Reminder Reminder, DateTimeOffset Date)> Scheduled(DateOnly day) => reminders.SelectMany(r => r.Schedule.On(day).Select(date => (r, date)));
    static IEnumerable<DateOnly> Window(int days, DateOnly end) => Cal.Days(end.AddDays(1 - Math.Max(days, 1)), Math.Max(days, 1));

    public DaySummary Summary(DateOnly day)
    {
        int completed = byDay[day].Count(l => l.Outcome == LogStatus.Completed), skipped = byDay[day].Count(l => l.Outcome == LogStatus.Skipped);
        return new(day, Math.Max(Scheduled(day).Count(), completed + skipped), completed, skipped);
    }

    public List<DaySummary> Daily(int days, DateOnly end) => [.. Window(days, end).Select(Summary)];

    public double AverageRate(int days, DateOnly end)
    {
        var active = Daily(days, end).Where(d => d.Scheduled > 0).ToList();
        return active.Count == 0 ? 0 : active.Average(d => d.Rate);
    }

    public List<CategoryPerformance> Categories(int days, DateOnly end)
    {
        var all = Window(days, end).SelectMany(Scheduled).ToList();
        return [.. Enum.GetValues<ReminderCategory>().Select(category =>
        {
            var mine = all.Where(o => o.Reminder.Kind == category).ToList();
            return new CategoryPerformance(category, mine.Count, mine.Count(o => Outcome(o.Reminder, o.Date) == LogStatus.Completed));
        }).Where(c => c.Scheduled > 0)];
    }

    LogStatus? Outcome(Reminder reminder, DateTimeOffset date) => index.TryGetValue(OccurrenceKey.Make(reminder.Uuid, date), out var log) ? log.Outcome : null;

    /// <summary>Completed, skipped and missed occurrences up to now. Later today isn't held against you.</summary>
    public Outcomes Outcomes(int days, DateTimeOffset now)
    {
        int completed = 0, skipped = 0, missed = 0;
        var matched = new HashSet<string>();
        foreach (var (reminder, date) in Window(days, Cal.Day(now)).SelectMany(Scheduled).Where(o => o.Date <= now))
        {
            matched.Add(OccurrenceKey.Make(reminder.Uuid, date));
            switch (Outcome(reminder, date)) { case LogStatus.Completed: completed++; break; case LogStatus.Skipped: skipped++; break; default: missed++; break; }
        }
        // History of reminders since deleted or rescheduled still counts.
        var start = Cal.Start(Window(days, Cal.Day(now)).First());
        foreach (var log in logs.Where(l => !matched.Contains(l.Key) && l.Occurrence >= start && l.Occurrence <= now))
            if (log.Outcome == LogStatus.Completed) completed++; else if (log.Outcome == LogStatus.Skipped) skipped++;
        return new(completed, skipped, missed);
    }

    /// <summary>How often each reminder came due without an answer.</summary>
    public Dictionary<string, int> MissedCounts(int days, DateTimeOffset now) =>
        Window(days, Cal.Day(now)).SelectMany(Scheduled).Where(o => o.Date <= now && Outcome(o.Reminder, o.Date) is null or LogStatus.Snoozed && o.Date <= now)
            .GroupBy(o => o.Reminder.Title).ToDictionary(g => g.Key, g => g.Count());

    public List<WeekConsistency> Weekly(int weeks, DateOnly today, int firstWeekday) =>
        [.. Enumerable.Range(0, Math.Max(weeks, 1)).Reverse().Select(offset =>
        {
            var start = Cal.StartOfWeek(today, firstWeekday).AddDays(-7 * offset);
            var active = Cal.Days(start, 7).Where(d => d <= today).Select(Summary).Where(d => d.Scheduled > 0).ToList();
            return new WeekConsistency(start, active.Count == 0 ? 0 : active.Average(d => d.Rate), active.Count(d => d.Completed > 0));
        })];
}

/// <summary>The last seven days at a glance.</summary>
public sealed record WeeklySummary
{
    public List<(DateOnly Day, double? Rate)> Days { get; init; } = [];
    public int Completed { get; init; }
    public int Total { get; init; }
    public double? PreviousRate { get; init; }
    public (string Habit, int Days)? Streak { get; init; }
    public (string Title, int Count)? MissedMost { get; init; }

    public double Rate => Total == 0 ? 0 : (double)Completed / Total;
    public bool IsEmpty => Total == 0 && Streak is null;
    static int Points(double rate) => (int)Math.Round(rate * 100, MidpointRounding.AwayFromZero);
    public int? Change => Total > 0 && PreviousRate is { } previous ? Points(Rate) - Points(previous) : null;

    public string Headline => Total == 0 ? L.T("Your habits this week") : Rate switch
    { >= 0.9 => L.T("An excellent week"), >= 0.7 => L.T("A strong week"), >= 0.5 => L.T("A steady week"), _ => L.T("Next week is a fresh start") };
    public string? Comparison => Change switch
    {
        null => null, 0 => L.T("Same as the week before"),
        > 0 => L.T("Up %@ from the week before", Fmt.Percent(Change.Value / 100.0)), _ => L.T("Down %@ from the week before", Fmt.Percent(-Change.Value / 100.0)),
    };
    public string DoneText => L.T("%@ of %@ reminders done", L.N(Completed), L.N(Total));
    public string? StreakText => Streak is { } s ? L.T("%@: %@-day streak", s.Habit, L.N(s.Days)) : null;
    public string? MissedText => MissedMost is { } m ? L.T("Most often left blank: %@, %@ times", m.Title, L.N(m.Count)) : null;

    public static WeeklySummary Make(IReadOnlyCollection<Reminder> reminders, IEnumerable<ReminderLog> logs, IEnumerable<(string Habit, int Days)> streaks, DateTimeOffset now)
    {
        var insights = new Insights(reminders, logs);
        var today = Cal.Day(now);
        var days = Cal.Days(today.AddDays(-6), 7).Select(day =>
        {
            var end = Cal.End(day).AddSeconds(-1);
            var totals = insights.Outcomes(1, end < now ? end : now);
            return (day, totals.Total == 0 ? (double?)null : (double)totals.Completed / totals.Total);
        }).ToList();
        var week = insights.Outcomes(7, now);
        var previous = insights.Outcomes(7, now.AddDays(-7));
        var missed = insights.MissedCounts(7, now).OrderByDescending(m => m.Value).ThenBy(m => m.Key, StringComparer.Ordinal).FirstOrDefault();
        var best = streaks.Where(s => s.Days >= 2).OrderByDescending(s => s.Days).Cast<(string, int)?>().FirstOrDefault();
        return new()
        {
            Days = days, Completed = week.Completed, Total = week.Total,
            // Without a single answer, DailyOS probably wasn't in use yet.
            PreviousRate = previous.Completed + previous.Skipped == 0 ? null : (double)previous.Completed / previous.Total,
            Streak = best, MissedMost = missed.Value >= 2 ? (missed.Key, missed.Value) : null,
        };
    }
}

/// <summary>When the weekly summary pops up.</summary>
public sealed record WeeklySchedule(int Weekday = 1, int MinuteOfDay = 18 * 60)
{
    static readonly TimeSpan Grace = TimeSpan.FromHours(36);

    /// <summary>Right away if the last one was missed recently, and never inside quiet hours.</summary>
    public DateTimeOffset NextFire(DateTimeOffset now, DateTimeOffset lastShown, QuietHours quiet)
    {
        var missed = Cal.Previous(now, MinuteOfDay, Weekday);
        var fire = missed > lastShown && now - missed < Grace ? now : Cal.Next(now, MinuteOfDay, Weekday);
        return quiet.EndAfter(fire) ?? fire;
    }
}
