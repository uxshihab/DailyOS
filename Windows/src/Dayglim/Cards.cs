using Avalonia;
using Avalonia.Controls;
using Avalonia.Layout;
using Avalonia.Media;
using Dayglim.Core;
using FluentIcons.Common;

namespace Dayglim;

/// <summary>A box with stepped corners, as if it were drawn in large square pixels.</summary>
public sealed class PixelBox : Control
{
    public static readonly StyledProperty<IBrush?> FillProperty = AvaloniaProperty.Register<PixelBox, IBrush?>(nameof(Fill));
    static PixelBox() => AffectsRender<PixelBox>(FillProperty);

    public IBrush? Fill { get => GetValue(FillProperty); set => SetValue(FillProperty, value); }
    /// <summary>One square, and how many of them a corner has.</summary>
    public double Pixel { get; init; } = 4;
    public int Steps { get; init; } = 2;

    public override void Render(DrawingContext context)
    {
        double w = Bounds.Width, h = Bounds.Height;
        List<Point> corner = [new(w - Steps * Pixel, 0)];
        for (var k = 1; k <= Steps; k++) corner.AddRange([new(w - (Steps - k + 1) * Pixel, k * Pixel), new(w - (Steps - k) * Pixel, k * Pixel)]);
        // The top right corner, and its mirror images around the box.
        IEnumerable<Point> points = [.. corner, .. corner.AsEnumerable().Reverse().Select(p => new Point(p.X, h - p.Y)), .. corner.Select(p => new Point(w - p.X, h - p.Y)), .. corner.AsEnumerable().Reverse().Select(p => new Point(w - p.X, p.Y))];
        context.DrawGeometry(Fill, null, new PolylineGeometry(points, true));
    }
}

/// <summary>Makes reminder cards, in the look chosen in Settings.</summary>
public sealed class CardMaker(AppState app, PopupCenter center)
{
    public sealed record Made(Control View, StackPanel? Dots);

    public bool MenuIsOpen { get; private set; }
    public Action? OpensMenu { get; init; }

    public Made Make(PopupCard card, PopupMetrics metrics, CardStyle style) => card.Weekly is { } week ? new(Weekly(card, week, metrics), null) : Reminder(card, metrics, style);

    static StackPanel Dots(PopupCard card, double share) { var dots = Ui.Row(5); for (var i = 0; i < 5; i++) dots.Children.Add(new Border { Width = 8, Height = 8 }); FillDots(dots, card, share); return dots; }
    public static void FillDots(StackPanel dots, PopupCard card, double share)
    { for (var i = 0; i < 5; i++) ((Border)dots.Children[i]).Background = i < Math.Ceiling(share * 5) ? Ui.Fill((uint)Sprites.Color(Friends.Of(card.Category))) : Ui.Dark ? Ui.Fill(0xFFFFFF, 0.16) : Ui.Fill(0x000000, 0.13); }

    static Border Raised(Control content, double radius) => new()
    {
        CornerRadius = new(radius), Background = Ui.Dark ? Ui.Fill(0x242428) : Brushes.White, BorderBrush = Ui.CardLine, BorderThickness = new(Ui.Dark ? 1 : 0),
        BoxShadow = BoxShadows.Parse(Ui.Dark ? "0 8 22 0 #80000000" : "0 8 22 0 #38000000"), Child = new Border { CornerRadius = new(radius), ClipToBounds = true, Child = content },
    };

    Control Weekly(PopupCard card, WeeklySummary week, PopupMetrics metrics)
    {
        var close = Ui.IconButton(Symbol.Dismiss, L.T("Close"), () => center.Dismiss(card));
        close.VerticalAlignment = VerticalAlignment.Top;
        var body = Ui.Col(metrics.Padding - 2,
            Ui.Bar(Ui.Tile(Symbol.CalendarCheckmark, Ui.Hex(0x2F86FF), 44), Ui.Col(3, Ui.Head(card.Title, metrics.Title), Ui.Text($"{Fmt.DayMonth(week.Days[0].Day)} – {Fmt.DayMonth(week.Days[^1].Day)}", metrics.Body, color: Ui.Secondary)), close, 14),
            WeekView.Content(week),
            Ui.Button(L.T("Open Report"), () => { center.Dismiss(card); app.ShowWindow("insights"); }, Ui.Kind.Primary, tall: metrics.Control, fill: true));
        return Raised(new Border { Padding = new(metrics.Padding), Child = body }, metrics.Radius).Sized(Math.Max(metrics.Width, 396));
    }

