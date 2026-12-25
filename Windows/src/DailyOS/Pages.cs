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
    /// <summary>Why nothing pops up right now, until when, and how to end it.</summary>
    public static Control? Stopped(AppState app)
    {
        (Symbol Icon, string Title, string Action, Action Run)? banner = app.PauseText is { } pause ? (Symbol.PauseCircle, L.T("Paused %@", pause), L.T("Resume"), app.Resume)
            : app.QuietText is { } quiet ? (Symbol.WeatherMoon, quiet, L.T("Turn Off"), app.TurnOffQuietHours)
            : !app.Prefs.Flag("notificationsEnabled") ? (Symbol.AlertOff, L.T("Reminders are turned off"), L.T("Turn On"), () => { app.Prefs.Set("notificationsEnabled", true); app.Plan(); }) : null;
        return banner is not { } b ? null : Ui.Card(Ui.Bar(Ui.Icon(b.Icon, 24, Ui.AccentFill, true), Ui.Col(1, Ui.Head(b.Title, 13), Ui.Caption(L.T("No popups for now"))), Ui.Button(b.Action, b.Run, height: 28)), 13);
    }

    /// <summary>A moon beside a reminder that's due in quiet hours: it's listed, but won't pop up.</summary>
    public static Control? Moon(AppState app, Occurrence occurrence)
    {
        if (occurrence.IsResolved || !occurrence.IsSilenced(app.Prefs.QuietHours)) return null;
        var icon = Ui.Icon(Symbol.WeatherMoon, 12, Ui.Secondary, true);
        ToolTip.SetTip(icon, L.T("In quiet hours, so it won't pop up"));
        return icon;
    }

    /// <summary>What can be done with one occurrence. Before its time there's only the reminder itself to change.</summary>
    public static IEnumerable<Ui.MenuEntry> Entries(AppState app, Occurrence o)
    {
        var acts = o.CanAct(app.Now);
        if (o.Log is not null) yield return new(L.T("Undo"), () => app.Undo(o.Reminder, o.Date), Symbol.ArrowUndo);
        if (acts && !o.IsDone) yield return new(L.T("Mark as Done"), () => app.Complete(o.Reminder, o.Date), Symbol.Checkmark);
        if (acts && !o.IsResolved)
        {
            yield return new(L.T("Skip"), () => app.Skip(o.Reminder, o.Date), Symbol.FastForward);
            foreach (var minutes in ReminderDraft.SnoozeOptions) yield return new(L.T("Snooze for %@", Fmt.Duration(minutes)), () => app.Snooze(o.Reminder, o.Date, minutes), Symbol.Snooze);
        }
        yield return Ui.MenuEntry.Divider;
        yield return new(L.T("Edit Reminder…"), () => { app.ShowWindow(); app.Window!.EditReminder(o.Reminder, new(o.Reminder)); }, Symbol.Edit);
        yield return new(L.T("Disable Reminder"), () => app.Store.SetEnabled(o.Reminder, false), Symbol.AlertOff);
    }

    /// <summary>Text that gets smaller rather than being cut off, where there's little room.</summary>
    public static Control Fitting(TextBlock text) { text.TextTrimming = TextTrimming.None; return new Viewbox { StretchDirection = StretchDirection.DownOnly, Stretch = Stretch.Uniform, HorizontalAlignment = HorizontalAlignment.Left, Child = text }; }

    public static Control Stat(string title, string value, string caption, Symbol icon, IBrush tint) =>
        Ui.Card(Ui.Col(5, Ui.Row(6, Ui.Icon(icon, 15, tint, true), Ui.Text(title, 12, FontWeight.Medium, Ui.Secondary)), Ui.Text(value, 25, FontWeight.SemiBold), Ui.Caption(caption, Ui.Tertiary)), 16);

    public static T OnDoubleClick<T>(this T control, Action action) where T : Control { control.DoubleTapped += (_, e) => { e.Handled = true; action(); }; return control; }
}

