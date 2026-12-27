using Avalonia;
using Avalonia.Controls;
using Avalonia.Input;
using Avalonia.Layout;
using Avalonia.Media;
using Avalonia.Threading;
using DailyOS.Core;
using FluentIcons.Common;

namespace DailyOS;

/// <summary>Rows with a label on the left and its control on the right, grouped in a card.</summary>
public static class Form
{
    public static Control Row(string label, Control control, string? note = null) =>
        Ui.Bar(null, Ui.Col(2, Ui.Text(label, 13.5, wrap: true), note is null ? null : Ui.Caption(note, wrap: true)), control, 16);

    public static Control Group(string? title, string? footer, params Control?[] rows)
    {
        var column = Ui.Col(0);
        foreach (var row in rows.OfType<Control>())
        {
            if (column.Children.Count > 0) column.Children.Add(Ui.Line());
            column.Children.Add(new Border { Padding = new(0, 9), MinHeight = 46, Child = row });
        }
        var card = Ui.Card(column, 0);
        card.Padding = new(16, 3);
        return Ui.Col(7, title is null ? null : Ui.Head(title, 14), card, footer is null ? null : new Border { Padding = new(2, 0), Child = Ui.Caption(footer, wrap: true) });
    }

    public static TextBox Field(string text, string hint, Action<string> changed, bool multiline = false, string? name = null)
    {
        var box = new TextBox { Text = text, PlaceholderText = hint, AcceptsReturn = multiline, TextWrapping = multiline ? TextWrapping.Wrap : TextWrapping.NoWrap, MinHeight = multiline ? 60 : 34, MaxHeight = multiline ? 110 : 34, CornerRadius = new(7), VerticalContentAlignment = multiline ? VerticalAlignment.Top : VerticalAlignment.Center };
        var last = text;
        box.TextChanged += (_, _) => { if ((box.Text ?? "") != last) changed(last = box.Text ?? ""); }; // Also raised once for the first text.
        Avalonia.Automation.AutomationProperties.SetName(box, name ?? hint);
        return box;
    }

    public static Control Issues(IEnumerable<string> issues) => Ui.Col(4, [.. issues.Select(text => (Control)Ui.Bar(Ui.Icon(Symbol.ErrorCircle, 14, Ui.Red, true), Ui.Text(text, 12, color: Ui.Red, wrap: true), null, 6))]);

    public static CalendarDatePicker Date(DateOnly day, Action<DateOnly> changed, string name)
    {
        var picker = new CalendarDatePicker { SelectedDate = day.ToDateTime(default), FirstDayOfWeek = (DayOfWeek)(Fmt.FirstWeekday - 1), HorizontalAlignment = HorizontalAlignment.Right, VerticalAlignment = VerticalAlignment.Center, Width = 170, CornerRadius = new(7) };
        picker.SelectedDateChanged += (_, _) => { if (picker.SelectedDate is { } date) changed(DateOnly.FromDateTime(date)); };
        Avalonia.Automation.AutomationProperties.SetName(picker, name);
        return picker;
    }

    public static (ReminderSound, string)[] Sounds => [.. Enum.GetValues<ReminderSound>().Select(s => (s, s.Title()))];
    /// <summary>Pulse isn't offered: on Windows it would look the same as Gentle.</summary>
    public static (AlertAnimation, string)[] Animations(AlertAnimation current) => [.. Enum.GetValues<AlertAnimation>().Where(a => a != AlertAnimation.Pulse || current == a).Select(a => (a, a.Title()))];
    public static string Detail(AlertAnimation animation) => animation switch
    {
        AlertAnimation.Slide => L.T("Slides in from the edge of the screen."), AlertAnimation.Bounce => L.T("Pops in with a playful spring."),
        AlertAnimation.None => L.T("Appears instantly without motion."), _ => L.T("Drifts in softly and settles."),
    };
    public static (int, string)[] Durations(IEnumerable<int> options, int current) => [.. options.Append(current).Distinct().Order().Select(m => (m, Fmt.Duration(m)))];
}

public sealed class ReminderEditor : UserControl
{
    readonly AppState app;
    readonly Reminder? editing;
    readonly ReminderDraft draft;
    readonly Schedule original;
    readonly StackPanel titleIssues = new(), body = Ui.Col(18);
    readonly ContentControl heading = new(), category = new(), schedule = new(), notes = new(), details = new(), alert = new();
    readonly Button save;
    TextBox title = null!;
    bool titleTouched;

