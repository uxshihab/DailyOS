using Avalonia;
using Avalonia.Controls;
using Avalonia.Input;
using Avalonia.Layout;
using Avalonia.Media;
using DailyOS.Core;
using FluentIcons.Common;

namespace DailyOS;

/// <summary>Pieces that several pages share.</summary>
public static class Parts
{
    /// <summary>Said when reminders are switched off altogether.</summary>
    public static Control? TurnedOff(AppState app) => app.Prefs.Flag("notificationsEnabled") ? null
        : Ui.Card(Ui.Bar(Ui.Icon(Symbol.AlertOff, 24, Ui.AccentFill, true), Ui.Col(1, Ui.Head(L.T("Reminders are turned off"), 13), Ui.Caption(L.T("No popups for now"))), Ui.Button(L.T("Turn On"), () => { app.Prefs.Set("notificationsEnabled", true); app.Plan(); }, height: 28)), 13);

    /// <summary>A moon beside a reminder that's due in quiet hours: it's listed, but won't pop up.</summary>
    public static Control? Moon(AppState app, Occurrence occurrence)
    {
        if (occurrence.IsResolved || !occurrence.IsSilenced(app.Prefs.QuietHours)) return null;
        var icon = Ui.Icon(Symbol.WeatherMoon, 12, Ui.Secondary, true);
        ToolTip.SetTip(icon, L.T("In quiet hours, so it won't pop up"));
        return icon;
    }

    /// <summary>What can be done with one occurrence. Ticks are for those who keep a report, and only once its time has come.</summary>
    public static IEnumerable<Ui.MenuEntry> Entries(AppState app, Occurrence o)
    {
        yield return new($"{o.Reminder.Title}, {Fmt.Time(o.DueDate)}");
        yield return Ui.MenuEntry.Divider;
        var came = o.CanAct(app.Now);
        if (o.IsResolved && (app.KeepsReport || !came)) yield return new(came ? L.T("Clear the answer") : L.T("Bring it back"), () => app.Undo(o.Reminder, o.Date), Symbol.ArrowUndo);
        if (came && app.KeepsReport)
        {
            if (!o.IsDone) yield return new(L.T("Mark as Done"), () => app.Complete(o.Reminder, o.Date), Symbol.Checkmark);
            if (!o.IsResolved) yield return new(L.T("Skip"), () => app.Skip(o.Reminder, o.Date), Symbol.FastForward);
        }
        if (!came && !o.IsResolved)
        {
            foreach (var minutes in new[] { 10, 30, 60 }) yield return new(L.T("%@ later", Fmt.Duration(minutes)), () => app.Postpone(o, minutes), Symbol.Clock);
            yield return new(L.T("Skip this one"), () => app.SkipNext(o), Symbol.ArrowRight);
        }
        yield return new(L.T("Edit Reminder…"), () => { app.ShowWindow(); app.Window!.EditReminder(o.Reminder, new(o.Reminder)); }, Symbol.Edit);
        yield return new(L.T("Switch Off"), () => app.Store.SetEnabled(o.Reminder, false), Symbol.AlertOff);
    }

    /// <summary>Text that gets smaller rather than being cut off, where there's little room.</summary>
    public static Control Fitting(TextBlock text) { text.TextTrimming = TextTrimming.None; return new Viewbox { StretchDirection = StretchDirection.DownOnly, Stretch = Stretch.Uniform, HorizontalAlignment = HorizontalAlignment.Left, Child = text }; }

    public static Control Stat(string title, string value, string caption, Symbol icon, IBrush tint) =>
        Ui.Card(Ui.Col(5, Ui.Row(6, Ui.Icon(icon, 15, tint, true), Ui.Text(title, 12, FontWeight.Medium, Ui.Secondary)), Ui.Text(value, 25, FontWeight.SemiBold), Ui.Caption(caption, Ui.Tertiary)), 16);

    public static T OnDoubleClick<T>(this T control, Action action) where T : Control { control.DoubleTapped += (_, e) => { e.Handled = true; action(); }; return control; }
}

