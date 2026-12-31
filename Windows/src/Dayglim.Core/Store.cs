namespace Dayglim.Core;

/// <summary>
/// Everything Dayglim knows, in one readable file. Each change is written to a new file that
/// then takes the old one's place, so a crash or power cut can't leave half a file behind.
/// </summary>
public sealed class Store
{
    readonly string? path;
    readonly Archive data;
    /// <summary>Raised after every change.</summary>
    public event Action? Changed;
    /// <summary>Set when the file couldn't be read; it was kept aside, not overwritten.</summary>
    public string? Problem { get; private set; }

    /// <summary>The app's folder. Before 1.3.0 it was called DailyOS: what's in there moves along the first time,
    /// or stays where it is and is used there if something has it open.</summary>
    public static string FolderIn(string roaming)
    {
        var (folder, old) = (Path.Combine(roaming, "Dayglim"), Path.Combine(roaming, "DailyOS"));
        if (Directory.Exists(folder) || !Directory.Exists(old)) return folder;
        try { Directory.Move(old, folder); return folder; }
        catch (Exception error) when (error is IOException or UnauthorizedAccessException) { return old; }
    }

    /// <summary>The Store's copy of Dayglim keeps its data in a folder of its own. The first time, it takes along
    /// what the copy from the website left behind, which stays where it is.</summary>
    public static string FolderForStore(string own, string roaming)
    {
        var folder = Path.Combine(own, "Dayglim");
        if (Directory.Exists(folder)) return folder;
        if (new[] { "Dayglim", "DailyOS" }.Select(name => Path.Combine(roaming, name)).FirstOrDefault(Directory.Exists) is not { } from) return folder;
        var half = folder + ".part"; // So that a copy that was cut short isn't taken for all of it.
        try
        {
            if (Directory.Exists(half)) Directory.Delete(half, recursive: true);
            foreach (var file in Directory.EnumerateFiles(from, "*", SearchOption.AllDirectories))
            {
                var to = Path.Combine(half, Path.GetRelativePath(from, file));
                Directory.CreateDirectory(Path.GetDirectoryName(to)!);
                File.Copy(file, to);
            }
            if (Directory.Exists(half)) Directory.Move(half, folder);
        }
        catch (Exception error) when (error is IOException or UnauthorizedAccessException) { }
        return folder;
    }

    public Store(string? path = null)
    {
        this.path = path;
        data = Load();
    }

    Archive Load()
    {
        if (path is null || !File.Exists(path)) return new();
        try { return Archive.Decode(File.ReadAllText(path)); }
        catch (Exception error)
        {
            var aside = $"{path}.{DateTime.Now:yyyyMMdd-HHmmss}.damaged";
            try { File.Copy(path, aside); } catch (IOException) { }
            Problem = L.T("Dayglim couldn't read its data, so it started fresh. The old file was kept as %@. (%@)", Path.GetFileName(aside), error.Message);
            return new();
        }
    }

    public IReadOnlyList<Reminder> Reminders => [.. data.Reminders.OrderBy(r => r.CreatedAt)];
    public IReadOnlyList<Habit> Habits => [.. data.Habits.OrderBy(h => h.SortOrder).ThenBy(h => h.CreatedAt)];
    public IReadOnlyList<ReminderLog> Logs => data.Logs;
    public IReadOnlyList<HabitEntry> Entries => data.HabitEntries;
    public bool IsEmpty => data.IsEmpty;
    public Reminder? Reminder(Guid id) => data.Reminders.Find(r => r.Uuid == id);
    public Habit? Habit(Guid id) => data.Habits.Find(h => h.Uuid == id);

    bool saveFailed;
    public void Commit()
    {
        if (path is not null)
        {
            try
            {
                Directory.CreateDirectory(Path.GetDirectoryName(path)!);
                WriteSafely(path, data.Encode());
                if (saveFailed) (saveFailed, Problem) = (false, null);
            }
            catch (Exception error) when (error is IOException or UnauthorizedAccessException)
            {
                (saveFailed, Problem) = (true, L.T("Dayglim couldn't save your latest change. It tries again with the next one. (%@)", error.Message));
            }
        }
        Changed?.Invoke();
    }

    public static void WriteSafely(string path, string text)
    {
        var next = path + ".new";
        using (var file = new FileStream(next, FileMode.Create, FileAccess.Write))
        {
            using var writer = new StreamWriter(file, leaveOpen: true);
            writer.Write(text);
            writer.Flush();
            file.Flush(flushToDisk: true);
        }
        for (var attempt = 1; ; attempt++)
            try { File.Move(next, path, overwrite: true); return; }
            // An antivirus or a sync app may be reading the file for a moment.
            catch (Exception error) when (attempt < 8 && error is (IOException or UnauthorizedAccessException)) { Thread.Sleep(attempt * 15); }
    }