    public ReminderEditor(AppState app, Reminder? editing, ReminderDraft draft)
    {
        (this.app, this.editing, this.draft, original) = (app, editing, draft, draft.Schedule);
        draft.DefaultSound = app.DefaultSound;
        save = Ui.Button(editing is null ? L.T("Add Reminder") : L.T("Save"), Save, Ui.Kind.Primary);
        FillDetails();
        FillCategory();
        FillSchedule();
        body.Children.AddRange([details, category, schedule, alert]);
        FillAlert();
        var delete = editing is null ? null : Ui.Button(L.T("Delete…"), () => app.Window!.Confirm(L.T("Delete “%@”?", editing.Title), L.T("It won't remind you again."), L.T("Delete Reminder"), () => app.Delete(editing)), Ui.Kind.Danger);
        Content = MainWindow.SheetLayout(heading, body, Ui.Bar(delete, new Panel(), Ui.Row(8, Ui.Button(L.T("Cancel"), () => app.Window!.CloseSheet()), save)));
        KeyDown += (_, e) => { if (e.Key == Key.Enter) { e.Handled = true; Save(); } };
        Check();
        if (editing is null) Dispatcher.UIThread.Post(() => title.Focus());
    }

    void FillDetails()
    {
        title = Form.Field(draft.Title, L.T("e.g. Drink a glass of water"), text => { draft.Title = text; titleTouched = true; Check(); }, name: L.T("Title"));
        var field = Form.Field(draft.Notes, L.T("Shown when it pops up (optional)"), text => draft.Notes = text, multiline: true, name: L.T("Notes"));
        details.Content = Ui.Col(10, Ui.Head(L.T("Title"), 13), title, titleIssues, Ui.Head(L.T("Notes"), 13), field);
    }

    void FillCategory()
    {
        heading.Content = null;
        var tiles = Ui.Columns(8, [.. Friends.All.Select(f =>
        {
            var on = f == Friends.Of(draft.Category);
            var name = Ui.Text(f.Title(), 12, on ? FontWeight.SemiBold : FontWeight.Medium, on ? Ui.Primary : Ui.Secondary);
            var picture = Pictures.Scene(f, 40, 9);
            name.HorizontalAlignment = picture.HorizontalAlignment = HorizontalAlignment.Center;
            var button = Ui.Tap(Ui.Col(6, picture, name), () => { if (Friends.Of(draft.Category) != f) { draft.Category = f.Category(); FillAlert(); } FillCategory(); }, name: f.Title());
            (button.Height, button.CornerRadius, button.Padding, button.BorderThickness, button.BorderBrush, button.Background) = (80, new(10), new(2), new(2), on ? Ui.AccentFill : Brushes.Transparent, on ? Ui.Fill(Ui.Accent, 0.1) : Ui.Subtle);
            return (Control)button;
        })]);
        var suggestions = new WrapPanel { ItemSpacing = 7, LineSpacing = 7 };
        foreach (var template in Friends.Of(draft.Category).Ideas())
        {
            var chip = Ui.Tap(Ui.Text(template.Title, 12), () => { draft.Apply(template); titleTouched = true; FillDetails(); FillSchedule(); Check(); }, template.Schedule.Summary(), template.Title);
            (chip.Height, chip.CornerRadius, chip.Padding, chip.Background) = (28, new(14), new(12, 0), Ui.Subtle);
            suggestions.Children.Add(chip);
        }
        category.Content = Ui.Col(10, Ui.Head(L.T("What is it for?"), 14), tiles, Ui.Caption(L.T("Ideas")), suggestions);
        FillHeading();
    }

    void FillHeading() => heading.Content = Ui.Bar(Pictures.Scene(Friends.Of(draft.Category), 38, 9), Ui.Col(1, Ui.Text(editing is null ? L.T("New Reminder") : L.T("Edit Reminder"), 17, FontWeight.SemiBold), Ui.Caption(draft.Schedule.Summary())), null);

    void Change(Func<Schedule, Schedule> change) { draft.Schedule = change(draft.Schedule); Check(); }