public sealed class HabitsPage(AppState app) : Page(app)
{
    bool showsArchived;

    protected override Control Build()
    {
        var active = App.Store.Habits.Where(h => !h.IsArchived).ToList();
        var archived = App.Store.Habits.Where(h => h.IsArchived).ToList();
        var progress = active.ToDictionary(h => h, App.Store.Progress);
        var due = active.Where(h => progress[h].IsScheduled(Today)).ToList();
        var column = Ui.Col(18, Ui.Header(L.T("Habits"), due.Count == 0 ? L.T("Small routines, repeated, become who you are.") : L.T("%lld of %lld done today", due.Count(h => progress[h].IsComplete(Today)), due.Count),
            Ui.Button(L.T("New Habit"), () => Window.EditHabit(null), Ui.Kind.Primary, Symbol.Add, 34)));
        if (active.Count == 0)
            column.Children.Add(Ui.Card(Ui.Empty(Symbol.CheckmarkCircle, L.T("No habits yet"), L.T("Track routines like a morning walk, reading or meditation and build streaks over time."), Ui.Button(L.T("Create Your First Habit"), () => Window.EditHabit(null), Ui.Kind.Primary)), 24));
        else
        {
            var week = Cal.Days(Cal.StartOfWeek(Today, Fmt.FirstWeekday), 7).ToList();
            column.Children.Add(Ui.Card(Ui.Col(14, Ui.Section(L.T("This Week"), L.T("Share of scheduled habits completed each day")), Ui.Columns(0, [.. week.Select(day =>
            {
                var rates = progress.Values.Where(p => p.IsScheduled(day)).Select(p => p.Ratio(day)).DefaultIfEmpty(0).Average();
                var item = Ui.Col(8, Ui.Text(Fmt.WeekdayName(Cal.Weekday(day)), 12, FontWeight.Medium, day == Today ? Ui.AccentFill : Ui.Secondary),
                    Ring.With(day > Today ? 0 : rates, 42, 5, rates >= 1 ? Ui.Hex(0x2FBF55) : Ui.Accent, Ui.Text(L.N(day.Day), 12, day == Today ? FontWeight.Bold : FontWeight.Medium)));
                foreach (var child in item.Children) child.HorizontalAlignment = HorizontalAlignment.Center;
                if (day > Today) item.Opacity = 0.45;
                return (Control)item;
            })]))));
            column.Children.Add(Ui.Tiled(300, 14, active.Select(h => HabitCard(h, progress[h], week))));
        }
        if (archived.Count > 0)
        {
            var toggle = Ui.Tap(Ui.Bar(Ui.Icon(showsArchived ? Symbol.ChevronDown : Symbol.ChevronRight, 14, Ui.Secondary), Ui.Head(L.T("Archived (%lld)", archived.Count)), null, 8), () => { showsArchived = !showsArchived; Refresh(); }, name: L.T("Archived (%lld)", archived.Count));
            column.Children.Add(Ui.Card(Ui.Col(10, [toggle, .. !showsArchived ? [] : archived.Select(h => (Control)Ui.Bar(Ui.Tile(h, 26), Ui.Text(h.Name), Ui.Row(6, Ui.Button(L.T("Restore"), () => App.Store.SetArchived(h, false), height: 28), Ui.Button(L.T("Delete…"), () => Delete(h), Ui.Kind.Danger, height: 28))))])));
        }
        return column;
    }

    void Delete(Habit habit) => Window.Confirm(L.T("Delete “%@”?", habit.Name), habit.IsArchived ? L.T("This removes the habit and its entire history.") : L.T("This removes the habit and its entire history. Archive it instead to keep the history."), L.T("Delete Habit"),
        () => { App.Store.Delete(habit); App.Say(L.T("Habit deleted")); });

