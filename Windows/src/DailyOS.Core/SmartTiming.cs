namespace DailyOS.Core;

public enum HoldReason { Away, Locked, Asleep, FullScreen }
public enum CatchUpStyle { Each, Summary, Quiet }

public static class Holds
{
    public static bool IsAway(this HoldReason reason) => reason != HoldReason.FullScreen;
    public static string Phrase(this HoldReason reason) => reason switch
    {
        HoldReason.Away => L.T("while you're away"), HoldReason.Locked => L.T("while your PC is locked"), HoldReason.Asleep => L.T("while your PC is asleep"),
        _ => L.T("during a full-screen video, call or presentation"),
    };
    public static string Title(this CatchUpStyle style) => style switch
    { CatchUpStyle.Each => L.T("Remind me of each one"), CatchUpStyle.Summary => L.T("One summary of what I missed"), _ => L.T("Stay quiet") };
}

public sealed record SmartTimingSettings
{
    public bool HoldWhenAway { get; init; } = true;
    public int AwayMinutes { get; init; } = 5;
    public bool HoldInFullScreen { get; init; } = true;
    public bool CountAwayAsBreak { get; init; } = true;
    public int BreakMinutes { get; init; } = 5;
    public CatchUpStyle CatchUp { get; init; } = CatchUpStyle.Each;

    public static readonly int[] AwayOptions = [2, 5, 10, 15], BreakOptions = [3, 5, 10, 15];
    /// <summary>Full screen has to last this long before reminders are held.</summary>
    public static readonly TimeSpan BusyGrace = TimeSpan.FromSeconds(20);
    /// <summary>After a long hold only reminders this recent are caught up on.</summary>
    public static readonly TimeSpan CatchUpWindow = TimeSpan.FromHours(3);
    /// <summary>They arrive this long after you're back.</summary>
    public static readonly TimeSpan CatchUpDelay = TimeSpan.FromSeconds(60);
}

/// <summary>One reading of what the PC and its user are doing.</summary>
public sealed record PresenceSample(DateTimeOffset Date, TimeSpan Idle, bool IsLocked = false, bool IsAsleep = false, bool IsFullScreen = false);
public sealed record Period(DateTimeOffset Start, DateTimeOffset End);
public sealed record Hold(HoldReason Reason, DateTimeOffset Start, DateTimeOffset End);

/// <summary>Turns samples into holds and breaks.</summary>
public sealed class PresenceTracker
{
    public HoldReason? Reason { get; private set; }
    DateTimeOffset? holdStart, awayStart, lastBreakEnd, firstSample, busySince;

    /// <summary>When the current stretch at the PC began; null while away.</summary>
    public DateTimeOffset? ActiveSince => awayStart is null ? lastBreakEnd ?? firstSample : null;

    public sealed record Changes(bool Hold, Hold? EndedHold, Period? EndedBreak);

    public Changes Update(PresenceSample sample, SmartTimingSettings settings)
    {
        firstSample ??= sample.Date;
        Period? endedBreak = null;
        Hold? endedHold = null;
        var isAway = sample.IsLocked || sample.IsAsleep || sample.Idle >= TimeSpan.FromMinutes(settings.AwayMinutes);
        if (isAway)
        {
            if (awayStart is null) { var lastInput = sample.Date - sample.Idle; awayStart = lastBreakEnd > lastInput ? lastBreakEnd : lastInput; }
        }
        else if (awayStart is { } start)
        {
            awayStart = null;
            if (sample.Date - start >= TimeSpan.FromMinutes(settings.BreakMinutes)) { lastBreakEnd = sample.Date; endedBreak = new(start, sample.Date); }
        }

        busySince = settings.HoldInFullScreen && sample.IsFullScreen ? busySince ?? sample.Date : null;
        HoldReason? reason = isAway && settings.HoldWhenAway ? (sample.IsLocked ? HoldReason.Locked : sample.IsAsleep ? HoldReason.Asleep : HoldReason.Away)
            : busySince is { } since && sample.Date - since >= SmartTimingSettings.BusyGrace ? HoldReason.FullScreen : null;

        // A hold starts when it's noticed: what came due before then was already shown.
        if (Reason is null && reason is not null) holdStart = sample.Date;
        else if (Reason is { } old && reason is null) { endedHold = new(old, holdStart ?? sample.Date, sample.Date); holdStart = null; }
        var changed = Reason != reason;
        Reason = reason;
        return new(changed, endedHold, endedBreak);
    }
}

/// <summary>Reminders from a hold that are on their way.</summary>
public sealed record PendingCatchUp(DateTimeOffset Since, DateTimeOffset Due)
{
    /// <summary>A hold that begins before they've popped up takes them back, so the next catch-up covers them too.</summary>
    public Hold Extend(Hold hold) => hold.Start >= Due ? hold : hold with { Start = Since < hold.Start ? Since : hold.Start };
}

public sealed record CatchUpPlan(List<Occurrence> AutoComplete, List<Occurrence> Missed);

public static class CatchUp
{
    public static CatchUpPlan Plan(IEnumerable<Occurrence> occurrences, Hold? hold, Period? pause, SmartTimingSettings settings)
    {
        var open = occurrences.Where(o => !o.IsResolved).ToList();
        var done = new List<Occurrence>();
        if (settings.CountAwayAsBreak && pause is not null)
            done.AddRange(open.Where(o => o.Reminder.Kind.IsBreak()).Where(o =>
                // Came due while you were away: the break already happened. Or due again too soon after it.
                o.DueDate >= pause.Start && o.DueDate <= pause.End
                || o.Reminder.Schedule.Kind == RepeatKind.Interval && o.DueDate > pause.End
                    && o.DueDate < pause.End.AddMinutes(o.Reminder.IntervalMinutes * 0.75)));
        var missed = new List<Occurrence>();
        if (settings.CatchUp != CatchUpStyle.Quiet && hold is not null)
        {
            var from = hold.End - SmartTimingSettings.CatchUpWindow > hold.Start ? hold.End - SmartTimingSettings.CatchUpWindow : hold.Start;
            missed.AddRange(open.Except(done).Where(o => o.DueDate >= from && o.DueDate < hold.End)
                .GroupBy(o => o.Reminder.Uuid).Select(group => group.MaxBy(o => o.DueDate)!).OrderBy(o => o.DueDate));
        }
        return new(done, missed);
    }

    public static (string Title, string Body) Summary(IReadOnlyList<string> names, HoldReason reason) => (
        reason.IsAway() ? L.T("While you were away") : L.T("Reminders you missed"),
        names.Count switch
        {
            0 => "", 1 => names[0], 2 => L.T("%@ and %@", names[0], names[1]), 3 => L.T("%@, %@ and %@", names[0], names[1], names[2]),
            _ => L.T("%@, %@ and %lld more", names[0], names[1], names.Count - 2),
        });
}
