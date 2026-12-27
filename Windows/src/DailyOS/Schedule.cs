using Avalonia;
using Avalonia.Controls;
using Avalonia.Layout;
using Avalonia.Media;
using DailyOS.Core;
using FluentIcons.Common;

namespace DailyOS;

/// <summary>Where reminders are seen: a day, a week by the hour, or a month.</summary>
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
        var heading = Parts.Fitting(Ui.Text(title, 22, FontWeight.Bold));
        heading.VerticalAlignment = VerticalAlignment.Center;
        var bar = Ui.Bar(null, heading, Ui.Row(10, Ui.Segments([("day", L.T("Day")), ("week", L.T("Week")), ("month", L.T("Month"))], mode, m => { mode = m; Refresh(); }),
            Ui.Row(0, Ui.IconButton(Symbol.ChevronLeft, previous, () => Step(-1), 30), Ui.Button(L.T("Today"), () => { anchor = Today; Refresh(); }, Ui.Kind.Quiet, height: 30), Ui.IconButton(Symbol.ChevronRight, next, () => Step(1), 30)),
            Ui.Button(L.T("Add Reminder"), () => Window.EditReminder(null, App.NewDraft(day: anchor >= Today ? anchor : null)), Ui.Kind.Primary, Symbol.Add, 34)));
        return Ui.Col(16, bar, mode switch { "day" => DayList(), "week" => WeekGrid(weekStart), _ => MonthGrid() });
    }

    void OpenDay(DateOnly day) { (anchor, mode) = (day, "day"); Refresh(); }
    static IBrush TodayTint => Ui.Fill(0xFF8A1F, Ui.Dark ? 0.12 : 0.1);
    bool IsGone(Occurrence o) => o.DueDate <= App.Awake || o.IsSkipped || Cal.Day(o.DueDate) == Today && App.OffToday.Contains(o.Reminder.Who());

    // A day

    Control DayList()
    {
        var all = App.Store.Occurrences(anchor);
        if (all.Count == 0) return Ui.Card(Ui.Empty(Symbol.Calendar, L.T("Nothing scheduled"), L.T("There are no reminders on this day."), anchor < Today ? null : Ui.Button(L.T("Add Reminder on This Day"), () => Window.EditReminder(null, App.NewDraft(day: anchor)))));
        var rows = Ui.Col(0);
        var marked = anchor != Today;
        void MarkNow() { marked = true; rows.Children.Add(new Border { Padding = new(0, 3), Child = Ui.Bar(Ui.Text(Fmt.Time(Now), 12, FontWeight.SemiBold, Ui.Red).Sized(76), new Border { Height = 2, Background = Ui.Fill(0xFF5A3D) }, null, 10) }); }
        foreach (var o in all) { if (!marked && o.DueDate > Now) MarkNow(); rows.Children.Add(DayRow(o)); }
        if (!marked) MarkNow();
        return Ui.Card(rows, 14);
    }

    Control DayRow(Occurrence o)
    {
        var gone = IsGone(o);
        var status = o.IsDone && App.KeepsReport ? L.T("Done at %@", Fmt.Time(o.Log!.LoggedAt)) : o.IsSkipped ? L.T("Skipped") : o.SnoozedUntil is { } until && until > Now ? L.T("Moved to %@", Fmt.Time(until))
            : Cal.Day(o.Date) == Today && App.OffToday.Contains(o.Reminder.Who()) ? L.T("Off for today") : null;
        var words = Ui.Col(1, Ui.Head(o.Reminder.Title), Ui.Row(6, Ui.Caption(status is null ? o.Reminder.Who().Title() : $"{o.Reminder.Who().Title()} · {status}"), Parts.Moon(App, o)));
        var icon = new Border { Width = 32, Child = Pictures.Icon(o.Reminder.Who()) };
        var past = gone && !(o.IsDone && App.KeepsReport);
        (icon.Opacity, words.Opacity) = past ? (0.4, 0.6) : (1, 1);
        Control? check = App.KeepsReport && o.CanAct(Now) ? Ui.Check(o.IsDone, Ui.Hex(0x2F9E57), () => App.Toggle(o)) : null;
        var row = Ui.Bar(Ui.Text(Fmt.Time(o.Date), 12.5, FontWeight.Medium, Ui.Secondary).Sized(76), Ui.Bar(icon, words, null), Ui.Row(2, Ui.MenuButton(Symbol.MoreHorizontal, L.T("More actions for %@", o.Reminder.Title), () => Parts.Entries(App, o)), check), 10);
        return new Border { Padding = new(0, 6), MinHeight = 46, Background = Brushes.Transparent, Child = row }.OnRightClick(() => Parts.Entries(App, o)).OnDoubleClick(() => Window.EditReminder(o.Reminder, new(o.Reminder)));
    }

    // A week, by the hour

    Control WeekGrid(DateOnly start)
    {
        const double hourHeight = 37, axis = 58;
        var quiet = App.Prefs.QuietHours;
        var occurrences = App.Store.Occurrences(Cal.Start(start), Cal.Start(start.AddDays(7)));
        double Hour(DateTimeOffset moment) => Cal.MinuteOfDay(moment) / 60.0;
        double first = occurrences.Select(o => Math.Floor(Hour(o.Date))).DefaultIfEmpty(7).Min(), last = occurrences.Select(o => Math.Ceiling(Hour(o.Date) + 0.4)).DefaultIfEmpty(23).Max();
        (first, last) = (Math.Min(first, 7), Math.Min(Math.Max(last, 23), 24));
        var height = (last - first) * hourHeight + 18;
        double Y(double hour) => 14 + (hour - first) * hourHeight;
        var hours = Enumerable.Range((int)Math.Ceiling(first / 2) * 2, 24).Where(h => h % 2 == 0 && h <= last).ToList();

        var grid = new Grid { ColumnDefinitions = new($"{axis},*,*,*,*,*,*,*"), RowDefinitions = new("Auto,Auto") };
        void Put(Control control, int column, int row) { Grid.SetColumn(control, column); Grid.SetRow(control, row); grid.Children.Add(control); }
        var labels = new Placed { Height = height };
        foreach (var hour in hours) { var label = Ui.Text(Fmt.HourName(hour), 11.5, color: Ui.Secondary); labels.Add(label, size => new(size.Width - label.DesiredSize.Width - 9, Y(hour) - 8, label.DesiredSize.Width, 16)); }
        Put(labels, 0, 1);

        var byDay = occurrences.ToLookup(o => Cal.Day(o.Date));
        foreach (var (day, column) in Cal.Days(start, 7).Select((d, i) => (d, i + 1)))
        {
            var isToday = day == Today;
            var color = isToday ? Ui.Orange : day < Today ? Ui.Secondary : Ui.Primary;
            var head = Ui.Tap(Ui.Row(6, Ui.Text(Fmt.WeekdayName(Cal.Weekday(day)), 12.5, color: isToday ? Ui.Orange : Ui.Secondary), Ui.Text(L.N(day.Day), 17, FontWeight.SemiBold, color)), () => OpenDay(day), L.T("Open day view"), Fmt.LongDate(day));
            (head.Height, head.HorizontalContentAlignment) = (46, HorizontalAlignment.Center);
            Put(new Border { BorderBrush = Ui.CardLine, BorderThickness = new(1, 0, 0, 1), Background = isToday ? TodayTint : null, Child = head }, column, 0);

            var body = new Placed { Height = height };
            void Band(double from, double to) { if (Math.Max(from, first) is var a && Math.Min(to, last + 1) is var b && b > a) body.Add(new Border { Background = Ui.Subtle }, size => new(0, a <= first ? 0 : Y(a), size.Width, Math.Min(Y(b), height) - (a <= first ? 0 : Y(a)))); }
            if (quiet.IsEnabled && quiet.Start < quiet.End) Band(quiet.Start / 60.0, quiet.End / 60.0);
            else if (quiet.IsEnabled && quiet.Start > quiet.End) { Band(0, quiet.End / 60.0); Band(quiet.Start / 60.0, 25); }
            foreach (var hour in hours) body.Add(new Border { Background = Ui.CardLine, Opacity = 0.6 }, size => new(0, Y(hour), size.Width, 1));

            // Side by side where they'd otherwise cover one another.
            var visits = byDay[day].OrderBy(o => o.Date).ThenBy(o => o.Reminder.Who()).ToList();
            var ends = new List<double>();
            var lanes = visits.Select(o => { var y = Y(Hour(o.Date)); var lane = ends.FindIndex(end => y - end >= 28); if (lane < 0) { lane = ends.Count; ends.Add(0); } ends[lane] = y; return lane; }).ToList();
            double Lane(int lane, double width) => 5 + lane * Math.Min(28, (width - 36) / Math.Max(ends.Count - 1, 1));
            foreach (var (o, index) in visits.Select((o, i) => (o, i)))
            {
                var silenced = o.IsSilenced(quiet);
                Button tap = null!;
                tap = Ui.Tap(Pictures.Icon(o.Reminder.Who(), 2, IsGone(o) && !(App.KeepsReport && o.IsDone) || silenced ? 0.3 : 1), () => Ui.Menu(Parts.Entries(App, o)).ShowAt(tap),
                    $"{o.Reminder.Title}\n{Fmt.WeekdayName(Cal.Weekday(day), brief: false)}, {Fmt.Time(o.Date)}{(silenced ? "\n" + L.T("In quiet hours, so it won't pop up") : "")}", $"{o.Reminder.Title}, {Fmt.LongDate(day)}, {Fmt.Time(o.Date)}");
                body.Add(tap, size => new(Lane(lanes[index], size.Width), Y(Hour(o.Date)) - 14, 26, 28));
            }
            if (isToday && Hour(Now) is var now && now >= first && now <= last)
            {
                body.Add(new Border { Background = Ui.Fill(0xFF5A3D), IsHitTestVisible = false }, size => new(0, Y(now) - 1, size.Width, 2));
                body.Add(new Border { Background = Ui.Fill(0xFF5A3D), IsHitTestVisible = false }, _ => new(0, Y(now) - 4, 8, 8));
            }
            Put(new Border { BorderBrush = Ui.CardLine, BorderThickness = new(1, 0, 0, 0), Background = isToday ? TodayTint : null, ClipToBounds = true, Child = body }, column, 1);
        }
        return Ui.Col(9, Ui.Card(grid, 0), !quiet.IsEnabled ? null : Ui.Caption(L.T("The grey part is your quiet hours, %@. Nothing pops up then.", $"{Fmt.Time(quiet.Start)} – {Fmt.Time(quiet.End)}")));
    }

    // A month

    /// <summary>Everyday reminders would fill every square, so only the rarer ones are written out.</summary>
    static bool IsRare(Schedule schedule) => schedule.Kind == RepeatKind.Once || schedule.ActiveWeekdays.Count <= 2;

    Control MonthGrid()
    {
        var start = Cal.StartOfWeek(new(anchor.Year, anchor.Month, 1), Fmt.FirstWeekday);
        var weeks = Cal.StartOfWeek(new DateOnly(anchor.Year, anchor.Month, 1).AddMonths(1).AddDays(-1), Fmt.FirstWeekday).DayNumber - start.DayNumber is var days ? days / 7 + 1 : 6;
        var byDay = App.Store.Occurrences(Cal.Start(start), Cal.Start(start.AddDays(weeks * 7))).ToLookup(o => Cal.Day(o.Date));
        var grid = new Grid { ColumnDefinitions = new("*,*,*,*,*,*,*"), RowDefinitions = new("Auto," + string.Join(",", Enumerable.Repeat("Auto", weeks))) };
        foreach (var (weekday, i) in Cal.OrderedWeekdays(Fmt.FirstWeekday).Select((d, i) => (d, i))) { var name = Ui.Text(Fmt.WeekdayName(weekday), 12.5, color: Ui.Secondary); name.Margin = new(12, 11); Grid.SetColumn(name, i); grid.Children.Add(name); }
        for (var i = 0; i < weeks * 7; i++)
        {
            var day = start.AddDays(i);
            var (all, isToday, isPast) = (byDay[day].ToList(), day == Today, day < Today);
            var number = Ui.Text(L.N(day.Day), 13.5, FontWeight.SemiBold, isToday ? Ui.Orange : isPast ? Ui.Secondary : Ui.Primary);
            var content = Ui.Col(4, Ui.Bar(null, number, all.Count == 0 ? null : Ui.Text(L.N(all.Count), 11.5, color: Ui.Tertiary)));
            var rare = all.Where(o => IsRare(o.Reminder.Schedule)).ToList();
            foreach (var o in rare.Take(2))
                content.Children.Add(new Border
                {
                    CornerRadius = new(7), Padding = new(5, 3), Background = Ui.Fill((uint)Sprites.Color(o.Reminder.Who()), Ui.Dark ? 0.26 : 0.15), Opacity = isPast ? 0.5 : 1,
                    Child = Ui.Bar(Pictures.Icon(o.Reminder.Who(), 1.5), Ui.Col(0, Ui.Text(o.Reminder.Title, 11.5, FontWeight.SemiBold), Ui.Text(Fmt.Time(o.Date), 10.5, color: Ui.Secondary)), null, 6),
                });
            if (rare.Count > 2) content.Children.Add(Ui.Text(L.T("%lld more", rare.Count - 2), 11, color: Ui.Secondary));
            var tap = Ui.Tap(content, () => OpenDay(day), string.Join("\n", new[] { Fmt.LongDate(day), all.Count == 0 ? L.T("No reminders") : L.T("%lld reminders", all.Count) }.Concat(rare.Select(o => $"{o.Reminder.Title}, {Fmt.Time(o.Date)}"))), Fmt.LongDate(day));
            (tap.Padding, tap.MinHeight, tap.VerticalContentAlignment) = (new(10, 8), 88, VerticalAlignment.Top);
            if (day.Month != anchor.Month) tap.Opacity = 0.4;
            var cell = new Border { BorderBrush = Ui.CardLine, BorderThickness = new(i % 7 == 0 ? 0 : 1, 1, 0, 0), Background = isToday ? TodayTint : null, Child = tap };
            Grid.SetColumn(cell, i % 7);
            Grid.SetRow(cell, i / 7 + 1);
            grid.Children.Add(cell);
        }
        return Ui.Col(9, Ui.Card(grid, 0), Ui.Caption(L.T("Everyday reminders are only counted here. What happens once, or once a week, is written out.")));
    }
}