    void FillSchedule()
    {
        var s = draft.Schedule;
        var repeat = Form.Row(L.T("Repeat"), Ui.Pick([.. Enum.GetValues<RepeatKind>().Select(k => (k, k.Title()))], s.Kind, kind => { Change(x => x with { Kind = kind }); FillSchedule(); }, L.T("Repeat")));
        var time = Form.Row(L.T("Time"), Ui.Clock(s.MinuteOfDay, minute => Change(x => x with { MinuteOfDay = minute }), L.T("Time")));
        var days = Form.Row(L.T("Days"), Ui.Weekdays(s.CustomWeekdays, set => Change(x => x with { CustomWeekdays = set })));
        Control Day(string label) => Form.Row(label, Form.Date(s.StartDate, day => Change(x => x with { StartDate = day }), label));
        Control?[] rows = s.Kind switch
        {
            RepeatKind.Once => [repeat, Day(L.T("Date")), time],
            RepeatKind.Interval => [repeat, Form.Row(L.T("Every"), Ui.Pick(Form.Durations(Schedule.IntervalOptions, s.IntervalMinutes), s.IntervalMinutes, m => Change(x => x with { IntervalMinutes = m }), L.T("Every"))),
                Form.Row(L.T("From"), Ui.Clock(s.WindowStart, m => Change(x => x with { WindowStart = m }), L.T("From"))), Form.Row(L.T("Until"), Ui.Clock(s.WindowEnd, m => Change(x => x with { WindowEnd = m }), L.T("Until"))), days, Day(L.T("Starts"))],
            _ => [repeat, time, s.Kind == RepeatKind.Custom ? days : null, Day(L.T("Starts"))],
        };
        schedule.Content = Ui.Col(8, Form.Group(L.T("Schedule"), null, rows), notes);
    }

    void FillAlert()
    {
        var detail = Ui.Caption(Form.Detail(draft.Animation), wrap: true);
        alert.Content = Form.Group(L.T("Alert"), null, Form.Row(L.T("Enabled"), Ui.Switch(draft.IsEnabled, on => { draft.IsEnabled = on; Check(); }, L.T("Enabled"))),
            Form.Row(L.T("Wait until I answer"), Ui.Switch(draft.WaitsForAnswer, on => draft.WaitsForAnswer = on, L.T("Wait until I answer")), L.T("For medicine and the like. This card stays on screen.")),
            Form.Row(L.T("Later means after"), Ui.Pick(Form.Durations(ReminderDraft.SnoozeOptions, draft.SnoozeMinutes), draft.SnoozeMinutes, m => draft.SnoozeMinutes = m, L.T("Later means after"))),
            Form.Row(L.T("Sound"), Ui.Row(4, Ui.IconButton(Symbol.PlayCircle, L.T("Preview sound"), () => Chimes.Play(draft.Sound, app.Prefs.Amount("soundVolume"))), Ui.Pick(Form.Sounds, draft.Sound, s => draft.Sound = s, L.T("Sound")))),
            Ui.Col(6, Form.Row(L.T("Animation"), Ui.Pick(Form.Animations(draft.Animation), draft.Animation, a => { draft.Animation = a; detail.Text = Form.Detail(a); }, L.T("Animation"))), detail));
    }

    bool ChecksPast => editing is null || draft.Schedule != original;

    void Check()
    {
        titleIssues.Children.Clear();
        if (titleTouched) titleIssues.Children.Add(Form.Issues(draft.TitleIssues()));
        var problems = draft.ScheduleIssues(app.Now, ChecksPast).ToList();
        var quiet = app.Prefs.QuietHours;
        var hours = $"{Fmt.Time(quiet.Start)} – {Fmt.Time(quiet.End)}";
        var silenced = problems.Count > 0 ? null : quiet.Of(draft.Schedule) switch
        {
            QuietHours.Coverage.All => L.T("This is in your quiet hours (%@), so it won't pop up.", hours), QuietHours.Coverage.Some => L.T("Some of these times are in your quiet hours (%@), so they won't pop up.", hours), _ => null,
        };
        notes.Content = Ui.Col(6, draft.Schedule.Kind == RepeatKind.Interval && draft.Schedule.OccurrencesPerDay > 0 ? Ui.Caption(L.T("%lld reminders per active day", draft.Schedule.OccurrencesPerDay)) : null,
            Form.Issues(problems), silenced is null ? null : Ui.Bar(Ui.Icon(Symbol.WeatherMoon, 14, Ui.Orange, true), Ui.Text(silenced, 12, color: Ui.Orange, wrap: true), null, 6));
        save.IsEnabled = draft.IsValid(app.Now, ChecksPast);
        FillHeading();
    }

    void Save()
    {
        if (!draft.IsValid(app.Now, ChecksPast)) { titleTouched = true; Check(); return; }
        app.Store.Save(draft, editing);
        app.Window!.CloseSheet();
        app.Say(editing is null ? L.T("Reminder added") : L.T("Reminder updated"));
    }
}

