using Avalonia;
using Avalonia.Automation;
using Avalonia.Controls;
using Avalonia.Input;
using Avalonia.Layout;
using Avalonia.Media;
using Avalonia.Threading;
using Dayglim.Core;
using FluentIcons.Common;

namespace Dayglim;

/// <summary>A page builds its content from the current state, and does so again whenever something changes.</summary>
public abstract class Page(AppState app) : UserControl
{
    protected AppState App { get; } = app;
    protected DateTimeOffset Now => App.Now;
    protected DateOnly Today => Cal.Day(App.Now);
    protected MainWindow Window => App.Window!;
    readonly ScrollViewer scroll = new() { HorizontalScrollBarVisibility = Avalonia.Controls.Primitives.ScrollBarVisibility.Disabled };
    protected virtual double MaximumWidth => 1080;
    /// <summary>Settings keep what's being typed, so they aren't rebuilt under your hands.</summary>
    public virtual bool FollowsChanges => true;
    protected abstract Control Build();
    /// <summary>Room around the page. Today reaches the edges.</summary>
    protected virtual Control Frame(Control built) => new Border { Padding = new(24, 20, 24, 32), MaxWidth = MaximumWidth, Child = built };
    protected double AvailableWidth => Bounds.Width > 0 ? Bounds.Width : 860;
    double builtWidth;

    public void Refresh()
    {
        var offset = scroll.Offset;
        builtWidth = AvailableWidth;
        scroll.Content = null;
        scroll.Content = Frame(Build());
        Content ??= scroll;
        Dispatcher.UIThread.Post(() => scroll.Offset = offset, DispatcherPriority.Loaded);
    }

    /// <summary>Whether two columns fit; pages are built again when that changes.</summary>
    protected bool IsWide => AvailableWidth >= 860;
    protected override void OnSizeChanged(SizeChangedEventArgs e) { base.OnSizeChanged(e); if (FollowsChanges && builtWidth >= 860 != e.NewSize.Width >= 860) Refresh(); }
}

public sealed class MainWindow : Window
{
    readonly AppState app;
    ContentControl content = new();
    StackPanel sidebar = new();
    readonly Panel layers = new(), sheets = new() { IsVisible = false };
    readonly Border toast;
    public string PageName { get; private set; } = "today";
    Page? page;

    public MainWindow(AppState app)
    {
        this.app = app;
        (Title, Width, Height, MinWidth, MinHeight, Icon, WindowStartupLocation) = ("Dayglim", 1120, 760, 900, 600, App.WindowIcon, WindowStartupLocation.CenterScreen);
        // On a small screen, no taller than the space above the taskbar (less its own title bar).
        if (Screens.Primary is { } screen) (Width, Height) = (Math.Min(Width, screen.WorkingArea.Width / screen.Scaling), Math.Min(Height, screen.WorkingArea.Height / screen.Scaling - 36));
        toast = new Border { CornerRadius = new(18), Padding = new(18, 9), HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Bottom, Margin = new(0, 0, 0, 26), IsVisible = false, IsHitTestVisible = false };
        Content = layers;
        Rebuild();
        app.Changed += Refresh;
        app.Toast += ShowToast;
        Closed += (_, _) => { app.Changed -= Refresh; app.Toast -= ShowToast; };
        KeyDown += OnKey;
        Opened += (_, _) => { if (app.Store.IsEmpty && !app.Prefs.Flag("hasSeenWelcome") && !app.IsDemo) ShowWelcome(); };
    }

    void OnKey(object? sender, KeyEventArgs e)
    {
        if (sheets.IsVisible) { if (e.Key == Key.Escape) { CloseSheet(); e.Handled = true; } return; }
        if (!e.KeyModifiers.HasFlag(KeyModifiers.Control)) return;
        var pages = Pages.ToList();
        if (e.Key is >= Key.D1 and <= Key.D9 && e.Key - Key.D1 < pages.Count) Go(pages[e.Key - Key.D1]);
        else if (e.Key == Key.OemComma) Go("settings");
        else if (e.Key == Key.N && e.KeyModifiers.HasFlag(KeyModifiers.Shift)) EditHabit(null);
        else if (e.Key == Key.N) EditReminder(null, app.NewDraft());
        else return;
        e.Handled = true;
    }

