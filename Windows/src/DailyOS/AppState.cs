using Avalonia.Controls;
using Avalonia.Controls.ApplicationLifetimes;
using Avalonia.Threading;
using DailyOS.Core;

namespace DailyOS;

/// <summary>Everything the screens share, and the one place user actions go through.</summary>
public sealed partial class AppState
{
    public static AppState Current { get; private set; } = null!;
    public static string Version => typeof(AppState).Assembly.GetName().Version is { } v ? $"{v.Major}.{v.Minor}.{v.Build}" : "1.0.0";
    public static string BackupFolder => Path.Combine(Program.DataFolder, "Backups");

    public Store Store { get; }
    public Preferences Prefs { get; }
    /// <summary>Example data in memory, for screenshots: nothing is saved, sent or registered.</summary>
    public bool IsDemo { get; }
    public PopupCenter Popups { get; }
    public DateTimeOffset Now => DateTimeOffset.Now;

    /// <summary>Raised when anything on screen may have changed, and each minute.</summary>
    public event Action? Changed;
    public event Action<string>? Toast;
    bool changeQueued;

    readonly DispatcherTimer minute = new(), presenceTimer = new() { Interval = TimeSpan.FromSeconds(10) };
    readonly PresenceTracker presence = new();
    public HoldReason? Hold => presence.Reason;
    public DateTimeOffset? ActiveSince => presence.ActiveSince;
    public DateTimeOffset? PausedUntil { get; private set; }
    PendingCatchUp? pendingCatchUp;
    bool snoozesWithdrawn = true;
    DateOnly lastDay = Cal.Day(DateTimeOffset.Now);

    public AppState(Store store, Preferences prefs, bool isDemo)
    {
        (Store, Prefs, IsDemo) = (store, prefs, isDemo);
        Current = this;
        L.Use(prefs.Text("language") is { Length: > 0 } language ? language : "system");
        App.ApplyFont();
        Popups = new(this);
        Popups.Due += PopUp;
        store.Changed += () => { Plan(); QueueChange(); };
        prefs.Changed += _ => QueueChange();
        PausedUntil = prefs.Moment("pausedUntil") is { } until && until > Now ? until : null;
    }

    public void QueueChange()
    {
        if (changeQueued) return;
        changeQueued = true;
        Dispatcher.UIThread.Post(() => { changeQueued = false; Changed?.Invoke(); }, DispatcherPriority.Background);
    }

    public void Say(string text) => Toast?.Invoke(text);

    /// <summary>Starts everything that runs in the background.</summary>
    public void Start()
    {
        minute.Tick += (_, _) => EachMinute();
        ArmMinute();
        presenceTimer.Tick += (_, _) => Sample();
        presenceTimer.Start();
        Platform.Current.Changed += () => Dispatcher.UIThread.Post(() => { Sample(); Plan(); QueueChange(); });
        Platform.Current.Start();
        ApplyShortcut();
        ChooseHowToRemind();
        Plan();
        RunAutomaticBackup();
        StartUpdateChecks();
    }

    void ArmMinute()
    {
        minute.Stop();
        minute.Interval = TimeSpan.FromMilliseconds(60_050 - DateTime.Now.TimeOfDay.TotalMilliseconds % 60_000);
        minute.Start();
    }

    void EachMinute()
    {
        ArmMinute();
        if (PausedUntil <= Now) Resume();
        if (Cal.Day(Now) != lastDay) { lastDay = Cal.Day(Now); RunAutomaticBackup(); Plan(); }
        Changed?.Invoke();
    }

    // How reminders behave

    /// <summary>With a report, cards ask for an answer and answers are counted. Without one, reminders only come and go.</summary>
    public bool KeepsReport => Prefs.Flag("keepReport");
    public bool CanAnimate => Prefs.Flag("animationsEnabled") && Platform.Current.ShowsAnimations;

