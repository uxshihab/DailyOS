using Avalonia;
using Avalonia.Controls;
using Avalonia.Input;
using Avalonia.Layout;
using Avalonia.Media;
using Avalonia.Threading;
using DailyOS.Core;
using FluentIcons.Common;

namespace DailyOS;

/// <summary>Waits for each reminder's time, then floats its card in a corner of the screen, over any app, without taking the keyboard.</summary>
public sealed class PopupCenter(AppState app)
{
    public PopupQueue Queue { get; } = new();
    public List<PopupCard> Cards { get; } = [];
    public event Action<List<PopupItem>>? Due;
    public PopupWindow? Window { get; private set; }
    DispatcherTimer? timer;
    (int X, int Y)? pointerWhenDue;

    public void ReplacePlanned(IEnumerable<PopupItem> items)
    {
        // One that's due this very second isn't in the new plan, so show it first.
        var next = items.ToList();
        FireDue();
        Queue.ReplacePlanned(next, app.Now);
    }

    public void Add(PopupItem item) { Queue.Add(item); Arm(); }

    /// <summary>Answered somewhere else: drop it here too.</summary>
    public void Withdraw(Guid reminder, DateTimeOffset occurrence)
    { Queue.Remove(reminder, occurrence); Dismiss(c => c.Reminder == reminder && c.Occurrence == occurrence && !c.IsPreview); Arm(); }

    public void Arm()
    {
        timer?.Stop();
        timer = null;
        if (Queue.NextFire is not { } next) return;
        // Looking at least once a minute keeps up with sleep and clock changes. Something still
        // here after its time is waiting for a better moment: look again in a second at first.
        var late = app.Now - next;
        var delay = late < TimeSpan.Zero ? TimeSpan.FromSeconds(Math.Clamp(-late.TotalSeconds, 0.05, 60)) : TimeSpan.FromSeconds(late < TypingPause.LongestWait ? 1 : 15);
        timer = new DispatcherTimer { Interval = delay };
        timer.Tick += (_, _) => { FireDue(); Arm(); };
        timer.Start();
    }

    bool firing;
    void FireDue()
    {
        if (firing || Queue.NextFire is not { } next || next > app.Now || ShouldWait(app.Now - next)) return;
        firing = true;
        try { if (Queue.TakeDue(app.Now) is { Count: > 0 } due) Due?.Invoke(due); } finally { firing = false; }
    }

    /// <summary>During a hold or a guided break, and until there's a gap in your typing. DailyOS never looks at
    /// keys: input that arrives while the pointer stays put is taken for typing.</summary>
    bool ShouldWait(TimeSpan overdue)
    {
        if (app.Hold is not null || app.Break is not null) return true;
        if (!app.Prefs.Flag("waitWhileTyping") || !TypingPause.ShouldWait(Platform.Current.Idle, overdue)) { pointerWhenDue = null; return false; }
        var pointer = Platform.Current.Pointer;
        var waits = pointerWhenDue is null || pointerWhenDue == pointer;
        pointerWhenDue = waits ? pointer : null;
        return waits;
    }

    // Cards

    /// <summary>Shows a card, and returns whether it's new on screen.</summary>
    public bool Present(PopupCard card)
    {
        if (!PopupCard.Present(Cards, card)) return false;
        if (Window is null) { Window = new PopupWindow(app, this); UpdateVisibility(); }
        Window.Refresh(card);
        return true;
    }

    public void Dismiss(PopupCard card) => Dismiss(c => c.Id == card.Id);
    public void DismissAll() => Dismiss(_ => true);
    public void Dismiss(Func<PopupCard, bool> matches)
    {
        if (Cards.RemoveAll(c => matches(c)) == 0) return;
        if (Cards.Count > 0) { Window?.Refresh(null); return; }
        Window?.Close();
        Window = null;
    }

    /// <summary>Cards never cover a presentation, a video or a break.</summary>
    public void UpdateVisibility()
    {
        if (Window is null) return;
        if (app.Break is not null || app.Hold == HoldReason.FullScreen) Window.Hide(); else Window.Show();
    }

    /// <summary>Moves what's on screen after a change in Settings, with a sample to show where it went.</summary>
    public void LayoutChanged() { if (Cards.Count == 0) app.Preview(quietly: true); else Window?.Refresh(null); }
}

