using System.Text.Json;
using System.Text.Json.Serialization;

namespace Dayglim.Core;

// These are the records of a Dayglim backup, with the Mac app's property names, so one file
// holds the PC's data, a backup and what moves between a Mac and a PC.

public sealed class Reminder
{
    public Guid Uuid { get; set; } = Guid.NewGuid();
    public string Title { get; set; } = "";
    public string Notes { get; set; } = "";
    public string Category { get; set; } = "hydration";
    public string RepeatKind { get; set; } = "daily";
    public DateTimeOffset StartDate { get; set; } = DateTimeOffset.Now;
    public int Hour { get; set; } = 9;
    public int Minute { get; set; }
    public List<int> Weekdays { get; set; } = [1, 2, 3, 4, 5, 6, 7];
    public int IntervalMinutes { get; set; } = 60;
    public int WindowStartMinutes { get; set; } = 540;
    public int WindowEndMinutes { get; set; } = 1080;
    public bool IsEnabled { get; set; } = true;
    public int SnoozeMinutes { get; set; } = 10;
    public string Sound { get; set; } = "glass";
    public string Animation { get; set; } = "gentle";
    /// <summary>Its card stays on screen until it's answered, for what mustn't be missed.</summary>
    public bool WaitsForAnswer { get; set; }
    public DateTimeOffset CreatedAt { get; set; } = DateTimeOffset.Now;
    public DateTimeOffset UpdatedAt { get; set; } = DateTimeOffset.Now;

    [JsonIgnore] public ReminderCategory Kind => Kinds.Parse(Category, ReminderCategory.Hydration);
    [JsonIgnore] public ReminderSound SoundKind => Kinds.Sound(Sound, ReminderSound.System);
    [JsonIgnore] public AlertAnimation AnimationKind => Kinds.Parse(Animation, AlertAnimation.Gentle);
    [JsonIgnore] public string PopupText => string.IsNullOrWhiteSpace(Notes) ? Kind.Nudge() : Notes;

    [JsonIgnore]
    public Schedule Schedule
    {
        get => new()
        {
            Kind = Kinds.Parse(RepeatKind, Core.RepeatKind.Daily), StartDate = Cal.Day(StartDate), MinuteOfDay = Hour * 60 + Minute,
            CustomWeekdays = Weekdays.ToHashSet(), IntervalMinutes = IntervalMinutes, WindowStart = WindowStartMinutes, WindowEnd = WindowEndMinutes,
        };
        set
        {
            RepeatKind = value.Kind.Raw(); StartDate = Cal.Start(value.StartDate); Hour = value.MinuteOfDay / 60; Minute = value.MinuteOfDay % 60;
            Weekdays = [.. value.CustomWeekdays.Order()]; IntervalMinutes = value.IntervalMinutes; WindowStartMinutes = value.WindowStart; WindowEndMinutes = value.WindowEnd;
        }
    }
}

/// <summary>What was done with one occurrence. Title and category are copies, so history outlives the reminder.</summary>
public sealed class ReminderLog
{
    public Guid Uuid { get; set; } = Guid.NewGuid();
    [JsonPropertyName("reminderUUID")] public Guid ReminderUuid { get; set; }
    public string Title { get; set; } = "";
    public string Category { get; set; } = "hydration";
    public DateTimeOffset Occurrence { get; set; }
    public string Status { get; set; } = "completed";
    public DateTimeOffset LoggedAt { get; set; } = DateTimeOffset.Now;
    public DateTimeOffset? SnoozedUntil { get; set; }

    [JsonIgnore] public LogStatus Outcome { get => Kinds.Parse(Status, LogStatus.Completed); set => Status = value.Raw(); }
    [JsonIgnore] public ReminderCategory Kind => Kinds.Parse(Category, ReminderCategory.Hydration);
    [JsonIgnore] public string Key => OccurrenceKey.Make(ReminderUuid, Occurrence);
}

public sealed class Habit
{
    public Guid Uuid { get; set; } = Guid.NewGuid();
    public string Name { get; set; } = "";
    /// <summary>The Mac app's symbol name; the PC shows its closest icon.</summary>
    public string SymbolName { get; set; } = "checkmark.circle.fill";
    public string Color { get; set; } = "blue";
    public int TargetCount { get; set; } = 1;
    public string Unit { get; set; } = "";
    public List<int> Weekdays { get; set; } = [1, 2, 3, 4, 5, 6, 7];
    public DateTimeOffset CreatedAt { get; set; } = DateTimeOffset.Now;
    public int SortOrder { get; set; }
    public bool IsArchived { get; set; }

    [JsonIgnore] public HabitColor Tint => Kinds.Parse(Color, HabitColor.Blue);
    [JsonIgnore] public int Goal => Math.Max(TargetCount, 1);
    [JsonIgnore] public string UnitLabel => Unit != "" ? Unit : TargetCount == 1 ? L.T("time") : L.T("times");
}

public sealed class HabitEntry
{
    [JsonPropertyName("habitUUID")] public Guid HabitUuid { get; set; }
    public DateTimeOffset Day { get; set; }
    public int Count { get; set; }

    [JsonIgnore] public DateOnly Date => Cal.Day(Day);
    [JsonIgnore] public string Key => $"{HabitUuid}|{Date:yyyy-MM-dd}";
}

public sealed class Archive
{
    /// <summary>What the file says it is. Unchanged since the app was called DailyOS, so every version reads it.</summary>
    public const string FormatName = "DailyOS Backup";
    public const string Extension = "dayglimbackup", OldExtension = "dailyosbackup";
    public const int CurrentVersion = 1;