    // Reminders

    public Reminder Save(ReminderDraft draft, Reminder? editing)
    {
        var target = editing ?? new Reminder();
        draft.WriteTo(target);
        if (editing is null) data.Reminders.Add(target);
        Commit();
        return target;
    }

    public void Delete(Reminder reminder) { data.Reminders.Remove(reminder); Commit(); }
    public void SetEnabled(Reminder reminder, bool enabled) { reminder.IsEnabled = enabled; reminder.UpdatedAt = DateTimeOffset.Now; Commit(); }

    /// <summary>Adds the templates that aren't there yet, in either language. Returns how many were added.</summary>
    public int Add(IEnumerable<Template> templates, ReminderDraft defaults)
    {
        var added = 0;
        foreach (var template in templates.Where(t => !data.Reminders.Exists(r => t.Matches(r.Title))).ToList())
        {
            var draft = new ReminderDraft { Schedule = new() { StartDate = Cal.Day(DateTimeOffset.Now) }, SnoozeMinutes = defaults.SnoozeMinutes, DefaultSound = defaults.DefaultSound, Animation = defaults.Animation };
            draft.Apply(template);
            draft.Sound = draft.UsualSound(template.Category);
            var reminder = new Reminder { CreatedAt = DateTimeOffset.Now.AddMilliseconds(added) };
            draft.WriteTo(reminder);
            data.Reminders.Add(reminder);
            added++;
        }
        if (added > 0) Commit();
        return added;
    }

    // History

    ReminderLog? Log(Guid reminder, DateTimeOffset occurrence) => data.Logs.Find(l => l.ReminderUuid == reminder && Math.Abs((l.Occurrence - occurrence).TotalSeconds) <= 30);

    public void Record(LogStatus status, Reminder reminder, DateTimeOffset occurrence, DateTimeOffset? snoozedUntil = null)
    {
        var log = Log(reminder.Uuid, occurrence);
        if (log is null) data.Logs.Add(log = new() { ReminderUuid = reminder.Uuid, Title = reminder.Title, Category = reminder.Category, Occurrence = occurrence });
        (log.Outcome, log.LoggedAt, log.SnoozedUntil) = (status, DateTimeOffset.Now, status == LogStatus.Snoozed ? snoozedUntil : null);
        Commit();
    }

    public void ClearLog(Reminder reminder, DateTimeOffset occurrence)
    { if (Log(reminder.Uuid, occurrence) is { } log) { data.Logs.Remove(log); Commit(); } }

    public bool IsResolved(Guid reminder, DateTimeOffset occurrence) => Log(reminder, occurrence) is { Outcome: not LogStatus.Snoozed };

    public HashSet<string> HandledKeys(DateTimeOffset from) => [.. data.Logs.Where(l => l.Occurrence >= from).Select(l => l.Key)];

    public List<Occurrence> Occurrences(DateTimeOffset start, DateTimeOffset end)
    {
        var index = new Dictionary<string, ReminderLog>();
        foreach (var log in data.Logs) if (log.Occurrence >= start && log.Occurrence < end) index[log.Key] = log;
        return [.. data.Reminders.Where(r => r.IsEnabled)
            .SelectMany(r => r.Schedule.Between(start, end).Select(date => new Occurrence(r, date, index.GetValueOrDefault(OccurrenceKey.Make(r.Uuid, date)))))
            .OrderBy(o => o.Date).ThenBy(o => o.Reminder.Title, StringComparer.CurrentCulture)];
    }

    public List<Occurrence> Occurrences(DateOnly day) => Occurrences(Cal.Start(day), Cal.End(day));

    // Habits

    public HabitProgress Progress(Habit habit)
    {
        var counts = new Dictionary<DateOnly, int>();
        foreach (var entry in data.HabitEntries) if (entry.HabitUuid == habit.Uuid) counts[entry.Date] = counts.GetValueOrDefault(entry.Date) + entry.Count;
        return new(habit, counts);
    }

    public Habit Save(HabitDraft draft, Habit? editing)
    {
        var target = editing ?? new Habit { SortOrder = data.Habits.Select(h => h.SortOrder).DefaultIfEmpty(-1).Max() + 1 };
        draft.WriteTo(target);
        if (editing is null) data.Habits.Add(target);
        Commit();
        return target;
    }

    public void Delete(Habit habit) { data.Habits.Remove(habit); data.HabitEntries.RemoveAll(e => e.HabitUuid == habit.Uuid); Commit(); }
    public void SetArchived(Habit habit, bool archived) { habit.IsArchived = archived; Commit(); }