public sealed record PopupMetrics(double Width, double Tile, double Title, double Body, double Control, double Padding, double Radius, double Gap)
{
    public static PopupMetrics For(string size) => size switch
    {
        "compact" => new(330, 38, 14, 12, 32, 13, 18, 11), "large" => new(470, 62, 19, 15, 46, 20, 26, 18), _ => new(396, 50, 16, 13, 40, 17, 22, 15),
    };
}

/// <summary>The floating stack of cards.</summary>
public sealed class PopupWindow : Window
{
    readonly AppState app;
    readonly PopupCenter center;
    readonly StackPanel stack = new() { Spacing = 12, Margin = new(22) };
    PixelRect? area;

    public PopupWindow(AppState app, PopupCenter center)
    {
        (this.app, this.center) = (app, center);
        (Title, ShowActivated, ShowInTaskbar, Topmost, CanResize) = (L.T("DailyOS reminders"), false, false, true, false);
        (WindowDecorations, SizeToContent, Background) = (WindowDecorations.None, SizeToContent.WidthAndHeight, Brushes.Transparent);
        TransparencyLevelHint = [WindowTransparencyLevel.Transparent];
        Content = stack;
        Opened += (_, _) => { Platform.Current.KeepInBackground(this); Place(); };
        SizeChanged += (_, _) => Place();
    }

    string Corner => app.Prefs.Text("popupCorner");
    bool IsRight => Corner.EndsWith("Right");
    bool IsTop => Corner.StartsWith("top");

    void Place()
    {
        if (area is null)
        {
            // The screen you're using: the one with the pointer.
            var (x, y) = Platform.Current.Pointer;
            area = (Screens.ScreenFromPoint(new PixelPoint(x, y)) ?? Screens.Primary)?.WorkingArea;
        }
        if (area is not { } work) return;
        var size = PixelSize.FromSize(ClientSize, RenderScaling);
        Position = new(IsRight ? work.Right - size.Width : work.X, IsTop ? work.Y : work.Bottom - size.Height);
    }

    /// <summary>Shows the cards as they are now; `arrived` makes an entrance.</summary>
    public void Refresh(PopupCard? arrived)
    {
        stack.Children.Clear();
        var metrics = PopupMetrics.For(app.Prefs.Text("popupSize"));
        foreach (var card in center.Cards.Take(PopupCard.MaxVisible))
        {
            var view = card.Weekly is { } week ? WeeklyView(card, week, metrics) : CardView(app, card, metrics);
            stack.Children.Add(view);
            if (card != arrived || card.Animation == AlertAnimation.None) continue;
            double side = IsRight ? 1 : -1, up = IsTop ? -1 : 1;
            Ui.Enter(view, card.Animation == AlertAnimation.Slide ? new(side * 120, 0) : new(0, up * (card.Animation == AlertAnimation.Bounce ? 34 : 14)), card.Animation == AlertAnimation.Bounce ? 0.5 : 0.4);
        }
        var waiting = center.Cards.Count - PopupCard.MaxVisible;
        if (waiting > 0)
            stack.Children.Add(new Border
            {
                Background = Ui.CardFill, CornerRadius = new(13), Padding = new(12, 5), HorizontalAlignment = IsRight ? HorizontalAlignment.Right : HorizontalAlignment.Left,
                Child = Ui.Text(waiting == 1 ? L.T("1 more after this") : L.T("%lld more after these", waiting), 12, FontWeight.Medium),
            });
        Place();
    }

    /// <summary>Main button on a glow: near black in light mode, white in dark mode.</summary>
    public static Button Ink(string text, Symbol icon, double height, Action action, bool fill = true)
    {
        var button = Ui.Button(text, action, Ui.Kind.Primary, icon, height, fill);
        button.Background = Ui.Dark ? Brushes.White : Ui.Fill(0x171717);
        var color = Ui.Dark ? Ui.Fill(0x0D0D0D) : Brushes.White;
        foreach (var child in ((StackPanel)button.Content!).Children) if (child is TextBlock text1) text1.Foreground = color; else if (child is FluentIcons.Avalonia.SymbolIcon symbol) symbol.Foreground = color;
        return button;
    }

    public static IBrush Frosted => Ui.Dark ? Ui.Fill(0x141414, 0.72) : Ui.Fill(0xFFFFFF, 0.82);
    public static Button Soft(string text, double height, Action action, bool fill = false) { var button = Ui.Button(text, action, height: height, fill: fill); button.Background = Frosted; return button; }