public sealed class HabitEditor : UserControl
{
    public HabitEditor(AppState app, Habit? editing)
    {
        var draft = editing is null ? new HabitDraft() : new HabitDraft(editing);
        var touched = false;
        ContentControl heading = new(), looks = new(), nameIssues = new(), goalIssues = new();
        var count = Ui.Text("", 13.5, FontWeight.Medium);
        var unit = Form.Field(draft.Unit, "", text => draft.Unit = text, name: L.T("Unit")).Sized(200);
        Button save = null!;
        void Save()
        {
            if (draft.Issues().Any()) { touched = true; Check(); return; }
            app.Store.Save(draft, editing);
            app.Window!.CloseSheet();
            app.Say(editing is null ? L.T("Habit added") : L.T("Habit updated"));
        }
        save = Ui.Button(editing is null ? L.T("Add Habit") : L.T("Save"), Save, Ui.Kind.Primary);
        void Check()
        {
            var issues = draft.Issues().ToList();
            var about = new HabitDraft { Name = draft.Name }.Issues().ToList();
            nameIssues.Content = touched ? Form.Issues(about) : null;
            goalIssues.Content = Form.Issues(issues.Except(about));
            save.IsEnabled = issues.Count == 0;
            count.Text = L.T("%lld per day", draft.TargetCount);
            unit.PlaceholderText = draft.TargetCount == 1 ? L.T("time") : L.T("times, glasses, pages…");
        }
        void FillLooks()
        {
            heading.Content = Ui.Bar(Ui.Tile(Ui.IconOf(draft.SymbolName), Ui.Of(draft.Color), 34), Ui.Text(editing is null ? L.T("New Habit") : L.T("Edit Habit"), 17, FontWeight.SemiBold), null);
            var icons = new WrapPanel { ItemSpacing = 7, LineSpacing = 7 };
            foreach (var name in HabitDraft.SymbolOptions)
            {
                var on = name == draft.SymbolName;
                var button = Ui.Tap(Ui.Icon(Ui.IconOf(name), 17, on ? Brushes.White : Ui.Primary, on), () => { draft.SymbolName = name; FillLooks(); }, name: name.Replace(".fill", "").Replace('.', ' '));
                (button.Width, button.Height, button.CornerRadius, button.Background) = (36, 36, new(8), on ? Ui.Fill(Ui.Of(draft.Color)) : Ui.Subtle);
                icons.Children.Add(button);
            }
            var colors = Ui.Row(10, [.. Enum.GetValues<HabitColor>().Select(c =>
            {
                var button = Ui.Tap(new Border { Width = 22, Height = 22, CornerRadius = new(11), Background = Ui.Fill(Ui.Of(c)) }, () => { draft.Color = c; FillLooks(); }, c.Title());
                (button.Padding, button.CornerRadius, button.BorderThickness, button.BorderBrush) = (new(2), new(15), new(2), c == draft.Color ? Ui.Secondary : Brushes.Transparent);
                return (Control)button;
            })]);
            looks.Content = Ui.Col(18, Ui.Col(9, Ui.Head(L.T("Icon")), icons), Ui.Col(9, Ui.Head(L.T("Color")), colors));
        }
        var nameField = Form.Field(draft.Name, L.T("e.g. Read 20 minutes"), text => { draft.Name = text; touched = true; Check(); }, name: L.T("Name"));
        void Step(int by) { draft.TargetCount = Math.Clamp(draft.TargetCount + by, 1, HabitDraft.MaximumTarget); Check(); }
        var goal = Form.Group(L.T("Goal"), null, Ui.Bar(null, count, Ui.Row(4, Ui.IconButton(Symbol.Subtract, L.T("Remove one"), () => Step(-1)), Ui.IconButton(Symbol.Add, L.T("Add one"), () => Step(1)))),
            Form.Row(L.T("Unit"), unit), Form.Row(L.T("Days"), Ui.Weekdays(draft.Days, days => { draft.Days = days; Check(); })));
        FillLooks();
        Check();
        var delete = editing is null ? null : Ui.Button(L.T("Delete…"), () => app.Window!.Confirm(L.T("Delete “%@”?", editing.Name), L.T("This removes the habit and its entire history."), L.T("Delete Habit"), () => { app.Store.Delete(editing); app.Say(L.T("Habit deleted")); }), Ui.Kind.Danger);
        Content = MainWindow.SheetLayout(heading, Ui.Col(18, Ui.Col(8, Ui.Head(L.T("Name")), nameField, nameIssues), looks, goal, goalIssues), Ui.Bar(delete, new Panel(), Ui.Row(8, Ui.Button(L.T("Cancel"), () => app.Window!.CloseSheet()), save)));
        KeyDown += (_, e) => { if (e.Key == Key.Enter) { e.Handled = true; Save(); } };
        if (editing is null) Dispatcher.UIThread.Post(() => nameField.Focus());
    }
}