public sealed class TodayPage(AppState app) : Page(app)
{
    ReminderCategory? filter;

    protected override Control Build()
    {
        var all = App.Store.Occurrences(Today);
        var name = App.Prefs.Text("userName").Trim();
        var hour = Cal.Local(Now).Hour;
        var greeting = hour switch { >= 5 and < 12 => L.T("Good morning"), >= 12 and < 17 => L.T("Good afternoon"), >= 17 and < 22 => L.T("Good evening"), _ => L.T("Hello") };
        int done = all.Count(o => o.IsDone), skipped = all.Count(o => o.IsSkipped), left = all.Count - done - skipped;
        var subtitle = all.Count == 0 ? L.T("Set up a few reminders to shape your day.") : left == 0 ? L.T("Everything's done for today. Nicely handled.")
            : done == 0 ? L.T("%lld reminders lined up for today.", left) : L.T("%lld done, %lld to go. Keep it steady.", done, left);
        var column = Ui.Col(18, Ui.Header(name == "" ? greeting : $"{greeting}, {name}", subtitle, Ui.Button(L.T("Add Reminder"), () => Window.EditReminder(null, App.NewDraft()), Ui.Kind.Primary, Symbol.Add, 34), Fmt.LongDate(Today)),
            Parts.Stopped(App), App.Store.Problem is { } problem ? Ui.Card(Ui.Text(problem, 13, color: Ui.Orange, wrap: true)) : null);
        if (App.Store.Reminders.Count == 0) { column.Children.Add(Onboarding()); return column; }

        var progress = all.Count == 0 ? 0 : (double)done / all.Count;
        column.Children.Add(Ui.Tiled(160, 12,
        [
            Ui.Card(Ui.Bar(Ring.With(progress, 54, 6.5, Ui.Accent, Ui.Text(Fmt.Percent(progress), 12, FontWeight.SemiBold)), Ui.Col(2, Parts.Fitting(Ui.Text(L.T("Daily progress"), 12, FontWeight.Medium, Ui.Secondary)),
                Parts.Fitting(Ui.Text(L.T("%lld of %lld", done, all.Count), 19, FontWeight.SemiBold)), Ui.Caption(L.T("completed"), Ui.Tertiary)), null), 16),
            Parts.Stat(L.T("Completed"), L.N(done), L.T("Great work"), Symbol.CheckmarkCircle, Ui.Green), Parts.Stat(L.T("Remaining"), L.N(left), left == 0 ? L.T("All done") : L.T("Still ahead"), Symbol.Clock, Ui.Orange),
            Parts.Stat(L.T("Skipped"), L.N(skipped), L.T("Today"), Symbol.FastForward, Ui.Secondary),
        ]));
        var categories = all.Select(o => o.Reminder.Kind).Distinct().Order().ToList();
        if (filter is { } chosen && !categories.Contains(chosen)) filter = null;
        var chips = new WrapPanel { ItemSpacing = 8, LineSpacing = 8 };
        chips.Children.Add(Ui.Chip(L.T("All"), all.Count, filter is null, () => { filter = null; Refresh(); }));
        foreach (var category in categories)
            chips.Children.Add(Ui.Chip(category.Title(), all.Count(o => o.Reminder.Kind == category), filter == category, () => { filter = filter == category ? null : category; Refresh(); }, Ui.Of(category), Ui.IconOf(category)));
        column.Children.Add(chips);

        var side = Ui.Col(18, UpNext(all), HabitsCard());
        if (IsWide)
        {
            var grid = new Grid { ColumnDefinitions = new("*,300"), ColumnSpacing = 18 };
            Grid.SetColumn(side, 1);
            grid.Children.AddRange([Timeline(all), side]);
            column.Children.Add(grid);
        }
        else column.Children.AddRange([Timeline(all), side]);
        return column;
    }