    /// <summary>The first time this version runs: whoever has been answering keeps their ticks and streaks, and
    /// is told once that cards now leave by themselves. For someone new, nothing is counted unless they ask.</summary>
    public void ChooseHowToRemind()
    {
        if (Prefs.Has("keepReport")) return;
        Prefs.Set("keepReport", Store.Logs.Any(l => l.Outcome != LogStatus.Snoozed));
        if (Store.Reminders.Count > 0) Prefs.Set("explainsLeaving", "yes");
    }

    /// <summary>Friends who have the day off. They're back tomorrow.</summary>
    public HashSet<Friend> OffToday => DayNote.Off(Prefs.Text("offToday"), Cal.Day(Now));
    public void SetOff(Friend friend, bool off)
    {
        var friends = OffToday;
        if (off) friends.Add(friend); else friends.Remove(friend);
        Prefs.Set("offToday", DayNote.Off(Cal.Day(Now), friends));
        if (off) Popups.Dismiss(c => c.Reminder is not null && !c.IsPreview && Friends.Of(c.Category) == friend);
        Plan();
    }
    bool IsOff(Reminder reminder, DateOnly day) => day == Cal.Day(Now) && OffToday.Contains(reminder.Who());

    /// <summary>Breaks taken today, noticed by time away or led on screen.</summary>
    public int BreaksToday => DayNote.Breaks(Prefs.Text("breaksToday"), Cal.Day(Now));
    void CountBreak() => Prefs.Set("breaksToday", DayNote.Write(Cal.Day(Now), $"{BreaksToday + 1}"));

    /// <summary>Nothing pops up before this: now, or when a pause ends.</summary>
    public DateTimeOffset Awake => IsPaused ? PausedUntil!.Value : Now;

    /// <summary>What will pop up next, over the coming week.</summary>
    public List<Occurrence> Upcoming(int count)
    {
        if (!Prefs.Flag("notificationsEnabled")) return [];
        var (from, quiet, off, today) = (Awake, Prefs.QuietHours, OffToday, Cal.Day(Now));
        return [.. Store.Occurrences(Now.AddDays(-1), Now.AddDays(Planner.HorizonDays))
            .Where(o => !o.IsResolved && o.DueDate > from && !o.IsSilenced(quiet) && !(Cal.Day(o.DueDate) == today && off.Contains(o.Reminder.Who()))).OrderBy(o => o.DueDate).Take(count)];
    }

    // Planning

    public bool IsPaused => PausedUntil > Now;
    public string? PauseText => !IsPaused ? null : PausedUntil == Cal.Start(Cal.Day(PausedUntil!.Value)) ? L.T("until tomorrow") : L.T("until %@", Fmt.Time(PausedUntil.Value));
    public string? QuietText => Prefs.QuietHours.EndAfter(Now) is { } end ? L.T("Quiet hours until %@", Fmt.Time(end)) : null;

    /// <summary>Plans the coming week's popups again.</summary>
    public void Plan()
    {
        if (!Prefs.Flag("notificationsEnabled")) { Popups.Queue.Clear(); Popups.Arm(); return; }
        if (Hold is not null)
        {
            // Held: take back what's still to come. It's planned again afterwards.
            Popups.Queue.RemoveUpcoming(Now);
            snoozesWithdrawn = true;
            Popups.Arm();
            return;
        }
        var start = IsPaused ? PausedUntil!.Value : Now;
        var planned = Planner.Plan(Store.Reminders, Store.HandledKeys(Now.AddDays(-1)), Prefs.QuietHours, start, IsOff);
        Popups.ReplacePlanned(planned.Select(p => new PopupItem(PopupItem.PlannedId(p.Reminder, p.Date), p.Reminder, p.Date, p.Date)));
        PlanWeekly(start);
        if (snoozesWithdrawn)
        {
            snoozesWithdrawn = false;
            foreach (var log in Store.Logs.Where(l => l.Outcome == LogStatus.Snoozed && l.SnoozedUntil > start))
                Popups.Add(new(PopupItem.SnoozeId(log.ReminderUuid, log.Occurrence), log.ReminderUuid, log.Occurrence, log.SnoozedUntil!.Value));
        }
        Popups.Arm();
    }