    public string Format { get; set; } = FormatName;
    public int Version { get; set; } = CurrentVersion;
    public DateTimeOffset Created { get; set; } = DateTimeOffset.Now;
    public string AppVersion { get; set; } = "";
    public List<Reminder> Reminders { get; set; } = [];
    public List<ReminderLog> Logs { get; set; } = [];
    public List<Habit> Habits { get; set; } = [];
    public List<HabitEntry> HabitEntries { get; set; } = [];
    public Dictionary<string, JsonElement> Preferences { get; set; } = [];

    [JsonIgnore] public bool IsEmpty => Reminders.Count == 0 && Habits.Count == 0 && Logs.Count == 0 && HabitEntries.Count == 0;
    [JsonIgnore] public int HistoryCount => Logs.Count + HabitEntries.Count;
    [JsonIgnore] public (DateOnly First, DateOnly Last)? HistoryRange
    {
        get
        {
            var days = Logs.Select(l => Cal.Day(l.Occurrence)).Concat(HabitEntries.Select(e => e.Date)).ToList();
            return days.Count == 0 ? null : (days.Min(), days.Max());
        }
    }

    static readonly JsonSerializerOptions options = new()
    {
        PropertyNamingPolicy = JsonNamingPolicy.CamelCase, WriteIndented = true, Encoder = System.Text.Encodings.Web.JavaScriptEncoder.UnsafeRelaxedJsonEscaping,
        DefaultIgnoreCondition = JsonIgnoreCondition.WhenWritingNull, Converters = { new MacDate(), new MacGuid() },
    };

    public string Encode() => JsonSerializer.Serialize(this, options);

    /// <summary>Reads a backup, telling apart "not a backup", "from a newer Dayglim" and "damaged".</summary>
    public static Archive Decode(string text)
    {
        int version;
        try
        {
            using var header = JsonDocument.Parse(text);
            if (!header.RootElement.TryGetProperty("format", out var format) || format.GetString() != FormatName) throw new BackupException(BackupProblem.NotABackup);
            version = header.RootElement.TryGetProperty("version", out var number) && number.TryGetInt32(out var value) ? value : 0;
        }
        catch (Exception error) when (error is JsonException or InvalidOperationException) { throw new BackupException(BackupProblem.NotABackup); }
        if (version < 1) throw new BackupException(BackupProblem.Damaged);
        if (version > CurrentVersion) throw new BackupException(BackupProblem.NewerVersion);
        try { return JsonSerializer.Deserialize<Archive>(text, options) ?? throw new BackupException(BackupProblem.Damaged); }
        catch (JsonException) { throw new BackupException(BackupProblem.Damaged); }
    }

    /// <summary>Whole seconds in UTC: the only form the Mac app reads.</summary>
    sealed class MacDate : JsonConverter<DateTimeOffset>
    {
        public override DateTimeOffset Read(ref Utf8JsonReader reader, Type type, JsonSerializerOptions options) => reader.TryGetDateTimeOffset(out var value) ? value : throw new JsonException();
        public override void Write(Utf8JsonWriter writer, DateTimeOffset value, JsonSerializerOptions options) => writer.WriteStringValue(value.UtcDateTime.ToString("yyyy-MM-dd'T'HH:mm:ss'Z'", System.Globalization.CultureInfo.InvariantCulture));
    }

    sealed class MacGuid : JsonConverter<Guid>
    {
        public override Guid Read(ref Utf8JsonReader reader, Type type, JsonSerializerOptions options) => Guid.TryParse(reader.GetString(), out var value) ? value : throw new JsonException();
        public override void Write(Utf8JsonWriter writer, Guid value, JsonSerializerOptions options) => writer.WriteStringValue(value.ToString().ToUpperInvariant());
    }
}

public enum BackupProblem { NotABackup, NewerVersion, Damaged }

public sealed class BackupException(BackupProblem problem) : Exception(Text(problem))
{
    public BackupProblem Problem => problem;
    public string Suggestion => problem switch
    {
        BackupProblem.NotABackup => L.T("Choose a file ending in .%@, made with Back Up Now or by automatic backups.", Archive.Extension),
        BackupProblem.NewerVersion => L.T("Update Dayglim, then try again."),
        _ => L.T("Try another backup, such as one of the automatic daily backups."),
    };
    static string Text(BackupProblem problem) => problem switch
    {
        BackupProblem.NotABackup => L.T("This file isn't a Dayglim backup."),
        BackupProblem.NewerVersion => L.T("This backup was made by a newer version of Dayglim."),
        _ => L.T("This backup is damaged and can't be read."),
    };
}

/// <summary>One scheduled time of a reminder, with what was done about it.</summary>
public sealed record Occurrence(Reminder Reminder, DateTimeOffset Date, ReminderLog? Log)
{
    public string Key => OccurrenceKey.Make(Reminder.Uuid, Date);
    public bool IsDone => Log?.Outcome == LogStatus.Completed;
    public bool IsSkipped => Log?.Outcome == LogStatus.Skipped;
    public bool IsResolved => IsDone || IsSkipped;
    public DateTimeOffset? SnoozedUntil => Log?.Outcome == LogStatus.Snoozed ? Log.SnoozedUntil : null;
    public DateTimeOffset DueDate => SnoozedUntil ?? Date;

    /// <summary>Done, Snooze and Skip start at its time, never before.</summary>
    public bool CanAct(DateTimeOffset now) => Date <= now;
    public bool IsOverdue(DateTimeOffset now) => !IsResolved && Date < now && (SnoozedUntil is not { } until || until < now);
    /// <summary>Due in quiet hours, so it's listed but doesn't pop up. A snooze was asked for, so it does.</summary>
    public bool IsSilenced(QuietHours quiet) => SnoozedUntil is null && quiet.Contains(Date);
}