    Control Timeline(List<Occurrence> all)
    {
        var showsDone = App.Prefs.Flag("showCompletedInToday");
        var visible = all.Where(o => (filter is null || o.Reminder.Kind == filter) && (showsDone || !o.IsResolved)).ToList();
        var toggle = new CheckBox { Content = Ui.Caption(L.T("Show completed")), IsChecked = showsDone, MinHeight = 0 };
        toggle.IsCheckedChanged += (_, _) => App.Prefs.Set("showCompletedInToday", toggle.IsChecked == true);
        var rows = Ui.Col(0);
        var marked = false;
        void MarkNow() { marked = true; rows.Children.Add(new Border { Padding = new(0, 3), Child = Ui.Bar(Ui.Text(Fmt.Time(Now), 12, FontWeight.SemiBold, Ui.Red).Sized(72), new Border { Height = 1, Background = Ui.Red }, null, 10) }); }
        foreach (var occurrence in visible) { if (!marked && occurrence.Date > Now) MarkNow(); rows.Children.Add(OccurrenceRow(occurrence)); }
        if (!marked && visible.Count > 0) MarkNow();
        return Ui.Card(Ui.Col(12, Ui.Section(L.T("Today's Schedule"), all.Count == 0 ? L.T("Nothing scheduled") : L.T("%lld of %lld shown", visible.Count, all.Count), toggle),
            visible.Count > 0 ? rows : all.Count == 0 ? Ui.Empty(Symbol.Calendar, L.T("No reminders today"), L.T("Reminders scheduled for today will appear here.")) : Ui.Empty(Symbol.CheckmarkCircle, L.T("All clear"), L.T("Everything matching this view is done."))));
    }

    Control OccurrenceRow(Occurrence o)
    {
        var overdue = o.IsOverdue(Now);
        var (status, color) = o.IsDone ? (L.T("Done at %@", Fmt.Time(o.Log!.LoggedAt)), Ui.Green) : o.IsSkipped ? (L.T("Skipped"), Ui.Secondary)
            : o.SnoozedUntil is { } until && until > Now ? (L.T("Snoozed until %@", Fmt.Time(until)), Ui.Orange) : overdue ? (L.T("Overdue"), Ui.Orange) : (Fmt.Relative(Now, o.Date), Ui.Secondary);
        var title = Ui.Head(o.Reminder.Title);
        if (o.IsDone) title.TextDecorations = TextDecorations.Strikethrough;
        if (o.IsResolved) title.Foreground = Ui.Secondary;
        var tile = Ui.Tile(o.Reminder.Kind, 32);
        if (o.IsResolved) tile.Opacity = 0.55;
        Control check = o.IsDone || o.CanAct(Now) ? Ui.Check(o.IsDone, Ui.Of(o.Reminder.Kind), () => App.Toggle(o)) : new Border { Width = 32, Height = 32 };
        var row = Ui.Bar(Ui.Text(Fmt.Time(o.Date), 12, FontWeight.Medium, overdue ? Ui.Orange : Ui.Secondary).Sized(72),
            Ui.Bar(tile, Ui.Col(1, title, Ui.Row(5, Ui.Caption(o.Reminder.Kind.Title() + " ·"), Ui.Caption(status, color), Parts.Moon(App, o))), null), Ui.Row(2, Ui.MenuButton(Symbol.MoreHorizontal, L.T("More actions"), () => Parts.Entries(App, o)), check), 10);
        return new Border { Padding = new(0, 7), Background = Brushes.Transparent, Child = row }.OnRightClick(() => Parts.Entries(App, o)).OnDoubleClick(() => Window.EditReminder(o.Reminder, new(o.Reminder)));
    }