    public void Rebuild()
    {
        Background = Ui.Page;
        layers.Children.Clear();
        (content, sidebar) = (new(), new() { Spacing = 3 });
        var side = new Border { Background = Ui.Sidebar, Width = 190, Child = new ScrollViewer { Content = new Border { Padding = new(10, 16, 10, 8), Child = sidebar } } };
        var grid = new Grid { ColumnDefinitions = new("Auto,Auto,*") };
        var line = new Border { Width = 1, Background = Ui.CardLine };
        Grid.SetColumn(line, 1);
        Grid.SetColumn(content, 2);
        grid.Children.AddRange([side, line, content]);
        toast.Background = Ui.Dark ? Ui.Fill(0xF2F2F2) : Ui.Fill(0x222222);
        layers.Children.AddRange([grid, sheets, toast]);
        page = null;
        Go(PageName);
    }

    /// <summary>The report is only there for those who keep one.</summary>
    IEnumerable<string> Pages => app.KeepsReport ? ["today", "reminders", "schedule", "habits", "insights", "settings"] : ["today", "reminders", "schedule", "habits", "settings"];

    /// <summary>"today", "reminders", "schedule", "habits", "insights", "settings", or a friend, such as "water".</summary>
    public void Go(string name)
    {
        if (name == "insights" && !app.KeepsReport) name = "today";
        PageName = name;
        page = name switch
        {
            "habits" => new HabitsPage(app), "schedule" => new SchedulePage(app), "insights" => new InsightsPage(app), "settings" => new SettingsPage(app), "reminders" => new RemindersPage(app, null),
            "today" => new TodayPage(app), _ => new RemindersPage(app, Kinds.Parse(name, Friend.Water)),
        };
        content.Content = page;
        page.Refresh();
        FillSidebar();
    }

    void Refresh() { if (PageName == "insights" && !app.KeepsReport) { Go("today"); return; } FillSidebar(); if (page is { FollowsChanges: true }) page.Refresh(); }

    void FillSidebar()
    {
        sidebar.Children.Clear();
        var counts = app.Prefs.Flag("showSidebarCounts");
        var here = Pages.Contains(PageName) ? PageName : "reminders";
        void Item(string name, string title, Symbol symbol, Color tint, int count = 0)
        {
            var on = name == here;
            var row = Ui.Tap(Ui.Bar(symbol == Symbol.Checkmark ? Ui.TickTile(tint, 24) : Ui.Tile(symbol, tint, 24), Ui.Text(title, 13.5, on ? FontWeight.SemiBold : FontWeight.Medium), counts && count > 0 ? Ui.Text(L.N(count), 12, color: Ui.Secondary) : null, 10), () => Go(name), name: title);
            (row.Padding, row.CornerRadius) = (new(8, 6, 10, 6), new(8));
            Ui.Shade(row, step => Ui.Fill(Ui.Dark ? 0xFFFFFFu : 0x14203Du, (on, step) switch { (true, 0) => 0.1, (true, 1) => 0.13, (true, _) => 0.16, (_, 0) => 0, (_, 1) => 0.055, _ => 0.1 }));
            sidebar.Children.Add(row);
        }
        foreach (var name in Pages)
            switch (name)
            {
                case "today": Item(name, L.T("Today"), Symbol.WeatherSunny, Ui.Hex(0xFF9500)); break;
                case "reminders": Item(name, L.T("Reminders"), Symbol.Alert, Ui.Hex(0x007AFF), app.Store.Reminders.Count(r => r.IsEnabled)); break;
                case "schedule": Item(name, L.T("Schedule"), Symbol.Calendar, Ui.Hex(0xFF3B30)); break;
                case "habits": Item(name, L.T("Habits"), Symbol.Checkmark, Ui.Hex(0x2FBF55), app.Store.Habits.Count(h => !h.IsArchived)); break;
                case "insights": Item(name, L.T("Report"), Symbol.DataBarVertical, Ui.Hex(0xAF52DE)); break;
                default: Item(name, L.T("Settings"), Symbol.Settings, Ui.Hex(0x8E8E93)); break;
            }
    }

