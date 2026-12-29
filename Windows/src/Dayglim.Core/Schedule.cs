namespace Dayglim.Core;

/// <summary>When a reminder comes due.</summary>
public sealed record Schedule
{
    public const int MinimumInterval = 15, MaximumDailyOccurrences = 48;
    public static readonly int[] IntervalOptions = [15, 20, 30, 45, 60, 90, 120, 180, 240];

    public RepeatKind Kind { get; init; } = RepeatKind.Daily;
    /// <summary>First active day; for Once, the only day.</summary>
    public DateOnly StartDate { get; init; } = Cal.Day(DateTimeOffset.Now);
    public int MinuteOfDay { get; init; } = 9 * 60;
    /// <summary>Days used by Custom and Interval.</summary>
    public IReadOnlySet<int> CustomWeekdays { get; init; } = Weekdays.All;
    public int IntervalMinutes { get; init; } = 60;
    public int WindowStart { get; init; } = 9 * 60;
    public int WindowEnd { get; init; } = 18 * 60;

    public IReadOnlySet<int> ActiveWeekdays => Kind switch
    {
        RepeatKind.Weekdays => Weekdays.Work, RepeatKind.Weekends => Weekdays.Weekend,
        RepeatKind.Custom or RepeatKind.Interval => CustomWeekdays, _ => Weekdays.All,
    };

    public int OccurrencesPerDay => Kind != RepeatKind.Interval ? 1
        : WindowEnd < WindowStart ? 0 : (WindowEnd - WindowStart) / Math.Max(IntervalMinutes, MinimumInterval) + 1;

    /// <summary>Every minute of the day this fires.</summary>
    public IEnumerable<int> MinutesOfDay
    {
        get
        {
            if (Kind != RepeatKind.Interval) return [MinuteOfDay];
            var step = Math.Max(IntervalMinutes, MinimumInterval);
            return Enumerable.Range(0, Math.Min(OccurrencesPerDay, MaximumDailyOccurrences)).Select(i => Math.Max(WindowStart, 0) + i * step).Where(m => m < 24 * 60);
        }
    }

    public int FirstMinute => Kind == RepeatKind.Interval ? WindowStart : MinuteOfDay;

    public bool OccursOn(DateOnly day) => day >= StartDate && (Kind == RepeatKind.Once ? day == StartDate : ActiveWeekdays.Contains(Cal.Weekday(day)));

    public IEnumerable<DateTimeOffset> On(DateOnly day) => OccursOn(day) ? MinutesOfDay.Select(minute => Cal.At(day, minute)) : [];

    /// <summary>Occurrences from `start` up to, not including, `end`.</summary>
    public IEnumerable<DateTimeOffset> Between(DateTimeOffset start, DateTimeOffset end)
    {
        for (var day = Cal.Day(start); Cal.Start(day) < end; day = day.AddDays(1))
            foreach (var time in On(day))
                if (time >= start && time < end) yield return time;
    }

    public string Summary()
    {
        var time = Fmt.Time(MinuteOfDay);
        switch (Kind)
        {
            case RepeatKind.Once: return L.T("%@ at %@", Fmt.ShortDate(StartDate), time);
            case RepeatKind.Daily: return L.T("Every day at %@", time);
            case RepeatKind.Weekdays: return L.T("Weekdays at %@", time);
            case RepeatKind.Weekends: return L.T("Weekends at %@", time);
            case RepeatKind.Custom: return L.T("%@ at %@", Fmt.WeekdayList(CustomWeekdays), time);
            default:
                var text = $"{Fmt.Interval(IntervalMinutes)} · {Fmt.Time(WindowStart)}–{Fmt.Time(WindowEnd)}";
                return CustomWeekdays.SetEquals(Weekdays.All) ? text : text + " · " + Fmt.WeekdayList(CustomWeekdays);
        }
    }

    public bool Equals(Schedule? other) => other is not null && Kind == other.Kind && StartDate == other.StartDate && MinuteOfDay == other.MinuteOfDay
        && CustomWeekdays.SetEquals(other.CustomWeekdays) && IntervalMinutes == other.IntervalMinutes && WindowStart == other.WindowStart && WindowEnd == other.WindowEnd;
    public override int GetHashCode() => HashCode.Combine(Kind, StartDate, MinuteOfDay, IntervalMinutes, WindowStart, WindowEnd);
}

/// <summary>Names one occurrence of a reminder, to the minute, as the Mac app does.</summary>
public static class OccurrenceKey
{
    public static string Make(Guid reminder, DateTimeOffset date) =>
        $"{reminder.ToString().ToUpperInvariant()}|{(long)Math.Round(date.ToUnixTimeSeconds() / 60.0, MidpointRounding.AwayFromZero)}";
}

/// <summary>A daily window without popups.</summary>
public sealed record QuietHours(bool IsEnabled, int Start, int End)
{
    public static readonly QuietHours Disabled = new(false, 22 * 60, 7 * 60);
    public enum Coverage { None, Some, All }

    public bool Contains(int minute) => IsEnabled && Start != End && (Start < End ? minute >= Start && minute < End : minute >= Start || minute < End);
    public bool Contains(DateTimeOffset moment) => Contains(Cal.MinuteOfDay(moment));

    /// <summary>When the quiet hours going on now end, or null outside them.</summary>
    public DateTimeOffset? EndAfter(DateTimeOffset now) => Contains(now) ? Cal.Next(now, End) : null;

    public Coverage Of(Schedule schedule)
    {
        var times = schedule.MinutesOfDay.ToList();
        var quiet = times.Count(Contains);
        return quiet == 0 ? Coverage.None : quiet == times.Count ? Coverage.All : Coverage.Some;
    }
}

public sealed record Planned(Guid Reminder, DateTimeOffset Date);

/// <summary>Decides which coming occurrences pop up: the soonest 60 of the next week.</summary>
public static class Planner
{
    public const int HorizonDays = 7, Limit = 60;

    public static List<Planned> Plan(IEnumerable<Reminder> reminders, IReadOnlySet<string> handled, QuietHours quiet, DateTimeOffset now, Func<Reminder, DateOnly, bool>? isOff = null) =>
        [.. reminders.Where(r => r.IsEnabled)
            .SelectMany(r => r.Schedule.Between(now, now.AddDays(HorizonDays)).Where(date => isOff?.Invoke(r, Cal.Day(date)) != true).Select(date => new Planned(r.Uuid, date)))
            .Where(p => p.Date > now && !quiet.Contains(p.Date) && !handled.Contains(OccurrenceKey.Make(p.Reminder, p.Date)))
            .OrderBy(p => p.Date).ThenBy(p => p.Reminder).Take(Limit)];
}
