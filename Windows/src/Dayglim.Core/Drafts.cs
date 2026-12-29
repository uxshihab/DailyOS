namespace Dayglim.Core;

/// <summary>A ready-made reminder. Its title is a text key, so it can be recognised in either language.</summary>
public sealed record Template(ReminderCategory Category, string TitleKey, string NotesKey, Schedule Schedule)
{
    public string Title => L.T(TitleKey);
    public string Notes => L.T(NotesKey);
    public bool Matches(string title) => title == TitleKey || title == L.Bangla(TitleKey);

    static Template At(ReminderCategory category, string title, string notes, int hour, int minute = 0, RepeatKind kind = RepeatKind.Daily) =>
        new(category, title, notes, new Schedule { Kind = kind, MinuteOfDay = hour * 60 + minute });
    static Template Every(ReminderCategory category, string title, string notes, int minutes, int from, int until, IReadOnlySet<int>? days = null) =>
        new(category, title, notes, new Schedule { Kind = RepeatKind.Interval, IntervalMinutes = minutes, WindowStart = from * 60, WindowEnd = until * 60, CustomWeekdays = days ?? Weekdays.All });

    public static readonly Template[] All =
    [
        Every(ReminderCategory.Hydration, "Drink a glass of water", "Small sips add up — aim for 8 glasses today.", 60, 9, 18),
        At(ReminderCategory.Hydration, "Morning water", "Start the day with a full glass.", 7, 30),
        At(ReminderCategory.Hydration, "Refill your bottle", "Top up your water bottle for the afternoon.", 13),
        Every(ReminderCategory.EyeCare, "20-20-20 eye break", "Look 20 feet away for 20 seconds.", 60, 9, 17, Weekdays.Work),
        At(ReminderCategory.EyeCare, "Blink and rest your eyes", "Close your eyes for a minute and relax.", 15, 0, RepeatKind.Weekdays),
        Every(ReminderCategory.PhysicalHealth, "Stand up and stretch", "Roll your shoulders and stretch your back.", 90, 9, 18, Weekdays.Work),
        At(ReminderCategory.PhysicalHealth, "Take a short walk", "A 10-minute walk after lunch.", 12, 45),
        Every(ReminderCategory.PhysicalHealth, "Posture check", "Feet flat, shoulders relaxed, screen at eye level.", 120, 10, 16, Weekdays.Work),
        At(ReminderCategory.Nutrition, "Breakfast", "Something with protein to start the day.", 8),
        At(ReminderCategory.Nutrition, "Lunch break", "Step away from your desk to eat.", 12, 30),
        At(ReminderCategory.Nutrition, "Healthy snack", "Fruit, nuts or yoghurt.", 16),
        At(ReminderCategory.Nutrition, "Dinner", "A balanced evening meal.", 19),
        At(ReminderCategory.Sleep, "Wind down", "Dim the lights and put screens away.", 22),
        At(ReminderCategory.Sleep, "Lights out", "Time for bed to keep a steady rhythm.", 22, 45),
        At(ReminderCategory.PersonalCare, "Take vitamins", "With a glass of water.", 8, 30),
        At(ReminderCategory.PersonalCare, "Evening skincare", "Cleanse and moisturise.", 21, 30),
        At(ReminderCategory.PersonalCare, "Brush and floss", "Two minutes, then floss.", 22, 15),
        At(ReminderCategory.Productivity, "Plan your day", "Pick the three things that matter most.", 9, 0, RepeatKind.Weekdays),
        At(ReminderCategory.Productivity, "Deep focus block", "Silence notifications and work on one thing.", 10, 0, RepeatKind.Weekdays),
        At(ReminderCategory.Productivity, "Review and wrap up", "Note what's done and what's next.", 17, 30, RepeatKind.Weekdays),
        At(ReminderCategory.MentalWellness, "Mindful breathing", "Five slow breaths: in for 4, out for 6.", 14),
        At(ReminderCategory.MentalWellness, "Step outside", "Get some daylight and fresh air.", 11),
        At(ReminderCategory.MentalWellness, "Gratitude journal", "Write down three good things from today.", 21),
    ];

    public static IEnumerable<Template> For(ReminderCategory category) => All.Where(t => t.Category == category);
    static readonly string[] starters = ["Drink a glass of water", "20-20-20 eye break", "Stand up and stretch", "Lunch break", "Mindful breathing", "Wind down"];
    /// <summary>The gentle set offered to start with.</summary>
    public static IReadOnlyList<Template> Recommended { get; } = [.. starters.Select(title => All.First(t => t.TitleKey == title))];
}

/// <summary>An editable copy of a reminder, with its validation.</summary>
public sealed class ReminderDraft
{
    public const int TitleLimit = 80;
    public static readonly int[] SnoozeOptions = [5, 10, 15, 20, 30, 60];
    public string Title = "", Notes = "";
    ReminderCategory category = ReminderCategory.Hydration;
    /// <summary>Changing it changes the sound too, unless another one was picked.</summary>
    public ReminderCategory Category
    {
        get => category;
        set { var usual = Sound == UsualSound(category); category = value; if (usual) Sound = UsualSound(value); }
    }
    public Schedule Schedule = new();
    public bool IsEnabled = true, WaitsForAnswer;
    public int SnoozeMinutes = 10;
    public ReminderSound Sound = ReminderSound.Bottle;
    /// <summary>The default sound from Settings.</summary>
    public ReminderSound DefaultSound = ReminderSound.Glass;
    public AlertAnimation Animation = AlertAnimation.Gentle;