    /// <summary>The friend acts the reminder out, beside its words or, sitting on the card's edge, above them.</summary>
    Made Reminder(PopupCard card, PopupMetrics metrics, CardStyle style)
    {
        var compact = metrics.Picture < 100;
        var friend = Friends.Of(card.Category);
        var isSummary = card.Reminder is null && !card.IsPreview;
        var asks = card.WaitsForAnswer || app.KeepsReport || isSummary;
        var isPixel = style == CardStyle.Pixel;
        var paint = CardPaint.Of(friend, Ui.Dark);
        IBrush words = isPixel ? Ui.Fill((uint)paint.Words) : Ui.Primary, quiet = isPixel ? Ui.Fill((uint)paint.Quiet) : Ui.Secondary;

        var title = Ui.Text(card.Title, metrics.Title, FontWeight.SemiBold, words, wrap: true, lines: compact ? 1 : 2);
        if (isPixel) Ui.InPixels(title, metrics.PixelTitle);
        var text = Ui.Col(3, title, Ui.Text(card.Body, metrics.Body, isPixel ? FontWeight.Medium : FontWeight.Normal, quiet, wrap: true, lines: compact ? 1 : 3));
        text.VerticalAlignment = VerticalAlignment.Center;
        if (!compact) text.Margin = new(0, 0, 14, 0);

        // One that was held for a while says when it was due.
        var late = !card.IsPreview && !isSummary && app.Now - card.Occurrence > TimeSpan.FromMinutes(5) ? Ui.Caption(Fmt.Time(card.Occurrence), quiet) : null;
        var dots = card.LeavesByItself() ? Dots(card, center.TimeLeft(card)) : null;
        var time = dots is null && late is null ? null : Ui.Row(10, dots, late);
        void ShowToday() { center.Dismiss(card); app.ShowWindow("today"); }
        Control actions = isSummary ? isPixel ? Ui.PixelButton(L.T("Show Today"), ShowToday, metrics.Control) : Ui.Button(L.T("Show Today"), ShowToday, Ui.Kind.Primary, tall: metrics.Control, fill: true)
            : Actions(card, metrics.Control, isPixel);
        Control bottom;
        Action<bool>? reveal = null;
        if (asks) bottom = Ui.Col(compact ? 6 : 10, time, actions);
        else
        {
            // The buttons are there for whoever points at the card, in the dots' place, so nothing moves.
            var resting = new Border { Height = metrics.Control, Child = time };
            (actions.IsVisible, bottom) = (false, new Panel { Children = { resting, actions } });
            reveal = on => (resting.IsVisible, actions.IsVisible) = (!on, on);
        }
        var side = new DockPanel { Children = { bottom, text } };
        DockPanel.SetDock(bottom, Dock.Bottom);
        bottom.Margin = new(0, compact ? 6 : 10, 0, 0);

        var close = Ui.IconButton(Symbol.Dismiss, card.LeavesByItself() ? L.T("Close") : L.T("Close. It isn't marked as done."), () => center.Dismiss(card), 24, quiet);
        (close.VerticalAlignment, close.HorizontalAlignment, close.Margin, close.Opacity) = (VerticalAlignment.Top, HorizontalAlignment.Right, new(0, 7, 7, 0), 0);

        var moves = card.Animation != AlertAnimation.None;
        var picture = new PixelView(t => FriendScene.Draw(friend, moves ? t : null, alone: style != CardStyle.Scene), () => center.SecondsUp(card)) { Plays = moves, Width = metrics.Picture };
        Control view;
        if (style == CardStyle.OnTop)
        {
            side.Margin = new(metrics.Padding + 4, metrics.Padding, metrics.Padding + 4, metrics.Padding);
            // Their feet are in front of the edge they sit on.
            picture.Height = metrics.Picture;
            (picture.VerticalAlignment, picture.HorizontalAlignment, picture.Margin) = (VerticalAlignment.Top, HorizontalAlignment.Left, new(metrics.Radius * 0.7, 0, 0, 0));
            var below = Raised(new Panel { Children = { side, close } }, metrics.Radius);
            below.Margin = new(0, metrics.Picture * 0.905, 0, 0);
            view = new Panel { Children = { below, picture } };
        }
        else
        {
            side.MinHeight = compact ? 84 : metrics.Picture * 0.9;
            side.Margin = new(metrics.Padding, metrics.Padding - 2, metrics.Padding, metrics.Padding - 2);
            if (isPixel) (picture.Height, picture.VerticalAlignment, side.Margin) = (metrics.Picture, VerticalAlignment.Center, new(2, metrics.Padding - 4, metrics.Padding - 2, metrics.Padding - 4));
            var grid = new Grid { ColumnDefinitions = new("Auto,*") };
            Grid.SetColumn(side, 1);
            Grid.SetColumnSpan(close, 2);
            grid.Children.AddRange([picture, side, close]);
            var pixel = metrics.Pixel;
            grid.Margin = isPixel ? new(pixel, pixel, pixel, pixel * 2) : default;
            view = !isPixel ? Raised(grid, metrics.Radius) : new Panel
            {
                Children =
                {
                    new PixelBox { Pixel = pixel, Fill = Ui.Fill((uint)paint.Drop), Margin = new(0, pixel, 0, 0) }, new PixelBox { Pixel = pixel, Fill = Ui.Fill((uint)paint.Edge), Margin = new(0, 0, 0, pixel) },
                    new PixelBox { Pixel = pixel, Steps = 1, Fill = Ui.Fill((uint)paint.Fill), Margin = new(pixel, pixel, pixel, pixel * 2) }, grid,
                },
            };
        }
        view.Width = metrics.Width;
        view.PointerEntered += (_, _) => { close.Opacity = 1; reveal?.Invoke(true); };
        view.PointerExited += (_, _) => { close.Opacity = 0; reveal?.Invoke(MenuIsOpen); };
        return new(view, dots);
    }