    public void SetCount(Habit habit, DateOnly day, int count)
    {
        data.HabitEntries.RemoveAll(e => e.HabitUuid == habit.Uuid && e.Date == day);
        if (Math.Clamp(count, 0, 99) is > 0 and var value) data.HabitEntries.Add(new() { HabitUuid = habit.Uuid, Day = Cal.Start(day), Count = value });
        Commit();
    }

    /// <summary>Marks the day complete, or clears it if it already was.</summary>
    public void Toggle(Habit habit, DateOnly day) => SetCount(habit, day, Progress(habit).IsComplete(day) ? 0 : habit.Goal);

    // Backup

    public Archive MakeArchive(Dictionary<string, System.Text.Json.JsonElement> preferences, string version) => new()
    { AppVersion = version, Reminders = data.Reminders, Logs = data.Logs, Habits = data.Habits, HabitEntries = data.HabitEntries, Preferences = preferences };

    public ExistingKeys Existing() => new([.. data.Reminders.Select(r => r.Uuid)], [.. data.Habits.Select(h => h.Uuid)], [.. data.Logs.Select(l => l.Key)], [.. data.HabitEntries.Select(e => e.Key)]);

    public void Restore(RestorePlan plan)
    {
        if (plan.ErasesExisting) { data.Reminders.Clear(); data.Logs.Clear(); data.Habits.Clear(); data.HabitEntries.Clear(); }
        data.Reminders.AddRange(plan.Reminders); data.Habits.AddRange(plan.Habits); data.Logs.AddRange(plan.Logs); data.HabitEntries.AddRange(plan.Entries);
        Commit();
    }

    public void EraseAll() { data.Reminders.Clear(); data.Logs.Clear(); data.Habits.Clear(); data.HabitEntries.Clear(); Commit(); }

    /// <summary>Four weeks of example history, for screenshots and trying things out.</summary>
    public void AddSamples(DateTimeOffset now)
    {
        var random = new Random(2026);
        var first = Cal.Day(now).AddDays(-28);
        string[] titles = ["Drink a glass of water", "20-20-20 eye break", "Stand up and stretch", "Take a short walk", "Breakfast", "Lunch break", "Dinner", "Wind down", "Take vitamins", "Plan your day", "Review and wrap up", "Mindful breathing", "Gratitude journal"];
        foreach (var title in titles)
        {
            var draft = new ReminderDraft { Schedule = new() { StartDate = first } };
            draft.Apply(Template.All.First(t => t.TitleKey == title));
            var reminder = new Reminder { CreatedAt = Cal.Start(first).AddSeconds(data.Reminders.Count) };
            draft.WriteTo(reminder);
            data.Reminders.Add(reminder);
            foreach (var date in reminder.Schedule.Between(Cal.Start(first), now))
            {
                var roll = random.Next(100);
                if (roll >= 86) continue;
                data.Logs.Add(new() { ReminderUuid = reminder.Uuid, Title = reminder.Title, Category = reminder.Category, Occurrence = date, Outcome = roll < 74 ? LogStatus.Completed : LogStatus.Skipped, LoggedAt = date.AddMinutes(random.Next(13)) });
            }
        }
        (string Name, string Symbol, HabitColor Color, int Target, string Unit, int[] Days)[] habits =
        [
            ("Drink 8 glasses", "drop.fill", HabitColor.Blue, 8, "glasses", [1, 2, 3, 4, 5, 6, 7]), ("Morning walk", "figure.walk", HabitColor.Green, 1, "", [1, 2, 3, 4, 5, 6, 7]),
            ("Read 20 minutes", "book.fill", HabitColor.Orange, 1, "", [1, 2, 3, 4, 5, 6, 7]), ("Meditate", "figure.mind.and.body", HabitColor.Purple, 1, "", [1, 2, 3, 4, 5, 6, 7]),
            ("Strength training", "dumbbell.fill", HabitColor.Red, 1, "", [2, 4, 6]),
        ];
        foreach (var (name, symbol, color, target, unit, days) in habits)
        {
            var habit = new Habit { SortOrder = data.Habits.Count, CreatedAt = Cal.Start(first) };
            new HabitDraft { Name = L.T(name), SymbolName = symbol, Color = color, TargetCount = target, Unit = unit == "" ? "" : L.T(unit), Days = [.. days] }.WriteTo(habit);
            data.Habits.Add(habit);
            foreach (var day in Cal.Days(first, 29).Where(d => habit.Weekdays.Contains(Cal.Weekday(d))))
            {
                var roll = random.Next(100);
                var count = day == Cal.Day(now) ? (target > 1 ? target / 2 : roll < 50 ? 1 : 0) : roll < 80 ? target : roll < 90 && target > 1 ? target / 2 : 0;
                if (count > 0) data.HabitEntries.Add(new() { HabitUuid = habit.Uuid, Day = Cal.Start(day), Count = count });
            }
        }
        Commit();
    }
}
