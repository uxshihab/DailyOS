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

    sealed class Stay { public DateTimeOffset Since; public double Left, Whole; public bool IsLeaving; }
    readonly Dictionary<Guid, Stay> stays = [];
    readonly DispatcherTimer staying = new() { Interval = TimeSpan.FromMilliseconds(100) };
    readonly System.Diagnostics.Stopwatch sinceTick = new();

    /// <summary>Shows a card, and returns whether it's new on screen.</summary>
    public bool Present(PopupCard card)
    {
        if (!PopupCard.Present(Cards, card)) return false;
        var seconds = CardStay.Seconds(app.Prefs.Number("cardSeconds"));
        stays[card.Id] = new() { Since = app.Now, Left = seconds, Whole = seconds };
        if (Window is null) { Window = new PopupWindow(app, this); UpdateVisibility(); }
        Window.Refresh(card);
        if (!staying.IsEnabled)
        {
            staying.Tick -= Tick;
            staying.Tick += Tick;
            sinceTick.Restart();
            staying.Start();
        }
        return true;
    }

    void Tick(object? sender, EventArgs e) { var passed = sinceTick.Elapsed.TotalSeconds; sinceTick.Restart(); Pass(Math.Min(passed, 0.5)); }

    /// <summary>Uses up the time of the cards on screen, and lets go of those that have none left.
    /// Time stands still while you point at a card, use its menu, or can't see it.</summary>
    public void Pass(double seconds)
    {
        if (Window is not { IsVisible: true } window || window.IsHeld) return;
        foreach (var card in Cards.Take(PopupCard.MaxVisible).ToList())
        {
            if (!card.LeavesByItself() || stays.GetValueOrDefault(card.Id) is not { IsLeaving: false } stay) continue;
            stay.Left -= seconds;
            if (stay.Left > 0) { window.ShowTimeLeft(card, stay.Left / stay.Whole); continue; }
            stay.IsLeaving = true;
            window.Leave(card, () => Dismiss(card));
        }
    }

    /// <summary>Seconds a card has been up, which is how far its friend is with acting it out.</summary>
    public double Shown(PopupCard card) => stays.GetValueOrDefault(card.Id) is { } stay ? (app.Now - stay.Since).TotalSeconds : 0;
    public double TimeLeft(PopupCard card) => stays.GetValueOrDefault(card.Id) is { } stay ? Math.Max(0, stay.Left / stay.Whole) : 1;

    public void Dismiss(PopupCard card) => Dismiss(c => c.Id == card.Id);
    public void DismissAll() => Dismiss(_ => true);
    public void Dismiss(Func<PopupCard, bool> matches)
    {
        if (Cards.RemoveAll(c => matches(c)) == 0) return;
        foreach (var gone in stays.Keys.Where(id => !Cards.Exists(c => c.Id == id)).ToList()) stays.Remove(gone);
        if (Cards.Count > 0) { Window?.Refresh(null); return; }
        staying.Stop();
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

public sealed record PopupMetrics(double Width, double Picture, double Title, double Body, double Control, double Padding, double Radius)
{
    public static PopupMetrics For(string size) => size switch
    {
        "compact" => new(330, 90, 14, 12, 32, 13, 16), "large" => new(470, 156, 19.5, 16, 46, 20, 24), _ => new(400, 120, 17, 14, 38, 16, 20),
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
        views.Clear();
        if (arrived is not null) pointerWhenShown = Platform.Current.Pointer;
        var metrics = PopupMetrics.For(app.Prefs.Text("popupSize"));
        foreach (var card in center.Cards.Take(PopupCard.MaxVisible))
        {
            var made = card.Weekly is { } week ? (View: WeeklyView(card, week, metrics), Dots: null) : CardView(card, metrics);
            var view = (views[card.Id] = made).View;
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

    // Time on screen

    bool menuIsOpen;
    (int X, int Y)? pointerWhenShown = Platform.Current.Pointer;
    /// <summary>Someone is pointing at a card or using its menu. A pointer that was resting there when the card came doesn't count.</summary>
    public bool IsHeld
    {
        get
        {
            if (pointerWhenShown is { } resting && resting != Platform.Current.Pointer) pointerWhenShown = null;
            return menuIsOpen || pointerWhenShown is null && stack.Children.Any(c => c.IsPointerOver);
        }
    }

    readonly Dictionary<Guid, (Control View, StackPanel? Dots)> views = [];
    public void ShowTimeLeft(PopupCard card, double share) { if (views.GetValueOrDefault(card.Id).Dots is { } dots) FillDots(dots, card, share); }

    static StackPanel Dots(PopupCard card, double share) { var dots = Ui.Row(5); for (var i = 0; i < 5; i++) dots.Children.Add(new Border { Width = 8, Height = 8 }); FillDots(dots, card, share); return dots; }
    static void FillDots(StackPanel dots, PopupCard card, double share)
    { for (var i = 0; i < 5; i++) ((Border)dots.Children[i]).Background = i < Math.Ceiling(share * 5) ? Ui.Fill((uint)Sprites.Color(Friends.Of(card.Category))) : Ui.Dark ? Ui.Fill(0xFFFFFF, 0.16) : Ui.Fill(0x000000, 0.13); }

    /// <summary>The card slips away, and then it's gone.</summary>
    public void Leave(PopupCard card, Action then)
    {
        if (views.GetValueOrDefault(card.Id).View is not { } view || card.Animation == AlertAnimation.None) { then(); return; }
        Ui.Leave(view, new(0, IsTop ? -26 : 26), 0.28, then);
    }

    // Buttons

    /// <summary>The main button: near black in light mode, white in dark mode.</summary>
    public static Button Ink(string text, Symbol icon, double height, Action action, bool fill = true)
    {
        var button = Ui.Button(text, action, Ui.Kind.Primary, icon, height, fill);
        button.Background = Ui.Dark ? Brushes.White : Ui.Fill(0x131316);
        var color = Ui.Dark ? Ui.Fill(0x0D0D0D) : Brushes.White;
        foreach (var child in ((StackPanel)button.Content!).Children) if (child is TextBlock text1) text1.Foreground = color; else if (child is FluentIcons.Avalonia.SymbolIcon symbol) symbol.Foreground = color;
        return button;
    }

    public static IBrush Quiet => Ui.Dark ? Ui.Fill(0xFFFFFF, 0.13) : Ui.Fill(0xECECF0);
    public static Button Soft(string text, double height, Action action, bool fill = false) { var button = Ui.Button(text, action, height: height, fill: fill); button.Background = Quiet; return button; }

    static Border Raised(Control content, double radius) => new()
    {
        CornerRadius = new(radius), Background = Ui.Dark ? Ui.Fill(0x242428) : Brushes.White, BorderBrush = Ui.CardLine, BorderThickness = new(Ui.Dark ? 1 : 0),
        BoxShadow = BoxShadows.Parse(Ui.Dark ? "0 8 22 0 #80000000" : "0 8 22 0 #38000000"), Child = new Border { CornerRadius = new(radius), ClipToBounds = true, Child = content },
    };

    Control WeeklyView(PopupCard card, WeeklySummary week, PopupMetrics metrics)
    {
        var close = Ui.IconButton(Symbol.Dismiss, L.T("Close"), () => center.Dismiss(card));
        close.VerticalAlignment = VerticalAlignment.Top;
        var body = Ui.Col(metrics.Padding - 2,
            Ui.Bar(Ui.Tile(Symbol.CalendarCheckmark, Ui.Hex(0x1D7D8F), 44), Ui.Col(3, Ui.Head(card.Title, metrics.Title), Ui.Text($"{Fmt.DayMonth(week.Days[0].Day)} – {Fmt.DayMonth(week.Days[^1].Day)}", metrics.Body, color: Ui.Secondary)), close, 14),
            WeekView.Content(week),
            Ink(L.T("Open Report"), Symbol.DataBarVertical, metrics.Control, () => { center.Dismiss(card); app.ShowWindow("insights"); }));
        return Raised(new Border { Padding = new(metrics.Padding), Child = body }, metrics.Radius).Sized(Math.Max(metrics.Width, 396));
    }

    (Control View, StackPanel? Dots) CardView(PopupCard card, PopupMetrics metrics)
    {
        var compact = metrics.Picture < 100;
        var friend = Friends.Of(card.Category);
        var isSummary = card.Reminder is null && !card.IsPreview;
        var asks = card.WaitsForAnswer || app.KeepsReport || isSummary;
        // One that was held for a while says when it was due.
        var late = !card.IsPreview && !isSummary && app.Now - card.Occurrence > TimeSpan.FromMinutes(5) ? Ui.Caption(Fmt.Time(card.Occurrence)) : null;

        var picture = new PixelView(t => FriendScene.Draw(friend, card.Animation == AlertAnimation.None ? null : t), () => center.Shown(card)) { Plays = card.Animation != AlertAnimation.None, Width = metrics.Picture };
        var text = Ui.Col(3, Ui.Text(card.Title, metrics.Title, FontWeight.SemiBold, wrap: true, lines: compact ? 1 : 2), Ui.Text(card.Body, metrics.Body, color: Ui.Secondary, wrap: true, lines: compact ? 1 : 3));
        text.VerticalAlignment = VerticalAlignment.Center;

        var dots = card.LeavesByItself() ? Dots(card, center.TimeLeft(card)) : null;
        var time = dots is null && late is null ? null : Ui.Row(10, dots, late);
        Control actions = isSummary ? Ink(L.T("Show Today"), Symbol.CalendarToday, metrics.Control, () => { center.Dismiss(card); app.ShowWindow("today"); }) : Actions(card, metrics.Control);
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
        var side = new DockPanel { MinHeight = compact ? 84 : metrics.Picture * 0.9, Children = { bottom, text } };
        DockPanel.SetDock(bottom, Dock.Bottom);
        bottom.Margin = new(0, compact ? 6 : 10, 0, 0);

        var close = Ui.IconButton(Symbol.Dismiss, card.LeavesByItself() ? L.T("Close") : L.T("Close. It isn't marked as done."), () => center.Dismiss(card), 24);
        (close.VerticalAlignment, close.HorizontalAlignment, close.Margin, close.Opacity) = (VerticalAlignment.Top, HorizontalAlignment.Right, new(0, 7, 7, 0), 0);
        if (!compact) text.Margin = new(0, 0, 14, 0);
        var grid = new Grid { ColumnDefinitions = new("Auto,*") };
        var right = new Border { Padding = new(metrics.Padding, metrics.Padding - 2, metrics.Padding, metrics.Padding - 2), Child = side };
        Grid.SetColumn(right, 1);
        Grid.SetColumnSpan(close, 2);
        grid.Children.AddRange([picture, right, close]);
        var view = Raised(grid, metrics.Radius).Sized(metrics.Width);
        view.PointerEntered += (_, _) => { close.Opacity = 1; reveal?.Invoke(true); };
        view.PointerExited += (_, _) => { close.Opacity = 0; reveal?.Invoke(menuIsOpen); };
        return (view, dots);
    }

    /// <summary>Done and Later, with other times and Skip behind the arrow. With a guided break, Start takes Done's place.</summary>
    Control Actions(PopupCard card, double height)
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
        var main = guide is { } kind ? Ink(L.T("Start"), Symbol.Play, height, () => app.StartBreak(card, kind)) : Ink(L.T("Done"), Symbol.Checkmark, height, () => Answer(LogStatus.Completed));
        main.CornerRadius = new(11);
        main.Padding = new(12, 0);
        var later = Ui.Button(L.T("Later"), () => Answer(LogStatus.Snoozed), height: height);
        (later.Background, later.CornerRadius, later.Padding) = (Brushes.Transparent, new(11, 0, 0, 11), new(13, 0, 5, 0));
        ToolTip.SetTip(later, L.T("Again in %@", Fmt.Duration(card.SnoozeMinutes)));
        Button more = null!;
        more = Ui.IconButton(Symbol.ChevronDown, L.T("Other times, skip and pause"), () =>
        {
            // Active for as long as the menu is open, so a click anywhere else closes it.
            Activate();
            var menu = Ui.Menu(More());
            menuIsOpen = true;
            menu.Closed += (_, _) => menuIsOpen = false;
            menu.ShowAt(more);
        }, Math.Min(height, 28));
        return Ui.Bar(null, main, new Border { Background = Quiet, CornerRadius = new(11), Height = height, Padding = new(0, 0, 4, 0), Child = Ui.Row(0, later, more) }, 7);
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
        CountBreak();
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

/// <summary>A guided break over a whole screen: a quiet landscape, with a friend and the countdown where the pointer is.</summary>
public sealed class BreakWindow : Window
{
    readonly AppState app;
    readonly DispatcherTimer timer = new() { Interval = TimeSpan.FromMilliseconds(50) };
    readonly ContentControl middle = new() { HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Center };
    bool leaving;
    static readonly IBrush faint = Ui.Fill(0xFFFFFF, 0.3), soft = Ui.Fill(0xFFFFFF, 0.8);

    public BreakWindow(AppState app, bool main)
    {
        this.app = app;
        var session = app.Break!;
        (Title, ShowInTaskbar, Topmost, CanResize, WindowDecorations, ShowActivated, Background) = (L.T("DailyOS break"), false, true, false, WindowDecorations.None, main, Ui.Fill(0x10203A));
        (Width, Height) = (900, 600);
        var place = Cal.Local(app.Now).Hour is >= 20 or < 5 ? DayView.Night : session.Kind switch { BreakKind.Eyes => DayView.Lake, BreakKind.Movement => DayView.Kite, _ => DayView.Clouds };
        // As much open sky above the landscape as this screen has room for.
        var view = new PixelView(t => Views.Draw(place, t, Math.Clamp((int)(Height / Width * Views.Width) - Views.Height, 0, 400)), Pictures.Clock) { Plays = app.CanAnimate };
        Content = new Panel { Children = { view, new Border { Background = Ui.Fill(place == DayView.Night ? 0x070B26u : 0x0B2C3Du, 0.66) }, middle } };
        if (app.CanAnimate) Ui.Enter((Control)Content, default, 0.6);
        // Alt+F4 leaves the break like Esc does.
        Closing += (_, e) => { if (!leaving) { e.Cancel = true; app.CancelBreak(); } };
        if (!main) return;

        var friend = Friends.Of(session.Card.Category);
        var figure = new PixelView(t => { var art = new PixelArt(14, 16); art.Who(friend, 1, 15 - (app.CanAnimate && Math.Sin(t * 1.6) > 0.4 ? 1 : 0), t); return art; }, Pictures.Clock) { Plays = app.CanAnimate, Width = 140, Height = 160 };
        var stage = new Panel { Height = session.Kind == BreakKind.Breathing ? 230 : 160, Children = { figure } };
        (figure.HorizontalAlignment, figure.VerticalAlignment) = (HorizontalAlignment.Center, VerticalAlignment.Bottom);
        var number = new ContentControl();
        var step = Ui.Text("", 23, FontWeight.SemiBold, Brushes.White);
        const int squares = 20;
        var bar = Ui.Row(5, [.. Enumerable.Range(0, squares).Select(_ => (Control)new Border { Width = 11, Height = 11 })]);
        var finish = Ui.Button(L.T("I'm Done"), app.FinishBreak, height: 40);
        var leave = Ui.Button(L.T("Not Now"), app.CancelBreak, height: 40);
        foreach (var button in new[] { finish, leave }) { button.Background = Ui.Fill(0xFFFFFF, 0.16); ((TextBlock)button.Content!).Foreground = Brushes.White; }
        ToolTip.SetTip(leave, app.KeepsReport ? L.T("Close this break. It isn't marked as done.") : L.T("Close this break."));
        var column = Ui.Col(24, stage, number, step, bar, Ui.Row(10, finish, leave), Ui.Text(L.T("Press Esc to stop"), 13, color: soft));
        foreach (var child in column.Children) child.HorizontalAlignment = HorizontalAlignment.Center;
        middle.Content = column;
        string? shown = null;
        void Draw()
        {
            var elapsed = (app.Now - session.Start).TotalSeconds;
            if (elapsed >= session.Seconds) { app.FinishBreak(); return; }
            var seconds = (int)Math.Ceiling(session.Seconds - Math.Max(elapsed, 0));
            var text = $"{seconds / 60}:{seconds % 60:00}";
            if (text != shown) { shown = text; number.Content = L.Language == "bn" ? Ui.Text(L.Digits(text), 84, FontWeight.Bold, Brushes.White) : Pictures.Digits(text, 12, Brushes.White); }
            step.Text = BreakGuide.Step(session.Kind, elapsed, session.Seconds);
            var left = Math.Ceiling((1 - elapsed / session.Seconds) * squares);
            for (var i = 0; i < squares; i++) ((Border)bar.Children[i]).Background = i < left ? Brushes.White : faint;
            // They grow as you breathe in.
            if (session.Kind == BreakKind.Breathing) (figure.Width, figure.Height) = (112 + 84 * BreakGuide.Breath(elapsed), 128 + 96 * BreakGuide.Breath(elapsed));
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
        var done = Ui.Col(22, Pictures.Icon(Friends.Of(app.Break!.Card.Category), 10), Ui.Text(L.T("Well done"), 32, FontWeight.SemiBold, Brushes.White));
        foreach (var child in done.Children) child.HorizontalAlignment = HorizontalAlignment.Center;
        middle.Content = done;
    }

    public void Leave() { leaving = true; timer.Stop(); Close(); }
}