    static Border Raised(Control card, double radius) { var border = (Border)card; border.BoxShadow = BoxShadows.Parse(Ui.Dark ? "0 8 22 0 #80000000" : "0 8 22 0 #38000000"); return border; }

    Control WeeklyView(PopupCard card, WeeklySummary week, PopupMetrics metrics)
    {
        var close = Ui.IconButton(Symbol.Dismiss, L.T("Close"), () => center.Dismiss(card));
        close.VerticalAlignment = VerticalAlignment.Top;
        var body = Ui.Col(metrics.Gap,
            Ui.Bar(Ui.Tile(Symbol.CalendarCheckmark, Ui.Hex(0x1D7D8F), metrics.Tile), Ui.Col(3, Ui.Head(card.Title, metrics.Title), Ui.Text($"{Fmt.DayMonth(week.Days[0].Day)} – {Fmt.DayMonth(week.Days[^1].Day)}", metrics.Body, color: Ui.Secondary)), close, 14),
            WeekView.Content(week),
            Ink(L.T("Open Insights"), Symbol.DataBarVertical, metrics.Control, () => { center.Dismiss(card); app.ShowWindow("insights"); }));
        return Raised(Glow.Card(Glow.Brand(0.75), body, metrics.Radius, metrics.Padding), metrics.Radius).Sized(Math.Max(metrics.Width, 396));
    }

    public static Control CardView(AppState app, PopupCard card, PopupMetrics metrics)
    {
        var compact = metrics.Tile < 45;
        var when = card.IsPreview ? L.T("Preview") : Fmt.Time(card.Occurrence);
        var isSummary = card.Reminder is null && !card.IsPreview;
        var close = Ui.IconButton(Symbol.Dismiss, L.T("Close. It stays due on Today."), () => app.Popups.Dismiss(card));
        close.VerticalAlignment = VerticalAlignment.Top;
        var text = Ui.Col(3, Ui.Text(card.Title, metrics.Title, FontWeight.SemiBold, wrap: true, lines: compact ? 1 : 2),
            Ui.Text(compact && !isSummary ? $"{when} · {card.Body}" : card.Body, metrics.Body, color: Ui.Secondary, wrap: true, lines: compact ? 1 : 4),
            isSummary || compact ? null : Ui.Text($"{when} · {card.Category.Title()}", metrics.Body - 1, color: Ui.Secondary));
        text.VerticalAlignment = VerticalAlignment.Center;
        var tile = Ui.Tile(card.Category, metrics.Tile);
        tile.VerticalAlignment = VerticalAlignment.Top;
        Control actions = isSummary
            ? Ink(L.T("Show Today"), Symbol.CalendarToday, metrics.Control, () => { app.Popups.Dismiss(card); app.ShowWindow("today"); })
            : Actions(app, card.SnoozeMinutes, metrics.Control, app.GuideFor(card) is { } guide ? () => app.StartBreak(card, guide) : null,
                () => app.Answer(card, LogStatus.Completed), minutes => app.Answer(card, LogStatus.Snoozed, minutes), () => app.Answer(card, LogStatus.Skipped));
        return Raised(Glow.Card(Glow.For(card.Category), Ui.Col(metrics.Gap, Ui.Bar(tile, text, close, 14), actions), metrics.Radius, metrics.Padding), metrics.Radius).Sized(metrics.Width);
    }