    Control UpNext(List<Occurrence> all)
    {
        var next = all.Where(o => !o.IsResolved && o.DueDate > Now).OrderBy(o => o.DueDate).Take(4).ToList();
        var overdue = all.Count(o => o.IsOverdue(Now));
        return Ui.Card(Ui.Col(12, [Ui.Section(L.T("Up Next"), overdue > 0 ? L.T("%lld overdue", overdue) : null),
            .. next.Count == 0 ? [Ui.Empty(Symbol.CheckmarkCircle, L.T("You're all caught up"), L.T("Nothing else is scheduled for today."))]
                : next.Select(o => (Control)Ui.Bar(Ui.Tile(o.Reminder.Kind, 30), Ui.Col(1, Ui.Head(o.Reminder.Title), Ui.Row(5, Ui.Caption($"{Fmt.Time(o.Date)} · {Fmt.Relative(Now, o.DueDate)}"), Parts.Moon(App, o))), null))]));
    }

    Control HabitsCard()
    {
        var habits = App.Store.Habits.Where(h => !h.IsArchived).Select(h => (Habit: h, Progress: App.Store.Progress(h))).Where(h => h.Progress.IsScheduled(Today)).ToList();
        var column = Ui.Col(12, Ui.Section(L.T("Habits"), habits.Count == 0 ? null : L.T("%lld of %lld done", habits.Count(h => h.Progress.IsComplete(Today)), habits.Count), Ui.Button(L.T("View All"), () => Window.Go("habits"), Ui.Kind.Quiet, height: 26)));
        if (habits.Count == 0) column.Children.Add(Ui.Empty(Symbol.CheckmarkCircle, L.T("No habits for today"), L.T("Build routines you want to keep."), Ui.Button(L.T("New Habit"), () => Window.EditHabit(null))));
        foreach (var (habit, progress) in habits)
        {
            var done = progress.IsComplete(Today);
            var detail = habit.TargetCount > 1 ? L.T("%lld of %lld %@", progress.Count(Today), habit.TargetCount, habit.UnitLabel) : done ? L.T("Done") : L.T("Not yet");
            column.Children.Add(Ui.Bar(Ui.Tile(habit, 30), Ui.Col(1, Ui.Head(habit.Name), Ui.Caption(detail)), Ui.Row(0,
                habit.TargetCount > 1 && !done ? Ui.IconButton(Symbol.Add, L.T("Add one"), () => App.Store.SetCount(habit, Today, progress.Count(Today) + 1)) : null, Ui.Check(done, Ui.Of(habit.Tint), () => App.Store.Toggle(habit, Today)))));
        }
        return Ui.Card(column);
    }

    Control Onboarding() => Ui.Card(Ui.Col(16, Ui.Text(L.T("Welcome to DailyOS"), 20, FontWeight.SemiBold), Ui.Text(L.T("Gentle reminders for water, movement, meals, rest and focus. Start with a recommended set or build your own."), 14, color: Ui.Secondary, wrap: true),
        Ui.Row(8, Ui.Button(L.T("Add Recommended Reminders"), App.AddRecommended, Ui.Kind.Primary, Symbol.Sparkle, 34), Ui.Button(L.T("Create Your Own"), () => Window.EditReminder(null, App.NewDraft()), height: 34)), Ui.Line(), Ui.Caption(L.T("Or explore a category")),
        Ui.Tiled(210, 10, Enum.GetValues<ReminderCategory>().Select(c => { var tap = Ui.Tap(Ui.Bar(Ui.Tile(c, 32), Ui.Col(1, Ui.Head(c.Title()), Ui.Caption(L.T("%lld templates", Core.Template.For(c).Count()))), null), () => Window.Go(c.Raw()), name: c.Title()); tap.Padding = new(8); return (Control)tap; }))), 24);
}

public sealed class RemindersPage(AppState app, ReminderCategory? category) : Page(app)
{
    string search = "";
    readonly TextBox box = new() { PlaceholderText = L.T("Search reminders"), Width = 220, CornerRadius = new(8), VerticalAlignment = VerticalAlignment.Center };
    StackPanel? list;