    /// <summary>What popups are doing: the next one, or why there are none.</summary>
    public string PopupStatus
    {
        get
        {
            if (!Prefs.Flag("notificationsEnabled")) return L.T("Reminders are off");
            if (PauseText is { } pause) return L.T("Reminders paused %@", pause);
            if (Hold is { } hold) return L.T("Reminders on hold %@", hold.Phrase());
            if (QuietText is { } quiet) return quiet;
            if (Popups.Queue.NextReminder is not { Reminder: { } id } next || Store.Reminder(id) is not { } reminder) return L.T("No popups in the next 7 days");
            var time = Fmt.Time(next.FireDate);
            return L.T("Next popup: %@, %@", reminder.Title, Cal.Day(next.FireDate) == Cal.Day(Now) ? time : $"{Fmt.ShortDate(Cal.Day(next.FireDate))}, {time}");
        }
    }

    // Pausing and quiet hours

    public void PauseFor(PauseOption option)
    {
        PausedUntil = option.End(Now);
        Prefs.Set("pausedUntil", PausedUntil);
        Popups.DismissAll();
        Popups.Queue.Clear();
        snoozesWithdrawn = true;
        Plan();
        Say(PausedUntil == Cal.End(Cal.Day(Now)) ? L.T("Quiet until tomorrow") : L.T("Quiet until %@", Fmt.Time(PausedUntil!.Value)));
    }

    public void Resume()
    {
        PausedUntil = null;
        Prefs.Set("pausedUntil", null);
        Popups.Queue.Clear();
        snoozesWithdrawn = true;
        Plan();
        QueueChange();
    }

    public void TurnOffQuietHours() { Prefs.Set("quietHoursEnabled", false); Plan(); Say(L.T("Quiet hours are off")); }

    // Smart timing

    void Sample()
    {
        var platform = Platform.Current;
        var changes = presence.Update(new(Now, platform.Idle, platform.IsLocked, platform.IsAsleep, platform.IsPresenting), Prefs.SmartTiming);
        if (changes.EndedBreak is not null) CountBreak();
        if (changes.EndedHold is not null || changes.EndedBreak is not null) CatchUpAfter(changes.EndedHold, changes.EndedBreak);
        if (!changes.Hold) return;
        Popups.UpdateVisibility();
        Plan();
        QueueChange();
    }

    /// <summary>After time away: breaks it satisfied are logged as done, and each other reminder that came
    /// due pops up (or one summary does), a minute after you're back.</summary>
    void CatchUpAfter(Hold? ended, Period? pause)
    {
        var hold = ended is null ? null : pendingCatchUp?.Extend(ended) ?? ended;
        if (hold is not null) pendingCatchUp = null;
        var settings = Prefs.SmartTiming;
        var earliest = new[] { hold?.Start, pause?.Start }.OfType<DateTimeOffset>().Min();
        var from = (earliest < Now.AddDays(-1) ? Now.AddDays(-1) : earliest).AddHours(-2);
        var plan = CatchUp.Plan(Store.Occurrences(from, Now.AddHours(4)), hold, pause, settings);
        if (KeepsReport) foreach (var occurrence in plan.AutoComplete) Complete(occurrence.Reminder, occurrence.Date);
        // Without a report nothing is written down, but one that a break just took care of still doesn't come straight after it.
        else foreach (var occurrence in plan.AutoComplete.Where(o => o.DueDate > Now)) Skip(occurrence.Reminder, occurrence.Date);
        var missed = plan.Missed.Where(o => !IsOff(o.Reminder, Cal.Day(Now))).ToList();
        if (hold is null || missed.Count == 0 || IsPaused || !Prefs.Flag("notificationsEnabled")) return;
        var due = Now + SmartTimingSettings.CatchUpDelay;
        pendingCatchUp = new(hold.Start, settings.CatchUp == CatchUpStyle.Each ? due.AddSeconds((missed.Count - 1) * 2) : due);
        if (settings.CatchUp == CatchUpStyle.Each)
            foreach (var (occurrence, index) in missed.Select((o, i) => (o, i)))
                Popups.Add(new(PopupItem.SnoozeId(occurrence.Reminder.Uuid, occurrence.Date), occurrence.Reminder.Uuid, occurrence.Date, due.AddSeconds(index * 2)));
        else
        {
            var (title, body) = CatchUp.Summary([.. missed.Select(o => o.Reminder.Title)], hold.Reason);
            Popups.Add(new(PopupItem.CatchUpId, null, Now, due, title, body));
        }
    }

