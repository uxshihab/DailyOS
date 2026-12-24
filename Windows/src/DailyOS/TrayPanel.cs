using Avalonia;
using Avalonia.Controls;
using Avalonia.Input;
using Avalonia.Layout;
using Avalonia.Media;
using DailyOS.Core;
using FluentIcons.Common;

namespace DailyOS;

/// <summary>What opens from the tray icon: today's progress, how long until the next reminder,
/// the rest of the day, and quick habit check-ins.</summary>
public sealed class TrayPanel : Window
{
    readonly AppState app;

    public TrayPanel(AppState app)
    {
        this.app = app;
        (Title, Width, SizeToContent, WindowDecorations, ShowInTaskbar, Topmost, CanResize) = ("DailyOS", 384, SizeToContent.Height, WindowDecorations.None, false, true, false);
        (Background, TransparencyLevelHint) = (Brushes.Transparent, [WindowTransparencyLevel.Transparent]);
        Build();
        app.Changed += Build;
        Closed += (_, _) => app.Changed -= Build;
        Deactivated += (_, _) => { if (!menuOpen) Close(); };
        SizeChanged += (_, _) => Place();
        KeyDown += (_, e) => { if (e.Key == Key.Escape) Close(); };
    }

    bool menuOpen;

    public void Open() { Show(); Place(); Activate(); }

    void Place()
    {
        var (x, y) = Platform.Current.Pointer;
        if ((Screens.ScreenFromPoint(new PixelPoint(x, y)) ?? Screens.Primary) is not { } screen) return;
        MaxHeight = screen.WorkingArea.Height / screen.Scaling;
        var size = PixelSize.FromSize(ClientSize, RenderScaling);
        // By the taskbar's corner, wherever the taskbar is.
        var (area, bounds) = (screen.WorkingArea, screen.Bounds);
        Position = new(area.X > bounds.X ? area.X : area.Right - size.Width, area.Y > bounds.Y ? area.Y : area.Bottom - size.Height);
    }

    void Go(string? page) { Close(); app.ShowWindow(page); }

    void Build()
    {
        var now = app.Now;
        var today = Cal.Day(now);
        var quiet = app.Prefs.QuietHours;
        var all = app.Store.Occurrences(today);
        var status = DayStatus.Of(all, quiet, now);
        var queue = all.Where(o => !o.IsResolved && o.DueDate > now).OrderBy(o => o.DueDate).ToList();
        var next = queue.FirstOrDefault(o => !o.IsSilenced(quiet)) ?? queue.FirstOrDefault();
        var later = queue.Where(o => o != next).ToList();

        var title = status.Total == 0 ? L.T("No reminders today") : status.IsAllDone ? L.T("All %lld done", status.Total) : L.T("%lld of %lld done", status.Completed, status.Total);
        var ring = Ring.With(status.Progress, 48, 5, Ui.Accent, Ui.Text(Fmt.Percent(status.Progress), 11, FontWeight.Bold));
        if (status.Total == 0) ring.Opacity = 0.4;
        var header = Ui.Bar(null, Ui.Col(3, Ui.Text(title, 20, FontWeight.Bold), Ui.Caption(Fmt.LongDate(today)), app.IsPaused ? null : Presence.Line(app)), ring);

        var body = Ui.Col(18, Parts.Stopped(app), app.Store.Reminders.Count == 0 ? Welcome() : next is not null ? NextCard(next, now, quiet) : AllClear(status));
        if (later.Count > 0)
        {
            var rows = Ui.Col(2, Ui.Head(L.T("Later today"), 13));
            foreach (var o in later.Take(3))
                rows.Children.Add(new Border { Padding = new(0, 4), Background = Brushes.Transparent, Child = Ui.Bar(Ui.Tile(o.Reminder.Kind, 28), Ui.Text(o.Reminder.Title, 13), Ui.Row(5, Parts.Moon(app, o), Ui.Caption(Fmt.Time(o.DueDate))), 10) });
            if (later.Count > 3) rows.Children.Add(More(L.T("%lld more today", later.Count - 3), "today"));
            body.Children.Add(rows);
        }
        var habits = app.Store.Habits.Where(h => !h.IsArchived).Select(h => (Habit: h, Progress: app.Store.Progress(h))).Where(h => h.Progress.IsScheduled(today)).ToList();
        if (habits.Count > 0)
            body.Children.Add(Ui.Col(8, Ui.Bar(null, Ui.Head(L.T("Habits"), 13), Ui.Caption(L.T("%lld of %lld", habits.Count(h => h.Progress.IsComplete(today)), habits.Count))),
                Ui.Tiled(150, 8, habits.Take(4).Select(h => HabitChip(h.Habit, h.Progress, today))), habits.Count > 4 ? More(L.T("%lld more habits", habits.Count - 4), "habits") : null));

        var pause = Ui.IconButton(app.IsPaused ? Symbol.PlayCircle : Symbol.PauseCircle, app.IsPaused ? L.T("Reminders are paused") : L.T("Pause reminders"), () => { }, 30, app.IsPaused ? Ui.AccentFill : Ui.Secondary);
        pause.Click += (_, _) => OpenMenu(pause, app.PauseEntries());
        var gear = Ui.IconButton(Symbol.Settings, L.T("Settings and Quit"), () => { }, 30);
        gear.Click += (_, _) => OpenMenu(gear, [new(L.T("Settings…"), () => Go("settings"), Symbol.Settings), Ui.MenuEntry.Divider, new(L.T("Quit DailyOS"), app.Quit, Symbol.Power)]);
        var footer = Ui.Bar(Ui.Button(L.T("New Reminder"), () => { Go(null); app.Window!.EditReminder(null, app.NewDraft()); }, Ui.Kind.Quiet, Symbol.Add, 30), new Panel(), Ui.Row(2, Ui.Button(L.T("Open DailyOS"), () => Go(null), Ui.Kind.Quiet, height: 30), pause, gear));

        var dock = new DockPanel();
        var top = new Border { Padding = new(20, 18, 20, 14), Child = header };
        var bottom = new Border { Padding = new(12, 9), Background = Ui.Subtle, Child = footer };
        DockPanel.SetDock(top, Dock.Top);
        DockPanel.SetDock(bottom, Dock.Bottom);
        dock.Children.AddRange([top, bottom, new ScrollViewer { Content = new Border { Padding = new(16, 2, 16, 18), Child = body } }]);
        Content = new Border { Margin = new(12), CornerRadius = new(12), ClipToBounds = true, Background = Ui.Page, BorderBrush = Ui.CardLine, BorderThickness = new(1), Child = dock };
    }