    // Sheets: editors and questions over the window

    public void ShowSheet(Control body, double width = 560)
    {
        var card = new Border
        {
            Width = width, MaxHeight = Math.Max(Bounds.Height, 600) - 48, Background = Ui.Page, CornerRadius = new(14), BorderBrush = Ui.CardLine, BorderThickness = new(1), ClipToBounds = true,
            HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Center, BoxShadow = BoxShadows.Parse("0 18 60 0 #55000000"), Child = body,
        };
        KeyboardNavigation.SetTabNavigation(card, KeyboardNavigationMode.Cycle);
        sheets.Children.Clear();
        sheets.Children.AddRange([new Border { Background = Ui.Fill(0x000000, 0.4) }, card]);
        sheets.IsVisible = true;
        Ui.Enter(card, new(0, 14), 0.22);
    }

    public void CloseSheet() { sheets.IsVisible = false; sheets.Children.Clear(); onSheetClosed?.Invoke(); onSheetClosed = null; }
    Action? onSheetClosed;

    /// <summary>A sheet with a title bar, content that scrolls, and buttons.</summary>
    public static Control SheetLayout(Control header, Control body, Control footer)
    {
        var dock = new DockPanel();
        var top = new Border { Padding = new(20, 16), BorderBrush = Ui.CardLine, BorderThickness = new(0, 0, 0, 1), Child = header };
        var bottom = new Border { Padding = new(20, 14), BorderBrush = Ui.CardLine, BorderThickness = new(0, 1, 0, 0), Child = footer };
        DockPanel.SetDock(top, Dock.Top);
        DockPanel.SetDock(bottom, Dock.Bottom);
        dock.Children.AddRange([top, bottom, new ScrollViewer { Content = new Border { Padding = new(20, 18), Child = body } }]);
        return dock;
    }

    /// <summary>Asks before something that can't be undone.</summary>
    public void Confirm(string title, string message, string action, Action confirmed, bool danger = true)
    {
        var yes = Ui.Button(action, () => { CloseSheet(); confirmed(); }, danger ? Ui.Kind.Danger : Ui.Kind.Primary, tall: Ui.Tall);
        var no = Ui.Button(L.T("Cancel"), CloseSheet, tall: Ui.Tall);
        ShowSheet(new Border { Padding = new(24), Child = Ui.Col(14, Ui.Text(title, 17, FontWeight.SemiBold, wrap: true), Ui.Text(message, 13, color: Ui.Secondary, wrap: true), Right(no, yes)) }, 420);
        no.Focus();
    }
    public static Control Right(params Control[] buttons) { var row = Ui.Row(8, buttons); row.HorizontalAlignment = HorizontalAlignment.Right; return row; }

    public void EditReminder(Reminder? editing, ReminderDraft draft) => ShowSheet(new ReminderEditor(app, editing, draft));
    public void EditHabit(Habit? editing) => ShowSheet(new HabitEditor(app, editing));
    public void ShowWelcome() { ShowSheet(new WelcomeSheet(app)); onSheetClosed = () => app.Prefs.Set("hasSeenWelcome", true); }

    int toastNumber;
    async void ShowToast(string text)
    {
        var number = ++toastNumber;
        toast.Child = Ui.Text(text, 13, FontWeight.Medium, Ui.Dark ? Ui.Fill(0x111111) : Brushes.White);
        AutomationProperties.SetLiveSetting(toast, AutomationLiveSetting.Polite);
        toast.IsVisible = true;
        await Task.Delay(2600);
        if (number == toastNumber) toast.IsVisible = false;
    }
}