    // Popups

    void PopUp(List<PopupItem> items)
    {
        if (Hold is not null || IsPaused || !Prefs.Flag("notificationsEnabled")) return;
        ReminderSound? sound = null;
        foreach (var item in items)
        {
            if (item.Id == PopupItem.WeeklyId)
            {
                Prefs.Set("lastWeeklySummary", Now);
                if (Weekly() is { IsEmpty: false } week && Popups.Present(WeeklyCard(week))) sound ??= DefaultSound;
            }
            else if (item.Reminder is { } id)
            {
                if (Store.Reminder(id) is { IsEnabled: true } reminder && !IsOff(reminder, Cal.Day(Now)) && !Store.IsResolved(id, item.Occurrence) && Popups.Present(CardFor(reminder, item.Occurrence))) sound ??= reminder.SoundKind;
            }
            else if (Popups.Present(new() { Occurrence = item.Occurrence, Title = item.Title, Body = item.Body, Category = ReminderCategory.MentalWellness, Animation = Style(DefaultAnimation) })) sound ??= DefaultSound;
        }
        if (sound is { } chime) Play(chime); // One sound, however many arrive together.
        Plan();
        QueueChange();
    }

    PopupCard CardFor(Reminder reminder, DateTimeOffset occurrence) => new()
    {
        Reminder = reminder.Uuid, Occurrence = occurrence, Title = reminder.Title, Body = reminder.PopupText, Category = reminder.Kind,
        SnoozeMinutes = reminder.SnoozeMinutes, Animation = Style(reminder.AnimationKind), WaitsForAnswer = reminder.WaitsForAnswer,
    };

    PopupCard WeeklyCard(WeeklySummary week) => new() { Occurrence = Now, Title = L.T("Your week"), Category = ReminderCategory.Productivity, Weekly = week, Animation = Style(DefaultAnimation) };

    public ReminderSound DefaultSound => Kinds.Parse(Prefs.Text("defaultSound"), ReminderSound.Glass);
    public AlertAnimation DefaultAnimation => Kinds.Parse(Prefs.Text("defaultAnimation"), AlertAnimation.Gentle);
    AlertAnimation Style(AlertAnimation animation) => CanAnimate ? animation : AlertAnimation.None;
    public void Play(ReminderSound sound) { if (Prefs.Flag("soundsEnabled")) Chimes.Play(sound, Prefs.Amount("soundVolume")); }

    public void Preview(bool quietly = false)
    {
        Popups.Present(new()
        {
            Occurrence = Now, Title = L.T("Drink a glass of water"), Body = KeepsReport ? L.T("Reminders look like this. Answer, or let them go.") : L.T("Reminders look like this. They leave by themselves."),
            Category = ReminderCategory.Hydration, Animation = Style(DefaultAnimation), IsPreview = true,
        });
        if (!quietly) Play(NewDraft(ReminderCategory.Hydration).Sound);
    }

    /// <summary>Calls a reminder's card up now, just to see it.</summary>
    public void ShowNow(Reminder reminder) { Popups.Dismiss(c => c.IsPreview); Popups.Present(CardFor(reminder, Now) with { IsPreview = true }); Play(reminder.SoundKind); }

