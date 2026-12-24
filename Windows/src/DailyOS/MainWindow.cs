using Avalonia;
using Avalonia.Automation;
using Avalonia.Controls;
using Avalonia.Input;
using Avalonia.Layout;
using Avalonia.Media;
using Avalonia.Threading;
using DailyOS.Core;
using FluentIcons.Common;

namespace DailyOS;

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
    protected double AvailableWidth => Bounds.Width > 0 ? Bounds.Width : 860;
    double builtWidth;

    public void Refresh()
    {
        var offset = scroll.Offset;
        builtWidth = AvailableWidth;
        scroll.Content = new Border { Padding = new(28, 20, 28, 32), MaxWidth = MaximumWidth, Child = Build() };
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
        (Title, Width, Height, MinWidth, MinHeight, Icon, WindowStartupLocation) = ("DailyOS", 1120, 760, 900, 600, App.WindowIcon, WindowStartupLocation.CenterScreen);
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
        string[] pages = ["today", "habits", "schedule", "insights", "settings"];
        if (e.Key is >= Key.D1 and <= Key.D5) Go(pages[e.Key - Key.D1]);
        else if (e.Key == Key.D0) Go("reminders");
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
        (content, sidebar) = (new(), new() { Spacing = 1 });
        var add = Ui.Tap(Ui.Row(9, Ui.Icon(Symbol.AddCircle, 18, Ui.Secondary, true), Ui.Text(L.T("New Reminder"), 13, FontWeight.Medium)), () => EditReminder(null, app.NewDraft()), $"{L.T("New Reminder")} (Ctrl+N)");
        (add.Padding, add.CornerRadius, add.Margin) = (new(12, 10), new(8), new(10, 6, 10, 12));
        var side = new DockPanel { Background = Ui.Sidebar, Width = 236 };
        DockPanel.SetDock(add, Dock.Bottom);
        side.Children.Add(add);
        side.Children.Add(new ScrollViewer { Content = new Border { Padding = new(10, 14, 10, 8), Child = sidebar } });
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

    /// <summary>"today", "habits", "schedule", "insights", "settings", "reminders", or a category.</summary>
    public void Go(string name)
    {
        PageName = name;
        page = name switch
        {
            "habits" => new HabitsPage(app), "schedule" => new SchedulePage(app), "insights" => new InsightsPage(app), "settings" => new SettingsPage(app), "reminders" => new RemindersPage(app, null),
            "today" => new TodayPage(app), _ => new RemindersPage(app, Kinds.Parse(name, ReminderCategory.Hydration)),
        };
        content.Content = page;
        page.Refresh();
        FillSidebar();
    }

    void Refresh() { FillSidebar(); if (page is { FollowsChanges: true }) page.Refresh(); }

    void FillSidebar()
    {
        sidebar.Children.Clear();
        var counts = app.Prefs.Flag("showSidebarCounts");
        var active = app.Store.Reminders.Where(r => r.IsEnabled).ToList();
        void Item(string name, string title, Symbol symbol, Color tint, int count = 0)
        {
            var on = name == PageName;
            var row = Ui.Tap(Ui.Bar(Ui.Tile(symbol, tint, 24), Ui.Text(title, 13.5, on ? FontWeight.SemiBold : FontWeight.Normal), counts && count > 0 ? Ui.Text(L.N(count), 12, color: Ui.Secondary) : null, 10), () => Go(name), name: title);
            (row.Padding, row.CornerRadius, row.Background) = (new(8, 5, 10, 5), new(7), on ? (Ui.Dark ? Ui.Fill(0xFFFFFF, 0.1) : Ui.Fill(0x000000, 0.075)) : Brushes.Transparent);
            sidebar.Children.Add(row);
        }
        Item("today", L.T("Today"), Symbol.WeatherSunny, Ui.Hex(0xFF9500), active.Sum(r => r.Schedule.On(Cal.Day(app.Now)).Count()));
        Item("habits", L.T("Habits"), Symbol.Checkmark, Ui.Hex(0x2FBF55), app.Store.Habits.Count(h => !h.IsArchived));
        Item("schedule", L.T("Schedule"), Symbol.Calendar, Ui.Hex(0xFF3B30));
        Item("insights", L.T("Insights"), Symbol.DataBarVertical, Ui.Hex(0x007AFF));
        Item("settings", L.T("Settings"), Symbol.Settings, Ui.Hex(0x8E8E93));
        sidebar.Children.Add(new Border { Padding = new(10, 16, 0, 5), Child = Ui.Text(L.T("Reminders"), 12, FontWeight.SemiBold, Ui.Secondary) });
        Item("reminders", L.T("All Reminders"), Symbol.Archive, Ui.Hex(0x1D7D8F), app.Store.Reminders.Count);
        foreach (var category in Enum.GetValues<ReminderCategory>()) Item(category.Raw(), category.Title(), Ui.IconOf(category), Ui.Of(category), active.Count(r => r.Kind == category));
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
        var yes = Ui.Button(action, () => { CloseSheet(); confirmed(); }, Ui.Kind.Primary);
        if (danger) yes.Background = Ui.Fill(0xD13438);
        if (danger) ((TextBlock)yes.Content!).Foreground = Brushes.White;
        var no = Ui.Button(L.T("Cancel"), CloseSheet);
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