    /// <summary>Done, Snooze with other durations behind the arrow, and Skip. With a guided break, Start takes Done's place.</summary>
    public static Control Actions(AppState app, int snoozeMinutes, double height, Action? start, Action done, Action<int?> snooze, Action skip)
    {
        IEnumerable<Ui.MenuEntry> More()
        {
            if (start is not null) { yield return new(L.T("Mark as Done"), done, Symbol.Checkmark); yield return Ui.MenuEntry.Divider; }
            foreach (var minutes in ReminderDraft.SnoozeOptions) yield return new(L.T("Snooze for %@", Fmt.Duration(minutes)), () => snooze(minutes), Symbol.Snooze);
            yield return Ui.MenuEntry.Divider;
            foreach (var entry in app.PauseEntries()) yield return entry;
        }
        var main = start is null ? Ink(L.T("Done"), Symbol.Checkmark, height, done) : Ink(L.T("Start"), Symbol.Play, height, start);
        var later = Ui.Button(L.T("Snooze"), () => snooze(null), height: height);
        (later.Background, later.CornerRadius, later.Padding) = (Brushes.Transparent, new(height / 2, 0, 0, height / 2), new(15, 0, 6, 0));
        ToolTip.SetTip(later, L.T("Snooze for %@", Fmt.Duration(snoozeMinutes)));
        Button more = null!;
        more = Ui.IconButton(Symbol.ChevronDown, L.T("Other snooze times, and pause"), () =>
        {
            // Active for as long as the menu is open, so a click anywhere else closes it.
            var window = TopLevel.GetTopLevel(more) as Window;
            if (window is TrayPanel panel) { panel.OpenMenu(more, More()); return; }
            window?.Activate();
            Ui.Menu(More()).ShowAt(more);
        }, Math.Min(height, 30));
        var split = new Border { Background = Frosted, CornerRadius = new(height / 2), Height = height, Padding = new(0, 0, 4, 0), Child = Ui.Row(0, later, more) };
        return Ui.Bar(null, main, Ui.Row(8, split, Soft(L.T("Skip"), height, skip)), 8);
    }
}

public static class Sizing { public static T Sized<T>(this T control, double width) where T : Control { control.Width = width; return control; } public static T AtLeft<T>(this T control) where T : Control { control.HorizontalAlignment = HorizontalAlignment.Left; return control; } }

public sealed partial class AppState
{
    public IEnumerable<Ui.MenuEntry> PauseEntries()
    {
        if (PauseText is { } text) { yield return new(L.T("Paused %@", text)); yield return new(L.T("Resume Reminders"), Resume, Symbol.Play); yield break; }
        yield return new(L.T("Pause All Reminders"));
        foreach (var option in Enum.GetValues<PauseOption>()) yield return new(option.Title(), () => PauseFor(option), Symbol.Pause);
    }

    // Guided breaks

    public sealed record BreakSession(PopupCard Card, BreakKind Kind, DateTimeOffset Start, double Seconds) { public bool IsFinished { get; set; } }
    public BreakSession? Break { get; private set; }
    readonly List<BreakWindow> breakWindows = [];
    public IReadOnlyList<BreakWindow> BreakWindows => breakWindows;

    public BreakKind? GuideFor(PopupCard card) => Prefs.Flag("guidedBreaks") && (card.Reminder is not null || card.IsPreview) ? BreakGuide.For(card.Category, card.Title) : null;

    /// <summary>Covers the screens with a countdown. The reminder is marked done when it ends.</summary>
    public void StartBreak(PopupCard card, BreakKind kind, int? seconds = null)
    {
        if (Break is not null) return;
        Popups.Dismiss(card);
        Break = new(card, kind, Now, seconds ?? kind switch
        {
            BreakKind.Eyes => Math.Max(Prefs.Number("eyeBreakSeconds"), 5), BreakKind.Movement => Math.Max(Prefs.Number("movementBreakSeconds"), 5), _ => BreakGuide.BreathingSeconds,
        });
        Popups.UpdateVisibility();
        var first = new BreakWindow(this, main: true);
        breakWindows.Add(first);
        first.Show();
        var (x, y) = Platform.Current.Pointer;
        var screens = first.Screens.All;
        var main = first.Screens.ScreenFromPoint(new PixelPoint(x, y)) ?? first.Screens.Primary;
        if (main is not null) first.Cover(main);
        foreach (var screen in screens.Where(s => s != main)) { var other = new BreakWindow(this, main: false); breakWindows.Add(other); other.Show(); other.Cover(screen); }
        first.Activate();
    }

    /// <summary>Time's up, or "I'm Done": marks the reminder done and closes after a moment.</summary>
    public async void FinishBreak()
    {
        if (Break is not { IsFinished: false } session) return;
        session.IsFinished = true;
        if (!session.Card.IsPreview && session.Card.Reminder is { } id && Store.Reminder(id) is { } reminder) Complete(reminder, session.Card.Occurrence);
        Play(DefaultSound);
        foreach (var window in breakWindows) window.ShowFinished();
        await Task.Delay(1600);
        CloseBreak();
    }

    /// <summary>Leaves early. The reminder's card comes back, so nothing is lost.</summary>
    public void CancelBreak()
    {
        if (Break is not { IsFinished: false } session) return;
        CloseBreak();
        if (!session.Card.IsPreview && !IsPaused) Popups.Present(session.Card);
    }