    protected override Control Build()
    {
        var all = App.Store.Reminders.Where(r => category is null || r.Kind == category).ToList();
        var add = Ui.Button(L.T("Add Reminder"), () => Window.EditReminder(null, App.NewDraft(category)), Ui.Kind.Primary, Symbol.Add, 34);
        var column = Ui.Col(18, category is { } c ? Ui.Bar(Ui.Tile(c, 54), Ui.Col(3, Ui.Text(c.Title(), 26, FontWeight.Bold), Ui.Text(c.Summary(), 14, color: Ui.Secondary, wrap: true)), add, 16)
            : Ui.Header(L.T("All Reminders"), L.T("%lld reminders · %lld active", all.Count, all.Count(r => r.IsEnabled)), add));
        if (category is { } kind)
            column.Children.Add(Ui.Card(Ui.Col(12, Ui.Section(L.T("Templates"), L.T("Start from a suggestion and adjust it to fit your day.")), Ui.Tiled(240, 10, Core.Template.For(kind).Select(TemplateCard)))));
        if (box.IsFocused) Avalonia.Threading.Dispatcher.UIThread.Post(() => box.Focus()); // Still typing when the page is rebuilt.
        box.TextChanged -= Search;
        box.TextChanged += Search;
        list = Ui.Col(0);
        Fill(all);
        column.Children.Add(Ui.Card(Ui.Col(12, Ui.Section(L.T("Reminders"), all.Count == 0 ? null : L.T("%lld total", all.Count), all.Count == 0 ? null : box), list)));
        return column;
    }

    void Search(object? sender, TextChangedEventArgs e) { search = box.Text ?? ""; Fill([.. App.Store.Reminders.Where(r => category is null || r.Kind == category)]); }

    void Fill(List<Reminder> all)
    {
        var shown = all.Where(r => r.Title.Contains(search, StringComparison.CurrentCultureIgnoreCase) || r.Notes.Contains(search, StringComparison.CurrentCultureIgnoreCase)).OrderBy(r => r.Schedule.FirstMinute).ToList();
        list!.Children.Clear();
        if (shown.Count == 0) list.Children.Add(search == "" ? Ui.Empty(Symbol.Alert, L.T("No reminders yet"), L.T("Add one, or start from a template.")) : Ui.Empty(Symbol.Search, L.T("No matches"), L.T("Try a different search.")));
        foreach (var reminder in shown) { if (list.Children.Count > 0) list.Children.Add(Ui.Line()); list.Children.Add(Row(reminder)); }
    }

    Control TemplateCard(Template template)
    {
        var tap = Ui.Tap(Ui.Bar(null, Ui.Col(3, Ui.Head(template.Title), Ui.Caption(template.Schedule.Summary()), Ui.Caption(template.Notes, Ui.Tertiary, wrap: true)), Ui.Icon(Symbol.AddCircle, 20, Ui.Fill(Ui.Of(template.Category)), true)),
            () => { var draft = App.NewDraft(template.Category); draft.Apply(template); Window.EditReminder(null, draft); }, name: template.Title);
        (tap.Padding, tap.CornerRadius, tap.Background) = (new(12), new(10), Ui.Subtle);
        return tap;
    }

