namespace DailyOS.Core;

/// <summary>Calendar maths in the PC's time zone. Moments are DateTimeOffset, days are DateOnly.</summary>
public static class Cal
{
    /// <summary>Changed only by tests.</summary>
    public static TimeZoneInfo Zone { get; set; } = TimeZoneInfo.Local;

    public static DateTimeOffset Local(DateTimeOffset moment) => TimeZoneInfo.ConvertTime(moment, Zone);
    public static DateOnly Day(DateTimeOffset moment) => DateOnly.FromDateTime(Local(moment).DateTime);
    public static int MinuteOfDay(DateTimeOffset moment) { var time = Local(moment); return time.Hour * 60 + time.Minute; }

    /// <summary>A minute of a day as a moment. A time that daylight saving skips moves on by an hour.</summary>
    public static DateTimeOffset At(DateOnly day, int minuteOfDay)
    {
        var time = day.ToDateTime(TimeOnly.MinValue).AddMinutes(Math.Clamp(minuteOfDay, 0, 24 * 60 - 1));
        if (Zone.IsInvalidTime(time)) time = time.AddHours(1);
        return new DateTimeOffset(time, Zone.GetUtcOffset(time));
    }

    public static DateTimeOffset Start(DateOnly day) => At(day, 0);
    public static DateTimeOffset End(DateOnly day) => At(day.AddDays(1), 0);

    /// <summary>1 is Sunday and 7 is Saturday, as in the Mac app and its backups.</summary>
    public static int Weekday(DateOnly day) => (int)day.DayOfWeek + 1;

    public static DateOnly StartOfWeek(DateOnly day, int firstWeekday) => day.AddDays(-((Weekday(day) - firstWeekday + 7) % 7));

    public static IEnumerable<int> OrderedWeekdays(int firstWeekday) => Enumerable.Range(0, 7).Select(i => (firstWeekday - 1 + i) % 7 + 1);

    public static IEnumerable<DateOnly> Days(DateOnly first, int count) => Enumerable.Range(0, Math.Max(count, 0)).Select(first.AddDays);

    /// <summary>The next moment after `now` at this minute of the day, on `weekday` if given.</summary>
    public static DateTimeOffset Next(DateTimeOffset now, int minuteOfDay, int? weekday = null)
    {
        for (var day = Day(now); ; day = day.AddDays(1))
            if ((weekday is null || Weekday(day) == weekday) && At(day, minuteOfDay) is var time && time > now) return time;
    }

    /// <summary>The latest such moment before `now`.</summary>
    public static DateTimeOffset Previous(DateTimeOffset now, int minuteOfDay, int? weekday = null)
    {
        for (var day = Day(now); ; day = day.AddDays(-1))
            if ((weekday is null || Weekday(day) == weekday) && At(day, minuteOfDay) is var time && time < now) return time;
    }
}