    Control HabitCard(Habit habit, HabitProgress progress, List<DateOnly> week)
    {
        var (count, done, streak) = (progress.Count(Today), progress.IsComplete(Today), progress.CurrentStreak(Today));
        var tint = Ui.Of(habit.Tint);
        var days = Fmt.WeekdayList(habit.Weekdays.ToHashSet());
        IEnumerable<Ui.MenuEntry> Entries() => [new(L.T("Edit…"), () => Window.EditHabit(habit), Symbol.Edit), new(L.T("Archive"), () => App.Store.SetArchived(habit, true), Symbol.Archive), Ui.MenuEntry.Divider, new(L.T("Delete…"), () => Delete(habit), Symbol.Delete, true)];
        var dots = Ui.Columns(0, [.. week.Select(day =>
        {
            var (scheduled, ratio, future) = (progress.IsScheduled(day), progress.Ratio(day), day > Today);
            var dot = new Panel { Width = 26, Height = 26, Children = { new Border { CornerRadius = new(13), Background = ratio >= 1 ? Ui.Fill(tint) : scheduled ? Ui.Fill(tint, 0.13) : Ui.Subtle, BorderBrush = Ui.Fill(tint), BorderThickness = new(day == Today ? 1.5 : 0) } } };
            if (ratio is > 0 and < 1) dot.Children.Add(new Ring { Progress = ratio, Thickness = 2.5, Tint = tint });
            if (ratio >= 1) dot.Children.Add(Ui.Icon(Symbol.Checkmark, 14, Brushes.White, true));
            var item = Ui.Col(6, Ui.Text(Fmt.WeekdayLetter(Cal.Weekday(day)), 11, FontWeight.SemiBold, day == Today ? Ui.Fill(tint) : Ui.Secondary), dot);
            foreach (var child in item.Children) child.HorizontalAlignment = HorizontalAlignment.Center;
            item.Opacity = future ? 0.35 : scheduled ? 1 : 0.6;
            var button = Ui.Tap(item, () => App.Store.Toggle(habit, day), Fmt.LongDate(day), $"{Fmt.LongDate(day)}, {(ratio >= 1 ? L.T("completed") : L.T("not completed"))}");
            button.IsEnabled = !future;
            return (Control)button;
        })]);
        Control left = habit.TargetCount > 1
            ? Ui.Row(6, Ui.IconButton(Symbol.Subtract, L.T("Remove one"), () => App.Store.SetCount(habit, Today, count - 1)), Ui.Text($"{L.N(count)} / {L.N(habit.TargetCount)} {habit.UnitLabel}", 13, FontWeight.Medium), Ui.IconButton(Symbol.Add, L.T("Add one"), () => App.Store.SetCount(habit, Today, count + 1)))
            : Ui.Text(done ? L.T("Completed today") : progress.IsScheduled(Today) ? L.T("Not done yet") : L.T("Rest day"), 13, FontWeight.Medium, Ui.Secondary);
        return Ui.Card(Ui.Col(13,
            Ui.Bar(Ui.Tile(habit, 38), Ui.Col(1, Ui.Head(habit.Name, 15), Ui.Caption(habit.TargetCount > 1 ? $"{L.N(habit.TargetCount)} {habit.UnitLabel} · {days}" : days)), Ui.MenuButton(Symbol.MoreHorizontal, L.T("More actions for %@", habit.Name), Entries)),
            Ui.Row(16, Ui.Row(5, Ui.Icon(Symbol.Fire, 14, streak > 0 ? Ui.Orange : Ui.Secondary, true), Ui.Text(L.T("%lld-day streak", streak), 12, FontWeight.Medium, streak > 0 ? Ui.Orange : Ui.Secondary)), Ui.Row(5, Ui.Icon(Symbol.Trophy, 14, Ui.Secondary), Ui.Text(L.T("Best %lld", progress.LongestStreak(Today)), 12, FontWeight.Medium, Ui.Secondary))),
            dots, Ui.Line(), Ui.Bar(null, left, Ui.Button(done ? L.T("Done") : L.T("Complete"), () => App.Store.Toggle(habit, Today), icon: done ? Symbol.CheckmarkCircle : Symbol.Circle, height: 30)))).OnRightClick(Entries);
    }
}