    Control Row(Reminder reminder)
    {
        void Edit() => Window.EditReminder(reminder, new(reminder));
        IEnumerable<Ui.MenuEntry> Entries() =>
        [
            new(L.T("Edit…"), Edit, Symbol.Edit), new(L.T("Duplicate"), () => App.Duplicate(reminder), Symbol.Copy),
            new(reminder.IsEnabled ? L.T("Disable") : L.T("Enable"), () => App.Store.SetEnabled(reminder, !reminder.IsEnabled), reminder.IsEnabled ? Symbol.AlertOff : Symbol.Alert), Ui.MenuEntry.Divider,
            new(L.T("Delete…"), () => Window.Confirm(L.T("Delete “%@”?", reminder.Title), L.T("It won't remind you again. Past activity stays in Insights."), L.T("Delete Reminder"), () => App.Delete(reminder)), Symbol.Delete, true),
        ];
        var row = Ui.Bar(Ui.Tile(reminder.Kind, 34), Ui.Col(2, Ui.Head(reminder.Title), Ui.Row(6, Ui.Caption(reminder.Schedule.Summary()), reminder.SoundKind == ReminderSound.None ? null : Ui.Icon(Symbol.Speaker2, 13, Ui.Secondary))),
            Ui.Row(20, Ui.Switch(reminder.IsEnabled, on => App.Store.SetEnabled(reminder, on), $"{L.T("Enabled")}: {reminder.Title}"), Ui.MenuButton(Symbol.MoreHorizontal, L.T("More actions for %@", reminder.Title), Entries)));
        if (!reminder.IsEnabled) row.Children[0].Opacity = row.Children[1].Opacity = 0.45;
        return new Border { Padding = new(2, 9), Background = Brushes.Transparent, Child = row }.OnRightClick(Entries).OnDoubleClick(Edit);
    }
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

public sealed class SchedulePage(AppState app) : Page(app)
{
    string mode = "week";
    DateOnly anchor = Cal.Day(app.Now);
    protected override double MaximumWidth => 1500;

    protected override Control Build()
    {
        var weekStart = Cal.StartOfWeek(anchor, Fmt.FirstWeekday);
        var title = mode switch { "day" => $"{Fmt.LongDate(anchor)} {L.Digits(anchor.Year.ToString())}", "week" => $"{Fmt.DayMonth(weekStart)} – {Fmt.DayMonth(weekStart.AddDays(6))} {L.Digits(weekStart.AddDays(6).Year.ToString())}", _ => Fmt.MonthYear(anchor) };
        void Step(int by) { anchor = mode switch { "day" => anchor.AddDays(by), "week" => anchor.AddDays(7 * by), _ => anchor.AddMonths(by) }; Refresh(); }
        var (previous, next) = mode switch { "day" => (L.T("Previous day"), L.T("Next day")), "week" => (L.T("Previous week"), L.T("Next week")), _ => (L.T("Previous month"), L.T("Next month")) };
        var bar = Ui.Bar(null, Ui.Text(title, 22, FontWeight.SemiBold), Ui.Row(12, Ui.Segments([("day", L.T("Day")), ("week", L.T("Week")), ("month", L.T("Month"))], mode, m => { mode = m; Refresh(); }),
            Ui.Row(2, Ui.IconButton(Symbol.ChevronLeft, previous, () => Step(-1), 30), Ui.Button(L.T("Today"), () => { anchor = Today; Refresh(); }, height: 30), Ui.IconButton(Symbol.ChevronRight, next, () => Step(1), 30))));
        return Ui.Col(18, bar, mode switch { "day" => DayView(), "week" => WeekGrid(weekStart), _ => MonthGrid() });
    }

    void OpenDay(DateOnly day) { (anchor, mode) = (day, "day"); Refresh(); }