    public void OpenMenu(Control at, IEnumerable<Ui.MenuEntry> entries)
    {
        var menu = Ui.Menu(entries);
        menu.Placement = PlacementMode.TopEdgeAlignedRight;
        menuOpen = true;
        menu.Closed += (_, _) => menuOpen = false;
        menu.ShowAt(at);
    }

    Control More(string text, string page) => Ui.Tap(Ui.Text(text, 12, FontWeight.Medium, Ui.AccentFill), () => Go(page), name: text);

    Control NextCard(Occurrence o, DateTimeOffset now, QuietHours quiet)
    {
        var acts = o.CanAct(now);
        var time = Fmt.Time(o.DueDate);
        Control countdown = o.IsSilenced(quiet) ? Ui.Row(5, Ui.Icon(Symbol.WeatherMoon, 14, Ui.Secondary, true), Ui.Text(L.T("Quiet hours"), 13, FontWeight.SemiBold, Ui.Secondary)) : Ui.Text(Fmt.Countdown(now, o.DueDate), 17, FontWeight.Bold);
        var row = Ui.Bar(Ui.Tile(o.Reminder.Kind, 44), Ui.Col(2, Ui.Text(o.Reminder.Title, 15, FontWeight.SemiBold, wrap: true, lines: 2), Ui.Caption(o.SnoozedUntil is null ? L.T("Up next · %@", time) : L.T("Snoozed until %@", time))), countdown);
        // Done, Snooze and Skip come with the popup when it's due; one that was due before and is snoozed has them here.
        return Glow.Card(Glow.For(o.Reminder.Kind, acts ? 1 : 0.5), Ui.Col(14, row, acts ? PopupWindow.Actions(app, o.Reminder.SnoozeMinutes, 36, null, () => app.Complete(o.Reminder, o.Date), m => app.Snooze(o.Reminder, o.Date, m), () => app.Skip(o.Reminder, o.Date)) : null), 18, 14);
    }

    static Control AllClear(DayStatus status) => Glow.Card(status.IsAllDone ? Glow.For(ReminderCategory.Nutrition, 0.6) : Glow.Brand(0.6),
        Ui.Bar(Ui.Icon(status.Total == 0 ? Symbol.Calendar : status.IsAllDone ? Symbol.CheckmarkCircle : Symbol.WeatherMoon, 28, status.IsAllDone ? Ui.Green : Ui.Secondary, true),
            Ui.Col(2, Ui.Head(status.Total == 0 ? L.T("Nothing scheduled today") : status.IsAllDone ? L.T("All done for today") : L.T("No more reminders today"), 15), Ui.Caption(status.Total == 0 ? L.T("Enjoy the free day.") : L.T("%lld of %lld reminders completed.", status.Completed, status.Total))), null), 18, 18);

    Control Welcome() => Ui.Col(9, Ui.Head(L.T("Welcome to DailyOS"), 15), Ui.Text(L.T("Add a starter set of reminders for water, breaks, posture and rest, or create your own."), 13, color: Ui.Secondary, wrap: true),
        Ui.Row(8, Ui.Button(L.T("Add Recommended"), app.AddRecommended, Ui.Kind.Primary, Symbol.Sparkle), Ui.Button(L.T("Create Your Own"), () => { Go(null); app.Window!.EditReminder(null, app.NewDraft()); })));

    Control HabitChip(Habit habit, HabitProgress progress, DateOnly today)
    {
        var (count, done) = (progress.Count(today), progress.IsComplete(today));
        var tint = Ui.Fill(Ui.Of(habit.Tint));
        var counts = habit.TargetCount > 1 && !done;
        var chip = Ui.Tap(Ui.Bar(new Border { Width = 24, Height = 24, CornerRadius = new(12), Background = done ? tint : Ui.Fill(Ui.Of(habit.Tint), 0.15), Child = Ui.Icon(Ui.IconOf(habit.SymbolName), 14, done ? Brushes.White : tint, true) }, Ui.Text(habit.Name, 12, FontWeight.Medium),
                done ? Ui.Icon(Symbol.Checkmark, 14, tint, true) : counts ? Ui.Caption($"{L.N(count)}/{L.N(habit.TargetCount)}") : null, 8), () => { if (counts) app.Store.SetCount(habit, today, count + 1); else app.Store.Toggle(habit, today); },
            counts ? L.T("Add one %@", habit.UnitLabel) : done ? L.T("Mark as not done") : L.T("Mark as done"), $"{habit.Name}, {(done ? L.T("done") : L.T("%lld of %lld", count, habit.TargetCount))}");
        (chip.Padding, chip.CornerRadius, chip.Background, chip.BorderBrush, chip.BorderThickness) = (new(10, 9), new(10), Ui.CardFill, Ui.CardLine, new(1));
        return chip;
    }
}
