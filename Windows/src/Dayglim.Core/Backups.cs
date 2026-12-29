using System.Text;
using System.Text.Json;

namespace Dayglim.Core;

public sealed record ExistingKeys(HashSet<Guid> Reminders, HashSet<Guid> Habits, HashSet<string> Logs, HashSet<string> Entries);
public sealed record RestoreOptions(bool Replace = false, bool IncludeHistory = true, bool IncludeSettings = false);

/// <summary>What restoring a backup would do, worked out before anything changes.</summary>
public sealed class RestorePlan
{
    public bool ErasesExisting { get; private init; }
    public List<Reminder> Reminders { get; } = [];
    public List<Habit> Habits { get; } = [];
    public List<ReminderLog> Logs { get; } = [];
    public List<HabitEntry> Entries { get; } = [];
    public Dictionary<string, JsonElement> Preferences { get; private init; } = [];
    public int KeptItems { get; private set; }
    public int KeptHistory { get; private set; }
    public bool IsEmpty => Reminders.Count + Habits.Count + Logs.Count + Entries.Count + Preferences.Count == 0;

    public static RestorePlan Make(Archive archive, ExistingKeys existing, RestoreOptions options)
    {
        var plan = new RestorePlan { ErasesExisting = options.Replace, Preferences = options.IncludeSettings ? archive.Preferences : [] };
        var current = options.Replace ? new ExistingKeys([], [], [], []) : existing;
        var reminders = current.Reminders.ToHashSet();
        var habits = current.Habits.ToHashSet();
        foreach (var r in archive.Reminders) if (reminders.Add(r.Uuid)) plan.Reminders.Add(r); else if (current.Reminders.Contains(r.Uuid)) plan.KeptItems++;
        foreach (var h in archive.Habits) if (habits.Add(h.Uuid)) plan.Habits.Add(h); else if (current.Habits.Contains(h.Uuid)) plan.KeptItems++;
        if (!options.IncludeHistory) return plan;
        var logs = current.Logs.ToHashSet();
        var entries = current.Entries.ToHashSet();
        foreach (var l in archive.Logs) if (logs.Add(l.Key)) plan.Logs.Add(l); else if (current.Logs.Contains(l.Key)) plan.KeptHistory++;
        // A check-in needs its habit, from the backup or already here.
        foreach (var e in archive.HabitEntries.Where(e => e.Count > 0 && habits.Contains(e.HabitUuid)))
            if (entries.Add(e.Key)) plan.Entries.Add(e); else if (current.Entries.Contains(e.Key)) plan.KeptHistory++;
        return plan;
    }

    public string Summary(ExistingKeys existing)
    {
        static string ReminderCount(int n) => n == 1 ? L.T("1 reminder") : L.T("%lld reminders", n);
        static string HabitCount(int n) => n == 1 ? L.T("1 habit") : L.T("%lld habits", n);
        static string Join(List<string> parts) => parts.Count switch { 0 => "", 1 => parts[0], _ => L.T("%@ and %@", string.Join(", ", parts[..^1]), parts[^1]) };
        List<string> parts = [];
        if (Reminders.Count > 0) parts.Add(ReminderCount(Reminders.Count));
        if (Habits.Count > 0) parts.Add(HabitCount(Habits.Count));
        var history = Logs.Count + Entries.Count;
        if (history > 0) parts.Add(history == 1 ? L.T("1 history entry") : L.T("%lld history entries", history));
        var list = Join(parts);
        if (ErasesExisting)
        {
            List<string> now = [];
            if (existing.Reminders.Count > 0) now.Add(ReminderCount(existing.Reminders.Count));
            if (existing.Habits.Count > 0) now.Add(HabitCount(existing.Habits.Count));
            var restored = list == "" ? L.T("nothing") : list;
            return now.Count == 0 ? L.T("Restores %@.", restored) : L.T("Replaces your %@ and their history with %@.", Join(now), restored);
        }
        if (list == "" && Preferences.Count > 0) return L.T("Restores settings only: this PC already has everything else in the backup.");
        var text = list == "" ? L.T("Nothing to add: this PC already has everything in the backup.") : L.T("Adds %@.", list);
        if (KeptItems > 0 && list != "") text += " " + (KeptItems == 1 ? L.T("1 item is already here and won't change.") : L.T("%lld items are already here and won't change.", KeptItems));
        if (Preferences.Count > 0) text += " " + L.T("Settings are restored too.");
        return text;
    }
}

public enum ExportRange { Week, Month, Quarter, Year, All }

/// <summary>History as spreadsheets, with the same columns as on the Mac.</summary>
public static class HistoryCsv
{
    public static string Title(this ExportRange range) => range switch
    { ExportRange.Week => L.T("Last 7 days"), ExportRange.Month => L.T("Last 30 days"), ExportRange.Quarter => L.T("Last 90 days"), ExportRange.Year => L.T("Last 12 months"), _ => L.T("All time") };