    void CloseBreak()
    {
        Break = null;
        foreach (var window in breakWindows.ToList()) window.Leave();
        breakWindows.Clear();
        Popups.UpdateVisibility();
        Popups.Arm();
    }

    public void PreviewBreak() => StartBreak(new() { Occurrence = Now, Title = L.T("20-20-20 eye break"), Category = ReminderCategory.EyeCare, IsPreview = true }, BreakKind.Eyes);
}

/// <summary>A guided break over a whole screen: the countdown where the pointer is, a plain glow elsewhere.</summary>
public sealed class BreakWindow : Window
{
    readonly AppState app;
    readonly DispatcherTimer timer = new() { Interval = TimeSpan.FromMilliseconds(33) };
    readonly ContentControl middle = new() { HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Center };
    bool leaving;

    public BreakWindow(AppState app, bool main)
    {
        this.app = app;
        var session = app.Break!;
        (Title, ShowInTaskbar, Topmost, CanResize, WindowDecorations, ShowActivated) = (L.T("DailyOS break"), false, true, false, WindowDecorations.None, main);
        (Width, Height) = (900, 600);
        Content = new Panel { Children = { Glow.For(session.Card.Category, 0.9), middle } };
        Ui.Enter((Control)Content, default, 0.6);
        // Alt+F4 leaves the break like Esc does.
        Closing += (_, e) => { if (!leaving) { e.Cancel = true; app.CancelBreak(); } };
        if (!main) return;

        var number = Ui.Text("", 76, FontWeight.Light);
        var step = Ui.Text("", 24, FontWeight.Medium);
        var ring = new Panel { Width = 260, Height = 260 };
        var finish = PopupWindow.Ink(L.T("I'm Done"), Symbol.Checkmark, 42, app.FinishBreak, fill: false);
        var leave = PopupWindow.Soft(L.T("Not Now"), 42, app.CancelBreak);
        ToolTip.SetTip(leave, L.T("Close this break. The reminder stays due."));
        var column = Ui.Col(26, Ui.Text(session.Card.Title, 18, color: Ui.Secondary), ring, step, Ui.Row(12, finish, leave));
        foreach (var child in column.Children) child.HorizontalAlignment = HorizontalAlignment.Center;
        middle.Content = column;
        void Draw()
        {
            var elapsed = (app.Now - session.Start).TotalSeconds;
            if (elapsed >= session.Seconds) { app.FinishBreak(); return; }
            (number.Text, step.Text) = (BreakGuide.Remaining(elapsed, session.Seconds), BreakGuide.Step(session.Kind, elapsed, session.Seconds));
            var children = new Controls { new Ring { Progress = 1 - elapsed / session.Seconds, Thickness = 9, Tint = Ui.Of(session.Card.Category) } };
            if (session.Kind == BreakKind.Breathing)
            {
                var size = 90 + 120 * BreakGuide.Breath(elapsed);
                children.Add(new Border { Width = size, Height = size, CornerRadius = new(size / 2), Background = Ui.Fill(Ui.Of(session.Card.Category), 0.22), HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Center });
            }
            ring.Children.Clear();
            ring.Children.AddRange(children);
            number.HorizontalAlignment = HorizontalAlignment.Center;
            ring.Children.Add(number);
        }
        Draw();
        timer.Tick += (_, _) => { if (!session.IsFinished) Draw(); };
        timer.Start();
        KeyDown += (_, e) => { if (e.Key == Key.Escape) app.CancelBreak(); };
    }

    public void Cover(Avalonia.Platform.Screen screen)
    {
        Position = screen.Bounds.Position;
        (Width, Height) = (screen.Bounds.Width / screen.Scaling, screen.Bounds.Height / screen.Scaling);
    }

    public void ShowFinished()
    {
        timer.Stop();
        if (middle.Content is null) return;
        var done = Ui.Col(18, Ui.Icon(Symbol.CheckmarkCircle, 92, Ui.Primary, true), Ui.Text(L.T("Well done"), 30, FontWeight.SemiBold));
        foreach (var child in done.Children) child.HorizontalAlignment = HorizontalAlignment.Center;
        middle.Content = done;
    }

    public void Leave() { leaving = true; timer.Stop(); Close(); }
}
