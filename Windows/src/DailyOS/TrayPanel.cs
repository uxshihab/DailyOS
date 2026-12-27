using Avalonia;
using Avalonia.Controls;
using Avalonia.Input;
using Avalonia.Layout;
using Avalonia.Media;
using DailyOS.Core;
using FluentIcons.Common;

namespace DailyOS;

/// <summary>What opens from the tray icon: who comes next and when, who has the day off, what's coming up, and quiet for a while.</summary>
public sealed class TrayPanel : Window
{
    readonly AppState app;

    public TrayPanel(AppState app)
    {
        this.app = app;
        (Title, Width, SizeToContent, WindowDecorations, ShowInTaskbar, Topmost, CanResize) = ("DailyOS", 364, SizeToContent.Height, WindowDecorations.None, false, true, false);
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

    PixelView? view;
    DayView shown;

    void Build()
    {
        var now = app.Now;
        var today = Cal.Day(now);
        var quiet = app.Prefs.QuietHours;
        var all = app.Store.Occurrences(today);
        var friends = FriendDay.Of(app.Store.Reminders, all, app.OffToday);
        var coming = app.Upcoming(120);
        // After the next one, whoever else is coming. With only one reminder, its next times.
        var others = coming.Skip(app.IsPaused || app.QuietText is not null ? 0 : 1).DistinctBy(o => o.Reminder.Uuid).Where(o => app.IsPaused || app.QuietText is not null || o.Reminder != coming[0].Reminder).ToList();
        if (others.Count < 2) others = [.. coming.Skip(1)];

        var sight = app.IsPaused ? DayView.Rain : Views.At(now);
        if (view is null || shown != sight) { (shown, view) = (sight, Pictures.View(app, sight)); (view.Height, view.VerticalAlignment) = (104, VerticalAlignment.Top); }
        view.Plays = app.CanAnimate;

        string At(DateTimeOffset moment) => Cal.Day(moment) == today ? Fmt.Time(moment) : Cal.Day(moment) == today.AddDays(1) ? L.T("Tomorrow, %@", Fmt.Time(moment)) : $"{Fmt.ShortDate(Cal.Day(moment))}, {Fmt.Time(moment)}";
        var none = app.Store.Reminders.Count == 0;
        var (title, detail) = none ? (L.T("Welcome to DailyOS"), L.T("Add a starter set of reminders for water, breaks, posture and rest, or create your own."))
            : !app.Prefs.Flag("notificationsEnabled") ? (L.T("Reminders are turned off"), L.T("No popups for now"))
            : app.IsPaused ? (app.PausedUntil == Cal.End(today) ? L.T("Quiet until tomorrow") : L.T("Quiet until %@", Fmt.Time(app.PausedUntil!.Value)), L.T("Nothing pops up before then."))
            : app.Hold is { } hold ? (L.T("Reminders on hold %@", hold.Phrase()), L.T("They come when you're free."))
            : app.QuietText is { } hours ? (hours, L.T("Nothing pops up before then."))
            : coming is [var next, ..] && Cal.Day(next.DueDate) == today ? (next.Reminder.Title, L.T("in %@, at %@", Fmt.Until(now, next.DueDate), Fmt.Time(next.DueDate))) : (L.T("That's everyone for today"), L.T("The next one comes %@.", coming.Count == 0 ? L.T("in a while") : At(coming[0].DueDate)));
        var body = Ui.Col(13, new Border { Padding = new(4, 0), Child = Ui.Col(2, Ui.Text(title, 17.5, FontWeight.SemiBold, wrap: true, lines: 2), Ui.Text(detail, 13, color: Ui.Secondary, wrap: true)) });
        if (none) body.Children.Add(Ui.Row(8, Ui.Button(L.T("Add Recommended"), app.AddRecommended, Ui.Kind.Primary, Symbol.Sparkle), Ui.Button(L.T("Create Your Own"), New)));
        else if (!app.Prefs.Flag("notificationsEnabled")) body.Children.Add(Wide(L.T("Turn On"), () => { app.Prefs.Set("notificationsEnabled", true); app.Plan(); }));
        else if (app.IsPaused) body.Children.Add(Wide(L.T("Resume now"), app.Resume));
        else if (app.QuietText is not null) body.Children.Add(Wide(L.T("Turn off quiet hours"), app.TurnOffQuietHours));

        if (!none)
        {
            body.Children.Add(Ui.Columns(4, [.. friends.Select(d => Small(d))]));
            // For those who keep a report: the last few, to answer after they've left.
            var asked = !app.KeepsReport ? [] : all.Where(o => o.Date <= now && !o.IsSilenced(quiet) && !o.IsSkipped).Reverse().Take(3).ToList();
            if (asked.Count > 0) body.Children.Add(Box(L.T("Did you do these?"), asked.Select(o => Line(o, Fmt.Time(o.Date), Ui.Check(o.IsDone, Ui.Hex(0x2F9E57), () => app.Toggle(o))))));
            if (others.Count > 0) body.Children.Add(Box(app.IsPaused || app.QuietText is not null ? L.T("After that") : L.T("Coming up"), others.Take(asked.Count > 0 ? 2 : 3).Select(o => Line(o, At(o.DueDate), null))));
            if (!app.IsPaused && app.Prefs.Flag("notificationsEnabled"))
                body.Children.Add(new Border { Padding = new(4, 0), Child = Ui.Row(7, Ui.Text(L.T("Quiet for"), 13), Rest(L.T("30 min"), PauseOption.HalfHour), Rest(L.T("1 hour"), PauseOption.Hour), Rest(L.T("Rest of today"), PauseOption.UntilTomorrow)) });
        }

        var gear = Ui.IconButton(Symbol.Settings, L.T("Settings and Quit"), () => { }, 30, Ui.Primary);
        gear.Click += (_, _) => OpenMenu(gear, [new(L.T("Settings…"), () => Go("settings"), Symbol.Settings), Ui.MenuEntry.Divider, new(L.T("Quit DailyOS"), app.Quit, Symbol.Power)]);
        var open = Ui.Button(L.T("Open DailyOS"), () => Go(null), Ui.Kind.Quiet, height: 30);
        ((TextBlock)open.Content!).FontWeight = FontWeight.SemiBold;
        var footer = Ui.Bar(open, new Panel(), Ui.Row(4, Ui.IconButton(Symbol.Add, L.T("New Reminder"), New, 30, Ui.Primary), gear));

        var dock = new DockPanel();
        var bottom = new Border { Padding = new(8, 7, 10, 7), Background = Ui.Subtle, Child = footer };
        DockPanel.SetDock(view, Dock.Top);
        DockPanel.SetDock(bottom, Dock.Bottom);
        dock.Children.AddRange([view.Free(), bottom, new ScrollViewer { Content = new Border { Padding = new(13, 14, 13, 14), Child = body } }]);
        Content = new Border { Margin = new(12), CornerRadius = new(14), ClipToBounds = true, Background = Ui.Page, BorderBrush = Ui.CardLine, BorderThickness = new(1), Child = dock };
    }

    void New() { Go(null); app.Window!.EditReminder(null, app.NewDraft()); }

    static Button Wide(string text, Action action) { var button = Ui.Button(text, action, Ui.Kind.Primary, height: 38, fill: true); button.CornerRadius = new(10); return button; }
    Button Rest(string text, PauseOption option) { var button = Ui.Button(text, () => app.PauseFor(option), height: 30); (button.CornerRadius, button.Padding) = (new(9), new(11, 0)); return button; }

    /// <summary>A friend's picture gives them the day off, or calls them back.</summary>
    Control Small(FriendDay day)
    {
        var isOn = day.HasReminders && !day.IsOff && !app.IsPaused;
        var picture = Pictures.Scene(day.Friend, 42, 11);
        (picture.Opacity, picture.HorizontalAlignment) = (isOn ? 1 : 0.42, HorizontalAlignment.Center);
        var name = Ui.Text(day.Friend.Title(), 11, FontWeight.Medium, day.IsOff ? Ui.Secondary : null);
        name.HorizontalAlignment = HorizontalAlignment.Center;
        if (day.IsOff) name.TextDecorations = TextDecorations.Strikethrough;
        return Ui.Tap(Ui.Col(5, picture, name), () => { if (day.HasReminders) app.SetOff(day.Friend, !day.IsOff); else Go(day.Friend.Raw()); },
            !day.HasReminders ? L.T("No reminders") : day.IsOff ? L.T("Off for today. Click to bring them back.") : L.T("Click to give them the day off."), day.Friend.Title());
    }

    static Control Box(string title, IEnumerable<Control> rows)
    { var card = Ui.Card(Ui.Col(2, [Ui.Text(title, 12.5, FontWeight.SemiBold, Ui.Secondary), .. rows])); (card.Padding, card.CornerRadius) = (new(13, 10, 13, 7), new(11)); return card; }

    static Control Line(Occurrence o, string time, Control? right)
    { var row = Ui.Bar(new Border { Width = 26, Child = Pictures.Icon(o.Reminder.Who(), 1.75) }, Ui.Text(o.Reminder.Title, 13.5, FontWeight.Medium), Ui.Row(4, Ui.Text(time, 13, color: Ui.Secondary), right), 9); row.Height = 34; return row; }

    public void OpenMenu(Control at, IEnumerable<Ui.MenuEntry> entries)
    {
        var menu = Ui.Menu(entries);
        menu.Placement = PlacementMode.TopEdgeAlignedRight;
        menuOpen = true;
        menu.Closed += (_, _) => menuOpen = false;
        menu.ShowAt(at);
    }

}
