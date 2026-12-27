using Avalonia;
using Avalonia.Controls;
using Avalonia.Layout;
using Avalonia.Media;
using DailyOS.Core;
using FluentIcons.Common;

namespace DailyOS;

/// <summary>The week in one look: a ring, seven small bars, and what stood out.</summary>
public static class WeekView
{
    public static Control Content(WeeklySummary week)
    {
        var change = week.Change ?? 0;
        var trend = change == 0 ? Symbol.ArrowRight : change > 0 ? Symbol.ArrowTrending : Symbol.ArrowTrendingDown;
        var trendColor = change < 0 ? Ui.Orange : Ui.AccentFill;
        var text = Ui.Col(3, Ui.Text(week.Headline, 17, FontWeight.SemiBold), week.Total == 0 ? null : Ui.Text(week.DoneText, 13, color: Ui.Secondary),
            week.Comparison is { } comparison ? Ui.Row(6, Ui.Icon(trend, 14, trendColor), Ui.Text(comparison, 12, FontWeight.Medium, trendColor)) : null);
        var column = Ui.Col(14, Ui.Bar(week.Total == 0 ? null : Ring.With(week.Rate, 68, 8, Ui.Accent, Ui.Text(Fmt.Percent(week.Rate), 16, FontWeight.Bold)), text, null, 16));
        text.VerticalAlignment = VerticalAlignment.Center;
        if (week.Total > 0)
            column.Children.Add(Ui.Columns(8, [.. week.Days.Select(day =>
            {
                var bar = new Panel { Height = 44, Children = { new Border { CornerRadius = new(4), Background = Ui.Fill(Ui.Dark ? 0xFFFFFFu : 0u, 0.08) }, new Border { CornerRadius = new(4), Background = Ui.AccentFill, Height = 44 * (day.Rate ?? 0), VerticalAlignment = VerticalAlignment.Bottom } } };
                var name = Ui.Text(Fmt.WeekdayName(Cal.Weekday(day.Day)), 11, FontWeight.Medium, Ui.Secondary);
                name.HorizontalAlignment = HorizontalAlignment.Center;
                var item = Ui.Col(4, bar, name);
                ToolTip.SetTip(item, $"{Fmt.LongDate(day.Day)}\n{(day.Rate is { } rate ? L.T("%@ completed", Fmt.Percent(rate)) : L.T("No scheduled reminders"))}");
                return (Control)item;
            })]));
        if (week.StreakText is { } streak) column.Children.Add(Ui.Bar(Ui.Icon(Symbol.Fire, 16, Ui.Orange, true), Ui.Text(streak, 13, wrap: true), null, 8));
        if (week.MissedText is { } missed) column.Children.Add(Ui.Bar(Ui.Icon(Symbol.ErrorCircle, 16, Ui.Secondary, true), Ui.Text(missed, 13, wrap: true), null, 8));
        return column;
    }
}

/// <summary>Values from 0 to 100% over time, as columns or as a line, with a tooltip for each.</summary>
public sealed class PercentChart : Grid
{
    sealed class Plot(IReadOnlyList<double> values, bool line, double? average) : Control
    {
        public override void Render(DrawingContext context)
        {
            var (width, height) = (Bounds.Width, Bounds.Height);
            foreach (var level in new[] { 0.0, 0.5, 1 }) context.DrawLine(new Pen(Ui.CardLine, 1), new(0, Y(level)), new(width, Y(level)));
            double Y(double value) => Math.Round((1 - value) * height) + 0.5;
            if (average is > 0) context.DrawLine(new Pen(Ui.Secondary, 1.5, new DashStyle([4, 2.7], 0)), new(0, Y(average.Value)), new(width, Y(average.Value)));
            if (!line || values.Count == 0) return;
            var points = values.Select((v, i) => new Point((i + 0.5) * width / values.Count, Y(v))).ToList();
            var (path, area) = (new StreamGeometry(), new StreamGeometry());
            using (var stroke = path.Open()) { stroke.BeginFigure(points[0], false); foreach (var point in points.Skip(1)) stroke.LineTo(point); stroke.EndFigure(false); }
            using (var fill = area.Open()) { fill.BeginFigure(new(points[0].X, height), true); foreach (var point in points) fill.LineTo(point); fill.LineTo(new(points[^1].X, height)); fill.EndFigure(true); }
            context.DrawGeometry(Ui.Fill(Ui.Accent, 0.1), null, area);
            context.DrawGeometry(null, new Pen(Ui.AccentFill, 2, lineCap: PenLineCap.Round, lineJoin: PenLineJoin.Round), path);
            foreach (var point in points) context.DrawEllipse(Ui.AccentFill, new Pen(Ui.CardFill, 2), point, 5, 5);
        }
    }