    Control DayView()
    {
        var all = App.Store.Occurrences(anchor);
        if (all.Count == 0) return Ui.Card(Ui.Empty(Symbol.Calendar, L.T("Nothing scheduled"), L.T("There are no reminders on this day."), Ui.Button(L.T("Add Reminder on This Day"), () => Window.EditReminder(null, App.NewDraft(day: anchor)))));
        var byHour = all.ToLookup(o => Cal.Local(o.Date).Hour);
        int first = Math.Min(all.Min(o => Cal.Local(o.Date).Hour), 7), last = Math.Max(all.Max(o => Cal.Local(o.Date).Hour), 21);
        var rows = Ui.Col(0);
        for (var hour = first; hour <= last; hour++)
        {
            var isNow = anchor == Today && Cal.Local(Now).Hour == hour;
            rows.Children.Add(new Border
            {
                BorderBrush = Ui.CardLine, BorderThickness = new(0, hour == first ? 0 : 1, 0, 0), Padding = new(0, 6), MinHeight = 40,
                Child = Ui.Bar(Ui.Text(Fmt.Hour(hour), 12, FontWeight.Medium, isNow ? Ui.Red : Ui.Secondary).Sized(74), Ui.Col(5, [.. byHour[hour].Select(DayChip)]), null, 10),
            });
        }
        return Ui.Col(12, Ui.Row(18, Ui.Caption(L.T("%lld reminders", all.Count)), Ui.Caption(L.T("%lld completed", all.Count(o => o.IsDone)))), Ui.Card(rows));
    }

    Control DayChip(Occurrence o)
    {
        var tint = Ui.Of(o.Reminder.Kind);
        var title = Ui.Head(o.Reminder.Title);
        if (o.IsDone) title.TextDecorations = TextDecorations.Strikethrough;
        var status = o.IsSkipped ? Ui.Caption(L.T("Skipped")) : o.IsOverdue(Now) ? Ui.Caption(L.T("Missed"), Ui.Orange) : null;
        return new Border
        {
            CornerRadius = new(7), Background = Ui.Fill(tint, 0.09), BorderBrush = Ui.Fill(tint), BorderThickness = new(3, 0, 0, 0), Padding = new(10, 3), Opacity = o.IsResolved ? 0.65 : 1,
            Child = Ui.Bar(Ui.Caption(Fmt.Time(o.Date)).Sized(70), Ui.Row(8, Ui.Icon(Ui.IconOf(o.Reminder.Kind), 14, Ui.Fill(tint), true), title, Parts.Moon(App, o)), Ui.Row(6, status, o.IsDone || o.CanAct(Now) ? Ui.Check(o.IsDone, tint, () => App.Toggle(o)) : Ui.Gap(32))),
        }.OnRightClick(() => Parts.Entries(App, o)).OnDoubleClick(() => Window.EditReminder(o.Reminder, new(o.Reminder)));
    }

    Control WeekGrid(DateOnly start)
    {
        var byDay = App.Store.Occurrences(Cal.Start(start), Cal.Start(start.AddDays(7))).ToLookup(o => Cal.Day(o.Date));
        return Ui.Columns(8, [.. Cal.Days(start, 7).Select(day =>
        {
            var (all, isToday) = (byDay[day].ToList(), day == Today);
            var head = Ui.Tap(Ui.Row(7, Ui.Text(Fmt.WeekdayName(Cal.Weekday(day)).ToUpper(L.Culture), 11, FontWeight.SemiBold, isToday ? Ui.AccentFill : Ui.Secondary),
                new Border { MinWidth = 28, Height = 28, CornerRadius = new(14), Background = isToday ? Ui.AccentFill : Brushes.Transparent, Child = Centered(Ui.Text(L.N(day.Day), 16, FontWeight.SemiBold, isToday ? Ui.OnAccent : Ui.Primary)) }), () => OpenDay(day), L.T("Open day view"));
            var column = Ui.Col(6, head);
            if (all.Count > 0 && day <= Today) column.Children.Add(new ProgressBar { Minimum = 0, Maximum = all.Count, Value = all.Count(o => o.IsDone), Height = 4, MinHeight = 4, MinWidth = 0, CornerRadius = new(2), Foreground = Ui.Fill(0x2FBF55) });
            foreach (var group in all.GroupBy(o => o.Reminder.Uuid))
            {
                var (o, count, done) = (group.First(), group.Count(), group.Count(x => x.IsDone));
                var tint = Ui.Of(o.Reminder.Kind);
                var title = Ui.Text(o.Reminder.Title, 11.5, FontWeight.SemiBold, wrap: true, lines: 2);
                if (o.IsDone && count == 1) title.TextDecorations = TextDecorations.Strikethrough;
                column.Children.Add(new Border
                {
                    CornerRadius = new(6), Background = Ui.Fill(tint, 0.12), BorderBrush = Ui.Fill(tint), BorderThickness = new(3, 0, 0, 0), Padding = new(7, 5), Opacity = count == 1 && o.IsResolved ? 0.6 : 1,
                    Child = Ui.Col(1, title, Ui.Text(Fmt.Time(o.Date), 10.5, color: Ui.Secondary), count > 1 ? Ui.Text(L.T("%lld of %lld done", done, count), 10.5, color: Ui.Tertiary) : null),
                }.OnRightClick(() => Parts.Entries(App, o)).OnDoubleClick(() => Window.EditReminder(o.Reminder, new(o.Reminder))));
            }
            if (all.Count == 0) column.Children.Add(Ui.Caption(L.T("No reminders"), Ui.Tertiary));
            return (Control)new Border { MinHeight = 320, CornerRadius = new(10), Padding = new(8), Background = isToday ? Ui.Fill(Ui.Accent, 0.07) : Ui.CardFill, BorderBrush = isToday ? Ui.Fill(Ui.Accent, 0.4) : Ui.CardLine, BorderThickness = new(1), Child = column };
        })]);
    }
    static Control Centered(Control control) { (control.HorizontalAlignment, control.VerticalAlignment) = (HorizontalAlignment.Center, VerticalAlignment.Center); return control; }