    public ReminderDraft() { }

    /// <summary>The next whole hour, starting on `day`.</summary>
    public ReminderDraft(ReminderCategory category, DateOnly day, DateTimeOffset now)
    { Category = category; Schedule = new() { StartDate = day, MinuteOfDay = Math.Min(Cal.Local(now).Hour + 1, 23) * 60 }; }

    public ReminderDraft(Reminder reminder)
    {
        (Title, Notes, Category, Schedule) = (reminder.Title, reminder.Notes, reminder.Kind, reminder.Schedule);
        WaitsForAnswer = reminder.WaitsForAnswer;
        (IsEnabled, SnoozeMinutes, Sound, Animation) = (reminder.IsEnabled, reminder.SnoozeMinutes, reminder.SoundKind, reminder.AnimationKind);
    }

    /// <summary>A friend's own sound, or the default. Whoever chose no sound gets none.</summary>
    public ReminderSound UsualSound(ReminderCategory category) => DefaultSound == ReminderSound.None ? ReminderSound.None : Friends.Of(category).OwnSound() ?? DefaultSound;

    public void Apply(Template template)
    { (Title, Notes, Category) = (template.Title, template.Notes, template.Category); Schedule = template.Schedule with { StartDate = Schedule.StartDate }; }

    public void WriteTo(Reminder reminder)
    {
        (reminder.Title, reminder.Notes, reminder.Category, reminder.Schedule) = (Title.Trim(), Notes.Trim(), Category.Raw(), Schedule);
        (reminder.IsEnabled, reminder.SnoozeMinutes, reminder.Sound, reminder.Animation) = (IsEnabled, SnoozeMinutes, Sound.Raw(), Animation.Raw());
        reminder.WaitsForAnswer = WaitsForAnswer;
        reminder.UpdatedAt = DateTimeOffset.Now;
    }

    public IEnumerable<string> TitleIssues()
    {
        if (Title.Trim().Length == 0) yield return L.T("Give your reminder a title.");
        if (Title.Trim().Length > TitleLimit) yield return L.T("Keep the title under %lld characters.", TitleLimit);
    }

    public IEnumerable<string> ScheduleIssues(DateTimeOffset now, bool checkPast = true)
    {
        if (Schedule.Kind is RepeatKind.Custom or RepeatKind.Interval && Schedule.CustomWeekdays.Count == 0) yield return L.T("Choose at least one day.");
        if (Schedule.Kind == RepeatKind.Interval)
        {
            if (Schedule.IntervalMinutes < Schedule.MinimumInterval) yield return L.T("Choose an interval of at least %lld minutes.", Schedule.MinimumInterval);
            if (Schedule.WindowEnd <= Schedule.WindowStart) yield return L.T("The end time must be after the start time.");
            else if (Schedule.OccurrencesPerDay > Schedule.MaximumDailyOccurrences)
                yield return L.T("That's more than %lld alerts a day. Increase the interval or shorten the window.", Schedule.MaximumDailyOccurrences);
        }
        if (Schedule.Kind == RepeatKind.Once && checkPast && IsEnabled && Cal.At(Schedule.StartDate, Schedule.MinuteOfDay) < now) yield return L.T("This date and time has already passed.");
    }

    public bool IsValid(DateTimeOffset now, bool checkPast = true) => !TitleIssues().Any() && !ScheduleIssues(now, checkPast).Any();
}

public sealed class HabitDraft
{
    public const int NameLimit = 60, MaximumTarget = 20;
    public static readonly string[] SymbolOptions =
    [
        "checkmark.circle.fill", "drop.fill", "figure.walk", "figure.run", "dumbbell.fill", "bicycle", "figure.mind.and.body", "heart.fill",
        "bed.double.fill", "moon.stars.fill", "sun.max.fill", "leaf.fill", "carrot.fill", "fork.knife", "cup.and.saucer.fill", "pills.fill",
        "book.fill", "pencil", "music.note", "brain.head.profile", "eye.fill", "sparkles", "timer", "hand.raised.fill",
    ];
    public string Name = "", SymbolName = "checkmark.circle.fill", Unit = "";
    public HabitColor Color = HabitColor.Blue;
    public int TargetCount = 1;
    public HashSet<int> Days = [.. Weekdays.All];

    public HabitDraft() { }
    public HabitDraft(Habit habit) => (Name, SymbolName, Unit, Color, TargetCount, Days) = (habit.Name, habit.SymbolName, habit.Unit, habit.Tint, habit.TargetCount, [.. habit.Weekdays]);

    public void WriteTo(Habit habit) => (habit.Name, habit.SymbolName, habit.Unit, habit.Color, habit.TargetCount, habit.Weekdays) =
        (Name.Trim(), SymbolName, Unit.Trim(), Color.Raw(), TargetCount, [.. Days.Order()]);

    public IEnumerable<string> Issues()
    {
        if (Name.Trim().Length == 0) yield return L.T("Give your habit a name.");
        if (Name.Trim().Length > NameLimit) yield return L.T("Keep the name under %lld characters.", NameLimit);
        if (Days.Count == 0) yield return L.T("Choose at least one day.");
        if (TargetCount is < 1 or > MaximumTarget) yield return L.T("Choose a daily goal between 1 and 20.");
    }
}