    /// <summary>Done and Later, with other times and Skip behind the arrow. With a guided break, Start takes Done's place.</summary>
    Control Actions(PopupCard card, double height, bool isPixel)
    {
        void Answer(LogStatus status, int? minutes = null) => app.Answer(card, status, minutes);
        var guide = app.GuideFor(card);
        IEnumerable<Ui.MenuEntry> More()
        {
            if (guide is not null) { yield return new(L.T("Mark as Done"), () => Answer(LogStatus.Completed), Symbol.Checkmark); yield return Ui.MenuEntry.Divider; }
            foreach (var minutes in ReminderDraft.SnoozeOptions) yield return new(L.T("Again in %@", Fmt.Duration(minutes)), () => Answer(LogStatus.Snoozed, minutes), Symbol.Clock);
            yield return Ui.MenuEntry.Divider;
            yield return new(L.T("Skip"), () => Answer(LogStatus.Skipped), Symbol.FastForward);
            foreach (var entry in app.PauseEntries()) yield return entry;
        }
        var (word, symbol, act) = guide is { } kind ? (L.T("Start"), Symbol.Play, () => app.StartBreak(card, kind)) : (L.T("Done"), Symbol.Checkmark, (Action)(() => Answer(LogStatus.Completed)));
        var main = isPixel ? Ui.PixelButton(word, act, height) : Ui.Button(word, act, Ui.Kind.Primary, symbol, height, fill: true);
        if (!isPixel) main.Padding = new(12, 0);
        var later = Ui.Button(L.T("Later"), () => Answer(LogStatus.Snoozed), Ui.Kind.Quiet, tall: height);
        later.Padding = new(13, 0, 5, 0);
        if (isPixel) { Ui.InPixels((TextBlock)later.Content!, Ui.PixelLabel(height)); later.CornerRadius = default; }
        ToolTip.SetTip(later, L.T("Again in %@", Fmt.Duration(card.SnoozeMinutes)));
        Button more = null!;
        more = Ui.IconButton(Symbol.ChevronDown, L.T("Other times, skip and pause"), () =>
        {
            OpensMenu?.Invoke();
            var menu = Ui.Menu(More());
            MenuIsOpen = true;
            menu.Closed += (_, _) => MenuIsOpen = false;
            menu.ShowAt(more);
        }, Math.Min(height, 28));
        var others = Ui.Row(0, later, more);
        others.Margin = new(0, 0, 4, 0);
        Control beside = isPixel ? new Panel { Height = height, Children = { new PixelBox { Pixel = Ui.PixelOf(height), Fill = Ui.Dark ? Ui.Fill(0xFFFFFF, 0.14) : Brushes.White }, others } }
            : new Border { Background = Ui.Soft, CornerRadius = new(Ui.RadiusOf(height)), Height = height, Child = others };
        return Ui.Bar(null, main, beside, 7);
    }
}