    Control MonthGrid()
    {
        var start = Cal.StartOfWeek(new(anchor.Year, anchor.Month, 1), Fmt.FirstWeekday);
        var byDay = App.Store.Occurrences(Cal.Start(start), Cal.Start(start.AddDays(42))).ToLookup(o => Cal.Day(o.Date));
        var weeks = Ui.Col(6, Ui.Columns(6, [.. Cal.OrderedWeekdays(Fmt.FirstWeekday).Select(d => Centered(Ui.Text(Fmt.WeekdayName(d).ToUpper(L.Culture), 11, FontWeight.SemiBold, Ui.Secondary)))]));
        for (var week = 0; week < 6; week++)
            weeks.Children.Add(Ui.Columns(6, [.. Cal.Days(start.AddDays(week * 7), 7).Select(day =>
            {
                var (all, isToday) = (byDay[day].ToList(), day == Today);
                var dots = Ui.Row(3, [.. all.Select(o => o.Reminder.Kind).Distinct().Order().Take(6).Select(c => (Control)new Border { Width = 7, Height = 7, CornerRadius = new(3.5), Background = Ui.Fill(Ui.Of(c)) })]);
                var number = new Border { MinWidth = 26, Height = 26, CornerRadius = new(13), HorizontalAlignment = HorizontalAlignment.Left, Background = isToday ? Ui.AccentFill : Brushes.Transparent, Child = Centered(Ui.Text(L.N(day.Day), 13, isToday ? FontWeight.Bold : FontWeight.Medium, isToday ? Ui.OnAccent : Ui.Primary)) };
                var tap = Ui.Tap(Ui.Col(6, number, dots, all.Count == 0 ? null : Ui.Text(day <= Today ? L.T("%lld/%lld done", all.Count(o => o.IsDone), all.Count) : L.T("%lld reminders", all.Count), 10.5, color: Ui.Secondary)), () => OpenDay(day), Fmt.LongDate(day));
                (tap.Padding, tap.CornerRadius, tap.Background, tap.BorderBrush, tap.BorderThickness, tap.Height, tap.VerticalContentAlignment) = (new(8), new(10), Ui.CardFill, Ui.CardLine, new(1), 92, VerticalAlignment.Top);
                if (day.Month != anchor.Month) tap.Opacity = 0.45;
                return (Control)tap;
            })]));
        return weeks;
    }
}