    public PercentChart(IReadOnlyList<(string Label, string Tip, double Value)> data, double height, bool line = false, double? average = null)
    {
        (ColumnDefinitions, RowDefinitions, ColumnSpacing, RowSpacing) = (new("Auto,*"), new($"{height},Auto"), 10, 7);
        // Room above for the 100% label.
        Margin = new(0, 8, 0, 0);
        var axis = new Panel { Width = 40 };
        foreach (var level in new[] { 0.0, 0.5, 1 })
        {
            var label = Ui.Text(Fmt.Percent(level), 11, color: Ui.Secondary);
            (label.HorizontalAlignment, label.VerticalAlignment, label.Margin) = (HorizontalAlignment.Right, VerticalAlignment.Top, new(0, (1 - level) * height - 8, 0, -20));
            axis.Children.Add(label);
        }
        var columns = new Grid();
        var labels = new Grid();
        var every = data.Count > 14 ? 5 : 1;
        for (var i = 0; i < data.Count; i++)
        {
            var (label, tip, value) = data[i];
            columns.ColumnDefinitions.Add(new(GridLength.Star));
            labels.ColumnDefinitions.Add(new(GridLength.Star));
            // The whole band answers the pointer, not only the mark.
            var band = new Border { Background = Brushes.Transparent, Padding = new(data.Count > 14 ? 3 : 6, 0), Child = line ? null : new Border { MaxWidth = 24, HorizontalAlignment = HorizontalAlignment.Stretch, CornerRadius = new(4, 4, 0, 0), Background = Ui.AccentFill, Height = Math.Round(value * height), VerticalAlignment = VerticalAlignment.Bottom } };
            band.PointerEntered += (_, _) => band.Background = Ui.Subtle;
            band.PointerExited += (_, _) => band.Background = Brushes.Transparent;
            ToolTip.SetTip(band, $"{tip}\n{L.T("%@ completed", Fmt.Percent(value))}");
            ToolTip.SetShowDelay(band, 80);
            SetColumn(band, i);
            columns.Children.Add(band);
            if (i % every != 0) continue;
            var text = Ui.Text(label, 11, color: Ui.Secondary);
            text.HorizontalAlignment = HorizontalAlignment.Center;
            SetColumn(text, i);
            if (every > 1) { SetColumnSpan(text, Math.Min(every, data.Count - i)); text.HorizontalAlignment = HorizontalAlignment.Left; }
            labels.Children.Add(text);
        }
        var plot = new Plot([.. data.Select(d => d.Value)], line, average);
        // Columns sit under the average line; a line chart's hover bands sit under its line.
        var stack = new Panel { Children = { columns, plot } };
        plot.IsHitTestVisible = false;
        SetColumn(stack, 1); SetColumn(labels, 1); SetRow(labels, 1);
        Children.AddRange([axis, stack, labels]);
    }
}

/// <summary>Parts of a whole, with the total's main share in the middle.</summary>
public sealed class Donut(IReadOnlyList<(int Value, IBrush Color)> slices) : Control
{
    public override void Render(DrawingContext context)
    {
        const double thickness = 24;
        double total = slices.Sum(s => s.Value), radius = Math.Min(Bounds.Width, Bounds.Height) / 2 - thickness / 2, from = 0;
        var shown = slices.Where(s => s.Value > 0).ToList();
        if (shown.Count == 1) { context.DrawEllipse(null, new Pen(shown[0].Color, thickness), new(Bounds.Width / 2, Bounds.Height / 2), radius, radius); return; }
        Point At(double share) => new(Bounds.Width / 2 + radius * Math.Sin(share * 2 * Math.PI), Bounds.Height / 2 - radius * Math.Cos(share * 2 * Math.PI));
        var gap = 2 / (2 * Math.PI * radius);
        foreach (var (value, color) in shown)
        {
            var to = from + value / total;
            var (a, b) = (from + gap / 2, Math.Max(to - gap / 2, from + gap / 2 + 0.002));
            var arc = new StreamGeometry();
            using (var path = arc.Open()) { path.BeginFigure(At(a), false); path.ArcTo(At(b), new(radius, radius), 0, b - a > 0.5, SweepDirection.Clockwise); path.EndFigure(false); }
            context.DrawGeometry(null, new Pen(color, thickness), arc);
            from = to;
        }
    }
}

