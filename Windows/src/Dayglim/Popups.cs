using Avalonia;
using Avalonia.Controls;
using Avalonia.Input;
using Avalonia.Layout;
using Avalonia.Media;
using Avalonia.Threading;
using Dayglim.Core;
using FluentIcons.Common;

namespace Dayglim;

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

    /// <summary>During a hold or a guided break, and until there's a gap in your typing. Dayglim never looks at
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

    // Cards. One is on screen at a time, and the others wait here for their turn.

    sealed class Stay { public DateTimeOffset Since; public double Left, Whole; public bool IsLeaving; }
    readonly Dictionary<Guid, Stay> stays = [];
    readonly DispatcherTimer staying = new() { Interval = TimeSpan.FromMilliseconds(100) };
    readonly System.Diagnostics.Stopwatch sinceTick = new();

    /// <summary>The card on screen.</summary>
    public PopupCard? Shown { get; private set; }
    /// <summary>Seconds between two cards, so they come one after the other, and a second click doesn't answer the next one.</summary>
    public const double Gap = 0.8;
    double gap;

    /// <summary>Takes in a card, which shows now or when its turn comes. Returns whether it's a new one.</summary>
    public bool Present(PopupCard card)
    {
        if (!PopupCard.Present(Cards, card)) return false;
        // Nothing else is there, or it takes the place of its own older time.
        if (Cards.Count == 1 || Shown is { } old && !Cards.Contains(old)) Show(card);
        if (!staying.IsEnabled)
        {
            staying.Tick -= Tick;
            staying.Tick += Tick;
            sinceTick.Restart();
            staying.Start();
        }
        return true;
    }

    void Show(PopupCard card)
    {
        (Shown, gap) = (card, 0);
        if (stays.TryGetValue(card.Id, out var stay)) (stay.Since, stay.IsLeaving) = (app.Now, false);
        else
        {
            var seconds = CardStay.Seconds(app.Prefs.Number("cardSeconds"));
            stays[card.Id] = new() { Since = app.Now, Left = seconds, Whole = seconds };
            if (card.Sound is { } sound) app.Play(sound);
        }
        if (Window is null) { Window = new PopupWindow(app, this); UpdateVisibility(); }
        Window.Refresh(card);
    }

    void Tick(object? sender, EventArgs e) { var passed = sinceTick.Elapsed.TotalSeconds; sinceTick.Restart(); Pass(Math.Min(passed, 0.5)); }

    /// <summary>Uses up the time of the card on screen, lets go of it when it has none left, and brings the next one.
    /// Time stands still while you point at a card, use its menu, or can't see it.</summary>
    public void Pass(double seconds)
    {
        if (IsHidden || PopupCard.InTurn(Cards).FirstOrDefault() is not { } next) return;
        if (Shown is not { } card) { if ((gap -= seconds) <= 0) Show(next); return; }
        if (Window is not { IsVisible: true } window || window.IsHeld || stays.GetValueOrDefault(card.Id) is not { IsLeaving: false } stay) return;
        if (card != next)
        {
            // It waits for an answer, or isn't the sample that was asked for: it lets the other one go first, and comes back.
            stay.IsLeaving = true;
            window.Leave(card, () => { if (Shown == card) Clear(); });
        }
        else if (card.LeavesByItself())
        {
            stay.Left -= seconds;
            if (stay.Left > 0) { window.ShowTimeLeft(card, stay.Left / stay.Whole); return; }
            stay.IsLeaving = true;
            window.Leave(card, () => Dismiss(card));
        }
    }

    /// <summary>Takes the card off the screen. If others wait, the next one comes after a moment.</summary>
    void Clear()
    {
        (Shown, gap) = (null, Gap);
        Window?.Close();
        Window = null;
    }

    /// <summary>Seconds a card has been up, which is how far its friend is with acting it out.</summary>
    public double SecondsUp(PopupCard card) => stays.GetValueOrDefault(card.Id) is { } stay ? (app.Now - stay.Since).TotalSeconds : 0;
    public double TimeLeft(PopupCard card) => stays.GetValueOrDefault(card.Id) is { } stay ? Math.Max(0, stay.Left / stay.Whole) : 1;

    public void Dismiss(PopupCard card) => Dismiss(c => c.Id == card.Id);
    public void DismissAll() => Dismiss(_ => true);
    public void Dismiss(Func<PopupCard, bool> matches)
    {
        if (Cards.RemoveAll(c => matches(c)) == 0) return;
        foreach (var gone in stays.Keys.Where(id => !Cards.Exists(c => c.Id == id)).ToList()) stays.Remove(gone);
        if (Shown is { } card && !Cards.Contains(card)) Clear(); else Window?.Refresh(null);
        if (Cards.Count == 0) staying.Stop();
    }

    /// <summary>Cards never cover a presentation, a video or a break.</summary>
    bool IsHidden => app.Break is not null || app.Hold == HoldReason.FullScreen;
    public void UpdateVisibility()
    {
        if (Window is null) return;
        if (IsHidden) Window.Hide(); else Window.Show();
    }

    /// <summary>Changes what's on screen after a change in Settings, or shows a sample of it.</summary>
    public void LayoutChanged() { if (Shown is null or { IsPreview: true }) app.Preview(quietly: true); else Window?.Refresh(null); }
}