    public void Answer(PopupCard card, LogStatus status, int? minutes = null)
    {
        Popups.Dismiss(card);
        if (card.IsPreview || card.Reminder is not { } id || Store.Reminder(id) is not { } reminder) return;
        if (status == LogStatus.Completed) Complete(reminder, card.Occurrence);
        else if (status == LogStatus.Skipped) Skip(reminder, card.Occurrence);
        else Snooze(reminder, card.Occurrence, minutes);
    }

    // Answering reminders

    void Withdraw(Reminder reminder, DateTimeOffset occurrence) => Popups.Withdraw(reminder.Uuid, occurrence);
    public void Complete(Reminder reminder, DateTimeOffset occurrence) { Withdraw(reminder, occurrence); Store.Record(LogStatus.Completed, reminder, occurrence); }
    public void Skip(Reminder reminder, DateTimeOffset occurrence) { Withdraw(reminder, occurrence); Store.Record(LogStatus.Skipped, reminder, occurrence); }
    public void Undo(Reminder reminder, DateTimeOffset occurrence) { Withdraw(reminder, occurrence); Store.ClearLog(reminder, occurrence); }

    public void Snooze(Reminder reminder, DateTimeOffset occurrence, int? minutes = null)
    {
        var length = Math.Max(minutes ?? reminder.SnoozeMinutes, 1);
        var until = Now.AddMinutes(length);
        Withdraw(reminder, occurrence);
        Store.Record(LogStatus.Snoozed, reminder, occurrence, until);
        if (!Prefs.Flag("notificationsEnabled")) return;
        if (!IsPaused || until > PausedUntil) Popups.Add(new(PopupItem.SnoozeId(reminder.Uuid, occurrence), reminder.Uuid, occurrence, until));
        Say(L.T("Snoozed for %@", Fmt.Duration(length)));
    }

    /// <summary>Moves one that's still to come, or that's here, to later than it was.</summary>
    public void Postpone(Occurrence occurrence, int minutes)
    {
        var from = occurrence.DueDate > Now ? occurrence.DueDate : Now;
        var until = from.AddMinutes(minutes);
        Withdraw(occurrence.Reminder, occurrence.Date);
        Store.Record(LogStatus.Snoozed, occurrence.Reminder, occurrence.Date, until);
        if (Prefs.Flag("notificationsEnabled") && (!IsPaused || until > PausedUntil)) Popups.Add(new(PopupItem.SnoozeId(occurrence.Reminder.Uuid, occurrence.Date), occurrence.Reminder.Uuid, occurrence.Date, until));
        Say(L.T("Moved to %@", Fmt.Time(until)));
    }

    public void SkipNext(Occurrence occurrence) { Skip(occurrence.Reminder, occurrence.Date); Say(L.T("Skipped the one at %@", Fmt.Time(occurrence.DueDate))); }

    public void Toggle(Occurrence occurrence)
    { if (occurrence.IsDone) Undo(occurrence.Reminder, occurrence.Date); else if (occurrence.CanAct(Now)) Complete(occurrence.Reminder, occurrence.Date); }

    public ReminderDraft NewDraft(ReminderCategory? category = null, DateOnly? day = null)
    {
        var draft = new ReminderDraft(category ?? Kinds.Parse(Prefs.Text("defaultCategory"), ReminderCategory.Hydration), day ?? Cal.Day(Now), Now);
        (draft.SnoozeMinutes, draft.DefaultSound, draft.Animation) = (Math.Max(Prefs.Number("defaultSnoozeMinutes"), 1), DefaultSound, DefaultAnimation);
        draft.Sound = draft.UsualSound(draft.Category);
        return draft;
    }

    public void Delete(Reminder reminder) { Popups.Queue.RemoveAll(reminder.Uuid); Popups.Dismiss(c => c.Reminder == reminder.Uuid); Store.Delete(reminder); Say(L.T("Reminder deleted")); }