public sealed class InsightsPage(AppState app) : Page(app)
{
    int days = 7;

    protected override Control Build()
    {
        var habits = App.Store.Habits.Where(h => !h.IsArchived).ToList();
        var column = Ui.Col(18, Ui.Header(L.T("Report"), L.T("How your days have been going."), Ui.Segments([(7, L.T("7 Days")), (30, L.T("30 Days"))], days, d => { days = d; Refresh(); })));
        if (App.Store.Reminders.Count == 0 && App.Store.Logs.Count == 0 && habits.Count == 0)
        {
            column.Children.Add(Ui.Card(Ui.Empty(Symbol.DataBarVertical, L.T("Nothing to report yet"), L.T("Add reminders or habits and complete them — your trends will appear here.")), 24));
            return column;
        }
        var insights = new Insights(App.Store.Reminders, App.Store.Logs.Where(l => l.Occurrence >= Cal.Start(Today.AddDays(-60))));
        var daily = insights.Daily(days, Today);
        var (outcomes, average) = (insights.Outcomes(days, Now), insights.AverageRate(days, Today));
        var progress = habits.Select(h => (Habit: h, Progress: App.Store.Progress(h))).ToList();
        var best = progress.Select(p => p.Progress.CurrentStreak(Today)).DefaultIfEmpty(0).Max();
        column.Children.Add(Ui.Tiled(160, 12,
        [
            Parts.Stat(L.T("Avg. completion"), Fmt.Percent(average), L.T("Last %lld days", days), Symbol.TopSpeed, Ui.AccentFill), Parts.Stat(L.T("Completed"), L.N(outcomes.Completed), L.T("Reminders done"), Symbol.CheckmarkCircle, Ui.Green),
            Parts.Stat(L.T("Skipped"), L.N(outcomes.Skipped), L.T("%lld left blank", outcomes.Missed), Symbol.FastForward, Ui.Orange), Parts.Stat(L.T("Best active streak"), L.N(best), best == 1 ? L.T("day") : L.T("days"), Symbol.Fire, Ui.Red),
        ]));
        if (App.Weekly() is { IsEmpty: false } week) column.Children.Add(Ui.Card(Ui.Col(12, Ui.Section(L.T("Your Week"), L.T("The last 7 days")), WeekView.Content(week))));
        column.Children.Add(Ui.Card(Ui.Col(12, Ui.Section(L.T("Daily Completion"), L.T("Share of scheduled reminders completed each day"), average > 0 ? Ui.Row(6, new Border { Width = 16, Height = 1.5, Background = Ui.Secondary }, Ui.Caption(L.T("Avg %@", Fmt.Percent(average)))) : null),
            new PercentChart([.. daily.Select(d => (days == 7 ? Fmt.WeekdayName(Cal.Weekday(d.Day)) : Fmt.DayMonth(d.Day), Fmt.LongDate(d.Day), d.Rate))], 180, average: average))));

        Control[] pair = [OutcomeCard(outcomes), CategoryCard(insights.Categories(days, Today))];
        if (IsWide) column.Children.Add(Ui.Columns(16, pair)); else column.Children.AddRange(pair);
        column.Children.Add(Ui.Card(Ui.Col(12, Ui.Section(L.T("Weekly Consistency"), L.T("Average daily completion over the last 8 weeks")),
            new PercentChart([.. insights.Weekly(8, Today, Fmt.FirstWeekday).Select(w => (Fmt.DayMonth(w.WeekStart), $"{Fmt.DayMonth(w.WeekStart)} – {Fmt.DayMonth(w.WeekStart.AddDays(6))}", w.Rate))], 150, line: true))));

        var streaks = Ui.Col(12, Ui.Section(L.T("Habit Streaks"), L.T("Current streak against personal best")));
        if (habits.Count == 0) streaks.Children.Add(Ui.Empty(Symbol.Fire, L.T("No habits yet")));
        foreach (var (habit, p) in progress.OrderByDescending(p => p.Progress.CurrentStreak(Today)))
        {
            var (current, longest) = (p.CurrentStreak(Today), p.LongestStreak(Today));
            streaks.Children.Add(Ui.Bar(Ui.Row(10, Ui.Tile(habit, 26), Ui.Text(habit.Name, 13).Sized(170)), Meter(longest == 0 ? 0 : (double)current / longest, Ui.Fill(Ui.Of(habit.Tint)), Ui.Fill(Ui.Of(habit.Tint), 0.15)), Ui.Text($"{L.N(current)} / {L.N(longest)} {L.T("days")}", 12, color: Ui.Secondary)));
        }
        column.Children.Add(Ui.Card(streaks));
        return column;
    }