/// <summary>`Pixel` is one square of a card in square pixels, and `PixelTitle` a size at which its font has whole ones.</summary>
public sealed record PopupMetrics(double Width, double Picture, double Title, double Body, double Control, double Padding, double Radius, double Pixel, double PixelTitle)
{
    public static PopupMetrics For(string size) => size switch
    {
        "compact" => new(330, 90, 14, 12, 32, 13, 16, 4, 22.4), "large" => new(470, 156, 19.5, 16, 40, 20, 24, 6, 37.4), _ => new(400, 120, 17, 14, Ui.Tall, 16, 20, 5, 28),
    };
}

/// <summary>The window a card floats in.</summary>
public sealed class PopupWindow : Window
{
    readonly AppState app;
    readonly PopupCenter center;
    readonly CardMaker maker;
    readonly StackPanel stack = new() { Spacing = 12, Margin = new(22) };
    PixelRect? area;

    public PopupWindow(AppState app, PopupCenter center)
    {
        // Active for as long as its menu is open, so a click anywhere else closes that.
        (this.app, this.center, maker) = (app, center, new(app, center) { OpensMenu = Activate });
        (Title, ShowActivated, ShowInTaskbar, Topmost, CanResize) = (L.T("Dayglim reminders"), false, false, true, false);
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

    /// <summary>Shows the card as it is now; `arrived` makes an entrance.</summary>
    public void Refresh(PopupCard? arrived)
    {
        if (center.Shown is not { } card) return;
        stack.Children.Clear();
        if (arrived is not null) pointerWhenShown = Platform.Current.Pointer;
        shown = maker.Make(card, PopupMetrics.For(app.Prefs.Text("popupSize")), app.CardStyle);
        stack.Children.Add(shown.View);
        if (arrived is not null && card.Animation != AlertAnimation.None)
        {
            double side = IsRight ? 1 : -1, up = IsTop ? -1 : 1;
            Ui.Enter(shown.View, card.Animation == AlertAnimation.Slide ? new(side * 120, 0) : new(0, up * (card.Animation == AlertAnimation.Bounce ? 34 : 14)), card.Animation == AlertAnimation.Bounce ? 0.5 : 0.4);
        }
        // One that leaves makes room for the next by itself, so there's nothing to say.
        var waiting = card.LeavesByItself() ? 0 : center.Cards.Count - 1;
        if (waiting > 0)
            stack.Children.Add(new Border
            {
                Background = Ui.CardFill, CornerRadius = new(13), Padding = new(12, 5), HorizontalAlignment = IsRight ? HorizontalAlignment.Right : HorizontalAlignment.Left,
                Child = Ui.Text(waiting == 1 ? L.T("1 more after this") : L.T("%lld more after these", waiting), 12, FontWeight.Medium),
            });
        Place();
    }

    // Time on screen

    (int X, int Y)? pointerWhenShown = Platform.Current.Pointer;
    /// <summary>Someone is pointing at the card or using its menu. A pointer that was resting there when the card came doesn't count.</summary>
    public bool IsHeld
    {
        get
        {
            if (pointerWhenShown is { } resting && resting != Platform.Current.Pointer) pointerWhenShown = null;
            return maker.MenuIsOpen || pointerWhenShown is null && stack.Children.Any(c => c.IsPointerOver);
        }
    }

    CardMaker.Made? shown;
    public void ShowTimeLeft(PopupCard card, double share) { if (shown?.Dots is { } dots) CardMaker.FillDots(dots, card, share); }

    /// <summary>The card slips away, and then it's gone.</summary>
    public void Leave(PopupCard card, Action then)
    {
        if (shown is null || card.Animation == AlertAnimation.None) { then(); return; }
        Ui.Leave(shown.View, new(0, IsTop ? -26 : 26), 0.28, then);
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

    public CardStyle CardStyle => Kinds.Parse(Prefs.Text("popupStyle"), CardStyle.Scene);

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
        if (!session.Card.IsPreview && !IsPaused) Popups.Present(session.Card with { Sound = null });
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
        (Title, ShowInTaskbar, Topmost, CanResize, WindowDecorations, ShowActivated, Background) = (L.T("Dayglim break"), false, true, false, WindowDecorations.None, main, Ui.Fill(0x10203A));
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
        var finish = Ui.Button(L.T("I'm Done"), app.FinishBreak, Ui.Kind.Primary);
        var leave = Ui.Button(L.T("Not Now"), app.CancelBreak, tall: Ui.Tall, dark: true);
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