    public void Duplicate(Reminder reminder)
    {
        var draft = new ReminderDraft(reminder);
        var title = L.T("%@ copy", draft.Title);
        draft.Title = title.Length > ReminderDraft.TitleLimit ? title[..ReminderDraft.TitleLimit] : title;
        Store.Save(draft, null);
        Say(L.T("Reminder duplicated"));
    }

    public void AddRecommended()
    { var added = Store.Add(Template.Recommended, NewDraft()); Say(added == 0 ? L.T("Recommended reminders are already added") : L.T("Added %lld reminders", added)); }

    // The weekly summary

    public WeeklySummary Weekly()
    {
        var from = Cal.Start(Cal.Day(Now).AddDays(-15));
        return WeeklySummary.Make(Store.Reminders, Store.Logs.Where(l => l.Occurrence >= from), Store.Habits.Where(h => !h.IsArchived).Select(h => (h.Name, Store.Progress(h).CurrentStreak(Cal.Day(Now)))), Now);
    }

    void PlanWeekly(DateTimeOffset start)
    {
        Popups.Queue.RemoveWithPrefix(PopupItem.WeeklyId);
        if (!Prefs.Flag("weeklySummary") || !KeepsReport || IsDemo) return;
        // A new install starts with next week's.
        if (Prefs.Moment("lastWeeklySummary") is not { } last) Prefs.Set("lastWeeklySummary", last = Now);
        var fire = Prefs.WeeklySchedule.NextFire(start, last, Prefs.QuietHours);
        Popups.Queue.Add(new(PopupItem.WeeklyId, null, fire, fire));
    }

    public void ShowWeeklyNow() { if (Weekly() is { IsEmpty: false } week) Popups.Present(WeeklyCard(week)); else Say(L.T("There's nothing to sum up yet")); }

    // Backups

    public Archive MakeBackup() => Store.MakeArchive(Prefs.Exportable(), Version);

    public void RunAutomaticBackup()
    {
        if (IsDemo || !Prefs.Flag("automaticBackups")) return;
        try { AutoBackup.RunIfDue(BackupFolder, MakeBackup(), Cal.Day(Now)); } catch (Exception error) when (error is IOException or UnauthorizedAccessException) { } // Tried again tomorrow.
    }

    // Windows

    public MainWindow? Window { get; private set; }

    /// <summary>Brings the main window forward, opening it if it was closed.</summary>
    public void ShowWindow(string? page = null)
    {
        if (Window is null)
        {
            Window = new MainWindow(this);
            Window.Closed += (_, _) => Window = null;
        }
        if (page is not null) Window.Go(page);
        Window.Show();
        if (Window.WindowState == WindowState.Minimized) Window.WindowState = WindowState.Normal;
        Window.Activate();
    }

    public TrayPanel? Panel { get; private set; }
    public void TogglePanel()
    {
        if (Panel is not null) { Panel.Close(); return; }
        if (DateTimeOffset.Now - panelClosed < TimeSpan.FromMilliseconds(300)) return; // The click that closed it.
        Panel = new TrayPanel(this);
        Panel.Closed += (_, _) => { Panel = null; panelClosed = DateTimeOffset.Now; };
        Panel.Open();
    }
    DateTimeOffset panelClosed;

    public bool ShortcutTaken { get; private set; }
    public string ShortcutText => Prefs.Text("windowsShortcut") is { Length: > 0 } text ? text : Shortcut.Standard;
    public void ApplyShortcut()
    {
        if (IsDemo) return;
        var enabled = Prefs.Text("windowsShortcutOff") == "";
        ShortcutTaken = !Platform.Current.RegisterHotKey(enabled ? ShortcutText : null, () => Dispatcher.UIThread.Post(TogglePanel));
    }

    public void Quit() => (Avalonia.Application.Current?.ApplicationLifetime as IClassicDesktopStyleApplicationLifetime)?.Shutdown();
}