    /// <summary>A bar that fills from the left to a share of its width.</summary>
    static Control Meter(double share, IBrush fill, IBrush track)
    {
        var grid = new Grid { Height = 10, ColumnDefinitions = [new(new GridLength(Math.Max(share, 0.0001), GridUnitType.Star)), new(new GridLength(Math.Max(1 - share, 0.0001), GridUnitType.Star))] };
        var back = new Border { Background = track, CornerRadius = new(4) };
        Grid.SetColumnSpan(back, 2);
        grid.Children.AddRange([back, new Border { Background = fill, CornerRadius = new(4), IsVisible = share > 0 }]);
        return grid;
    }

    static Control OutcomeCard(Outcomes outcomes)
    {
        (string Name, int Value, IBrush Color)[] slices = [(L.T("Completed"), outcomes.Completed, Ui.AccentFill), (L.T("Skipped"), outcomes.Skipped, Ui.Fill(0xE08600)), (L.T("Left blank"), outcomes.Missed, Ui.Fill(0x8E8E93, 0.6))];
        var column = Ui.Col(12, Ui.Section(L.T("Answers"), L.T("Past reminders in this range")));
        if (outcomes.Total == 0) { column.Children.Add(Ui.Empty(Symbol.DataPie, L.T("No activity yet"))); return Ui.Card(column); }
        var label = Ui.Col(0, Ui.Text(Fmt.Percent((double)outcomes.Completed / outcomes.Total), 20, FontWeight.SemiBold), Ui.Caption(L.T("done")));
        foreach (var child in label.Children) child.HorizontalAlignment = HorizontalAlignment.Center;
        (label.HorizontalAlignment, label.VerticalAlignment) = (HorizontalAlignment.Center, VerticalAlignment.Center);
        var legend = Ui.Col(9, [.. slices.Select(s => (Control)Ui.Bar(new Border { Width = 9, Height = 9, CornerRadius = new(4.5), Background = s.Color }, Ui.Text(s.Name, 13), Ui.Text($"{L.N(s.Value)} · {Fmt.Percent((double)s.Value / outcomes.Total)}", 13, color: Ui.Secondary), 8))]);
        legend.VerticalAlignment = VerticalAlignment.Center;
        column.Children.Add(Ui.Bar(new Panel { Width = 150, Height = 150, Children = { new Donut([.. slices.Select(s => (s.Value, s.Color))]), label } }, legend, null, 24));
        return Ui.Card(column);
    }

    static Control CategoryCard(List<CategoryPerformance> stats)
    {
        var column = Ui.Col(12, Ui.Section(L.T("By kind"), L.T("How much of each was done")));
        if (stats.Count == 0) column.Children.Add(Ui.Empty(Symbol.Grid, L.T("No scheduled reminders")));
        foreach (var group in stats.GroupBy(s => Friends.Of(s.Category)).OrderBy(g => g.Key))
        {
            var (done, scheduled) = (group.Sum(s => s.Completed), group.Sum(s => s.Scheduled));
            var rate = (double)done / scheduled;
            var row = Ui.Bar(Ui.Row(9, new Border { Width = 24, Child = Pictures.Icon(group.Key, 1.5) }, Ui.Text(group.Key.Title(), 12.5, color: Ui.Secondary).Sized(66)), Meter(rate, Ui.Fill((uint)Sprites.Color(group.Key)), Ui.Subtle), Ui.Text(Fmt.Percent(rate), 12, color: Ui.Secondary).Sized(38), 10);
            ToolTip.SetTip(row, $"{group.Key.Title()}\n{L.T("%lld of %lld done", done, scheduled)}");
            row.Background = Brushes.Transparent;
            column.Children.Add(row);
        }
        return Ui.Card(column);
    }
}