    public static DateTimeOffset? Start(this ExportRange range, DateTimeOffset now) => range switch
    {
        ExportRange.Week => Cal.Start(Cal.Day(now).AddDays(-6)), ExportRange.Month => Cal.Start(Cal.Day(now).AddDays(-29)),
        ExportRange.Quarter => Cal.Start(Cal.Day(now).AddDays(-89)), ExportRange.Year => Cal.Start(Cal.Day(now).AddYears(-1)), _ => null,
    };

    public static string Reminders(IEnumerable<ReminderLog> logs, DateTimeOffset? from, DateTimeOffset through) => Document(
        ["Date", "Time", "Reminder", "Category", "Status", "Snoozed Until", "Logged At"],
        logs.Where(l => l.Occurrence <= through && (from is null || l.Occurrence >= from)).OrderBy(l => l.Occurrence).ThenBy(l => l.Title, StringComparer.Ordinal)
            .Select(l => new[] { Date(l.Occurrence), Time(l.Occurrence), l.Title, l.Kind.ExportName(), l.Outcome switch { LogStatus.Completed => "Done", LogStatus.Skipped => "Skipped", _ => "Snoozed" },
                l.SnoozedUntil is { } until ? $"{Date(until)} {Time(until)}" : "", $"{Date(l.LoggedAt)} {Time(l.LoggedAt)}" }));

    public static string Habits(IEnumerable<HabitEntry> entries, IEnumerable<Habit> habits, DateTimeOffset? from, DateTimeOffset through)
    {
        var byId = habits.ToDictionary(h => h.Uuid);
        return Document(["Date", "Habit", "Count", "Target", "Unit", "Goal Met"],
            entries.Where(e => e.Count > 0 && e.Day <= through && (from is null || e.Day >= from) && byId.ContainsKey(e.HabitUuid))
                .OrderBy(e => e.Day).ThenBy(e => byId[e.HabitUuid].Name, StringComparer.Ordinal)
                .Select(e => (e, byId[e.HabitUuid])).Select(x => new[] { Date(x.e.Day), x.Item2.Name, $"{x.e.Count}", $"{x.Item2.Goal}", x.Item2.Unit, x.e.Count >= x.Item2.Goal ? "Yes" : "No" }));
    }

    /// <summary>Starts with a mark that tells Excel the text is UTF-8.</summary>
    static string Document(string[] header, IEnumerable<string[]> rows) => "\uFEFF" + string.Concat(rows.Prepend(header).Select(row => string.Join(",", row.Select(Escape)) + "\n"));

    /// <summary>Text that a spreadsheet would run as a formula gets an apostrophe.</summary>
    public static string Escape(string field)
    {
        var value = field.Length > 0 && "=+-@\t\r".Contains(field[0]) ? "'" + field : field;
        return value.AsSpan().IndexOfAny(",\"\n\r") < 0 ? value : "\"" + value.Replace("\"", "\"\"") + "\"";
    }

    static string Date(DateTimeOffset moment) => Cal.Local(moment).ToString("yyyy-MM-dd", System.Globalization.CultureInfo.InvariantCulture);
    static string Time(DateTimeOffset moment) => Cal.Local(moment).ToString("HH:mm", System.Globalization.CultureInfo.InvariantCulture);
}

/// <summary>One backup a day in Dayglim's own folder, for the last two weeks.</summary>
public static class AutoBackup
{
    public const int KeepDays = 14;
    /// <summary>Backups made before 1.3.0 have the app's old name. They're listed, and cleared away, like the rest.</summary>
    static readonly (string App, string Ending)[] names = [("Dayglim", Archive.Extension), ("DailyOS", Archive.OldExtension)];
    static string Name(DateOnly day) => $"{names[0].App} {day:yyyy-MM-dd}.{names[0].Ending}";

    public static List<(string Path, DateOnly Day)> List(string folder) => !Directory.Exists(folder) ? [] :
        [.. names.SelectMany(name => Directory.EnumerateFiles(folder, $"{name.App} *.{name.Ending}")
                .Select(path => (path, ok: DateOnly.TryParseExact(Path.GetFileNameWithoutExtension(path)[(name.App.Length + 1)..], "yyyy-MM-dd", out var day), day)))
            .Where(f => f.ok).Select(f => (f.path, f.day)).OrderByDescending(f => f.day)];

    /// <summary>Makes today's backup if there isn't one, and lets go of the oldest.</summary>
    public static bool RunIfDue(string folder, Archive archive, DateOnly today)
    {
        if (archive.IsEmpty || List(folder).Any(f => f.Day == today)) return false;
        Directory.CreateDirectory(folder);
        Store.WriteSafely(Path.Combine(folder, Name(today)), archive.Encode());
        foreach (var (path, _) in List(folder).Skip(KeepDays)) File.Delete(path);
        return true;
    }
}
