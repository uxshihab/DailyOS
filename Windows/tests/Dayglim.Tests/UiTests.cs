using Avalonia.LogicalTree;
using Avalonia;
using Avalonia.Automation;
using Avalonia.Controls;
using Avalonia.Headless;
using Avalonia.Interactivity;
using Avalonia.Media;
using Avalonia.Threading;
using Avalonia.VisualTree;
using Dayglim.Core;
using Xunit;

namespace Dayglim.Tests;

/// <summary>The real windows, without a desktop.</summary>
public class UiTests
{
    static readonly HeadlessUnitTestSession session = HeadlessUnitTestSession.StartNew(typeof(UiTests));
    public static AppBuilder BuildAvaloniaApp() => Program.Configure().UseHeadless(new AvaloniaHeadlessPlatformOptions());

    static Task On(Action<AppState> test, bool samples = true) => session.Dispatch(() =>
    {
        var app = new AppState(new Store(), new Preferences(), isDemo: true);
        app.Prefs.Set("language", "en");
        L.Use("en");
        if (samples) app.Store.AddSamples(app.Now);
        app.Plan();
        app.ShowWindow();
        Settle();
        try { test(app); } finally { app.Popups.DismissAll(); app.Panel?.Close(); app.Window?.Close(); }
        return 0;
    }, TestContext.Current.CancellationToken);

    static void Settle() { for (var i = 0; i < 2; i++) { Dispatcher.UIThread.RunJobs(); AvaloniaHeadlessPlatform.ForceRenderTimerTick(); } }
    static string? Name(Button button) => AutomationProperties.GetName(button);
    static List<Button> Buttons(Visual root) => [.. root.GetVisualDescendants().OfType<Button>().Where(b => b.IsEffectivelyVisible && b.IsEffectivelyEnabled && Name(b) is not null)];
    static void Press(Visual root, string name)
    {
        var button = Buttons(root).LastOrDefault(b => Name(b) == name) ?? throw new Xunit.Sdk.XunitException($"No “{name}” among: {string.Join(", ", Buttons(root).Select(Name))}");
        button.RaiseEvent(new RoutedEventArgs(Button.ClickEvent));
        Settle();
    }
    static void Type(Visual root, string field, string text) { root.GetVisualDescendants().OfType<TextBox>().First(b => AutomationProperties.GetName(b) == field).Text = text; Settle(); }

    [Fact] public Task AReminderIsAddedChangedAndDeletedThroughItsEditor() => On(app =>
    {
        var window = app.Window!;
        Press(window, "Add Reminder");
        Assert.DoesNotContain(Buttons(window), b => Name(b) == "Save");
        // Without a title it can't be added.
        Assert.False(window.GetVisualDescendants().OfType<Button>().Last(b => Name(b) == "Add Reminder").IsEffectivelyEnabled);
        Type(window, "Title", "Water the plants");
        Press(window, "Sleep");
        Press(window, "Add Reminder");
        var added = Assert.Single(app.Store.Reminders);
        Assert.Equal(("Water the plants", ReminderCategory.Sleep), (added.Title, added.Kind));
        window.EditReminder(added, new(added));
        Settle();
        Type(window, "Title", "Water the garden");
        Press(window, "Save");
        Assert.Equal("Water the garden", Assert.Single(app.Store.Reminders).Title);
        window.EditReminder(added, new(added));
        Settle();
        Press(window, "Delete…");
        Press(window, "Delete Reminder");
        Assert.Empty(app.Store.Reminders);
    }, samples: false);

    static readonly Color sun = Ui.Hex(0xFFC21F);
    static Color Of(IBrush? brush) => brush is ISolidColorBrush { Color: var color } ? color : default;

    /// <summary>The words on every kind can be read, in light and dark mode.</summary>
    [Fact] public Task ButtonsAreReadableInBothModes() => On(app =>
    {
        static double Light(Color c) { static double Part(byte v) { var x = v / 255.0; return x <= 0.04045 ? x / 12.92 : Math.Pow((x + 0.055) / 1.055, 2.4); } return 0.2126 * Part(c.R) + 0.7152 * Part(c.G) + 0.0722 * Part(c.B); }
        static Color Over(Color top, Color under) { byte Mix(byte a, byte b) => (byte)Math.Round(a * top.A / 255.0 + b * (1 - top.A / 255.0)); return Color.FromRgb(Mix(top.R, under.R), Mix(top.G, under.G), Mix(top.B, under.B)); }
        var was = Ui.Dark;
        try
        {
            foreach (var dark in new[] { false, true })
            {
                Ui.Dark = dark;
                foreach (var kind in Enum.GetValues<Ui.Kind>())
                    foreach (var page in dark ? new[] { 0x1E1E20u, 0x29292Bu } : [0xFFFFFFu, 0xF9F9FAu])
                    {
                        var button = Ui.Button("Save", () => { }, kind);
                        var (words, back) = (Light(Of(((TextBlock)button.Content!).Foreground)), Light(Over(Of(button.Background), Ui.Hex(page))));
                        Assert.True((Math.Max(words, back) + 0.05) / (Math.Min(words, back) + 0.05) >= 4.5, $"{kind}, dark: {dark}");
                    }
            }
        }
        finally { Ui.Dark = was; }
    });

    /// <summary>Yellow and one size, wherever it is and in both modes.</summary>
    [Fact] public Task EveryMainButtonIsTheSame() => On(app =>
    {
        var window = app.Window!;
        app.Prefs.Set("notificationsEnabled", true);
        void Check(Visual root, string where, params string[] names)
        {
            Settle();
            var found = root.GetVisualDescendants().OfType<Button>().Where(b => b.IsEffectivelyVisible && Of(b.Background) == sun).ToList();
            foreach (var name in names) Assert.True(found.Any(b => Name(b) == name), $"{where}: “{name}” isn't yellow, only {string.Join(", ", found.Select(Name))}");
            foreach (var button in found) Assert.True((button.Bounds.Height, button.CornerRadius) == (Ui.Tall, new CornerRadius(Ui.RadiusOf(Ui.Tall))), $"{where}: “{Name(button)}” is {button.Bounds.Height} tall");
        }
        foreach (var theme in new[] { "light", "dark" })
        {
            App.ApplyTheme(theme);
            foreach (var (page, name) in new[] { ("today", "Add Reminder"), ("reminders", "Add Reminder"), ("water", "Add Reminder"), ("schedule", "Add Reminder"), ("habits", "New Habit") }) { window.Go(page); Check(window, $"{page}, {theme}", name); }
            window.Go("settings");
            window.EditReminder(null, app.NewDraft()); Check(window, "New reminder", "Add Reminder"); window.CloseSheet();
            window.EditHabit(null); Check(window, "New habit", "Add Habit"); window.CloseSheet();
            window.ShowSheet(new RestoreSheet(app, app.MakeBackup(), "x"), 520); Check(window, "Restore", "Restore"); window.CloseSheet();
            window.ShowWelcome(); Check(window, "Welcome", "Continue"); window.CloseSheet();
            window.Confirm("t", "m", "OK", () => { }, danger: false); Check(window, "A message", "OK"); window.CloseSheet();
            app.PauseFor(PauseOption.Hour);
            var panel = new TrayPanel(app); panel.Show(); Check(panel, "Panel", "Resume now"); panel.Close(); app.Resume();
            var update = new UpdateWindow(app, new("v9", null, "", new("https://github.com"), false, false, [])); update.Show(); Check(update, "Update", "Download Update"); update.Close();
        }
        App.ApplyTheme("system");
    });

    [Fact] public Task TheSidebarAnswersToThePointer() => On(app =>
    {
        var row = app.Window!.GetVisualDescendants().OfType<Button>().First(b => Name(b) == "Habits");
        byte Back() => Of(row.Background).A;
        Assert.Equal(0, Back());
        var window = app.Window!;
        window.MouseMove(row.TranslatePoint(new(20, 10), window)!.Value);
        Settle();
        Assert.InRange(Back(), 8, 40);
        window.MouseMove(new(700, 300));
        Settle();
        Assert.Equal(0, Back());
    });

    [Fact] public Task EverySuggestionFillsTheEditor() => On(app =>
    {
        var window = app.Window!;
        foreach (var template in Core.Template.All)
        {
            window.EditReminder(null, app.NewDraft(template.Category));
            Settle();
            Press(window, template.Title);
            Assert.Equal(template.Title, window.GetVisualDescendants().OfType<TextBox>().First(b => AutomationProperties.GetName(b) == "Title").Text);
            Press(window, "Add Reminder");
            Assert.Equal((template.Title, template.Schedule.Kind), (app.Store.Reminders[^1].Title, app.Store.Reminders[^1].Schedule.Kind));
        }
    }, samples: false);

    [Fact] public Task AHabitIsAddedAndDone() => On(app =>
    {
        app.Window!.Go("habits");
        Settle();
        Press(app.Window, "New Habit");
        Type(app.Window, "Name", "Read");
        Press(app.Window, "Add Habit");
        var habit = Assert.Single(app.Store.Habits);
        Press(app.Window, "Complete");
        Assert.True(app.Store.Progress(habit).IsComplete(Cal.Day(app.Now)));
    }, samples: false);

    static PopupCard Card(AppState app, int minutes, bool waits = false)
    { var r = app.Store.Reminders.First(r => r.Kind == ReminderCategory.Hydration); return new() { Reminder = r.Uuid, Occurrence = app.Now.AddMinutes(-minutes), Title = r.Title, Category = r.Kind, Animation = AlertAnimation.None, WaitsForAnswer = waits }; }

    [Fact] public Task ThePopupsButtonsAnswerItsReminder() => On(app =>
    {
        app.Prefs.Set("keepReport", true);
        var reminder = app.Store.Reminders.First(r => r.Kind == ReminderCategory.Hydration);
        foreach (var (button, minutes, resolved) in new[] { ("Done", 1, true), ("Later", 3, false) })
        {
            var card = Card(app, minutes);
            Assert.True(app.Popups.Present(card));
            Settle();
            Press(app.Popups.Window!, button);
            Assert.Null(app.Popups.Window);
            Assert.Equal(resolved, app.Store.IsResolved(reminder.Uuid, card.Occurrence));
        }
        Assert.Contains(app.Popups.Queue.Pending, i => i.Id.StartsWith(PopupItem.SnoozePrefix));
        // Skip is behind the arrow.
        var skipped = Card(app, 5);
        app.Popups.Present(skipped);
        Settle();
        Press(app.Popups.Window!, "Other times, skip and pause");
        Ui.LastMenu!.Items.OfType<MenuItem>().First(m => m.Header as string == "Skip").RaiseEvent(new RoutedEventArgs(MenuItem.ClickEvent));
        Ui.LastMenu.Hide();
        Assert.True(app.Store.IsResolved(reminder.Uuid, skipped.Occurrence));
    });

    sealed class Hand : Platform { public (int, int) At; public int Sounds; public override (int X, int Y) Pointer => At; public override void PlaySound(byte[] wave) => Sounds++; }

    [Fact] public Task RemindersDueTogetherComeOneByOne() => On(app =>
    {
        var before = Platform.Current;
        var hand = new Hand();
        Platform.Current = hand;
        try
        {
            string? Seen() { Settle(); return app.Popups.Window is { } w ? Assert.Single(w.GetVisualDescendants().OfType<PixelView>()) is { } && app.Popups.Shown is { } c && w.GetVisualDescendants().OfType<TextBlock>().Any(t => t.Text == c.Title) ? c.Title : "?" : null; }
            void Next(double wait = 1) { app.Popups.Pass(6); Assert.Null(Seen()); app.Popups.Pass(wait); }
            foreach (var key in new[] { "waitWhileTyping", "animationsEnabled" }) app.Prefs.Set(key, false);
            var due = app.Store.Reminders.Take(4).ToList();
            due[0].WaitsForAnswer = true;
            foreach (var reminder in due) app.Popups.Queue.Add(new(PopupItem.PlannedId(reminder.Uuid, app.Now), reminder.Uuid, app.Now, app.Now.AddSeconds(-1)));
            app.Plan();
            Assert.Equal(4, app.Popups.Cards.Count);
            // Those that leave by themselves come first, each with its sound, and with a moment in between.
            List<string?> seen = [Seen()];
            Assert.Equal(1, hand.Sounds);
            Next(0.1);
            Assert.Null(app.Popups.Window);
            app.Popups.Pass(1); seen.Add(Seen());
            Next(); seen.Add(Seen());
            Assert.Equal(3, hand.Sounds);
            Next(); seen.Add(Seen());
            Assert.Equal(due.Skip(1).Select(r => r.Title).Order(), seen.Take(3).Order());
            Assert.Equal((due[0].Title, 4), (seen[3], hand.Sounds));
            app.Popups.Pass(600);
            Assert.Equal(due[0].Title, Seen()); // It waits for its answer,

            app.Popups.Present(Card(app, 1) with { Reminder = Guid.NewGuid(), Title = "Another" });
            Next(); Assert.Equal("Another", Seen()); // but lets another one go first,
            Next(); Assert.Equal(due[0].Title, Seen()); // and comes back without a second sound.
            Assert.Equal(4, hand.Sounds);

            // Not from under a pointer.
            hand.At = (200, 81);
            app.Popups.Window!.MouseMove(new(200, 81));
            app.Popups.Present(Card(app, 2) with { Reminder = Guid.NewGuid(), Title = "One more" });
            app.Popups.Pass(6);
            Assert.Equal(due[0].Title, Seen());
            Press(app.Popups.Window!, "Close. It isn't marked as done.");
            Assert.Null(Seen());
            app.Popups.Pass(1);
            Assert.Equal("One more", Seen());
        }
        finally { Platform.Current = before; }
    });

    [Fact] public Task TheCardsDesignIsChosenInSettings() => On(app =>
    {
        app.Prefs.Set("keepReport", true);
        var window = app.Window!;
        window.Height = 1600;
        foreach (var theme in new[] { "light", "dark" })
        {
            App.ApplyTheme(theme);
            foreach (var style in new[] { CardStyle.Pixel, CardStyle.OnTop, CardStyle.Scene })
            {
                window.Go("settings");
                Settle();
                Press(window, style.Title());
                Settle();
                Assert.Equal(style, app.CardStyle);
                var card = app.Popups.Window!;
                Assert.Equal(style == CardStyle.Pixel, card.GetVisualDescendants().OfType<PixelBox>().Any());
                var picture = Assert.Single(card.GetVisualDescendants().OfType<PixelView>());
                Assert.Equal(style == CardStyle.OnTop, picture.TranslatePoint(new(0, picture.Bounds.Height), card)!.Value.Y < card.ClientSize.Height / 2 + 30);
                foreach (var name in new[] { "Done", "Later" }) Assert.Equal(Ui.Tall, Buttons(card).Single(b => Name(b) == name).Bounds.Height);
                Press(card, "Done");
                Assert.Null(app.Popups.Window);
            }
        }
        App.ApplyTheme("light");
    });

    [Fact] public Task ACardLeavesByItselfUnlessPointedAtOrWaiting() => On(app =>
    {
        var before = Platform.Current;
        var hand = new Hand();
        Platform.Current = hand;
        try
        {
            app.Popups.Present(Card(app, 1));
            Settle();
            var window = app.Popups.Window!;
            // Nothing to press, until someone points at it.
            Assert.DoesNotContain(Buttons(window), b => Name(b) == "Done");
            app.Popups.Pass(4.9);
            Assert.Single(app.Popups.Cards);
            // A pointer that was resting there doesn't hold it. One that moves over it does.
            window.MouseMove(new(200, 80));
            Settle();
            Assert.False(window.IsHeld);
            hand.At = (200, 81);
            window.MouseMove(new(200, 81));
            Settle();
            Assert.True(window.IsHeld);
            Assert.Contains(Buttons(window), b => Name(b) == "Done");
            app.Popups.Pass(60);
            Assert.Single(app.Popups.Cards);
            window.MouseMove(new(1, 1));
            Settle();
            app.Popups.Pass(0.2);
            Assert.Empty(app.Popups.Cards);
            Assert.Null(app.Popups.Window);
            Assert.DoesNotContain(app.Store.Logs, l => l.Occurrence > app.Now.AddMinutes(-1.5)); // Nothing was written down.

            app.Popups.Present(Card(app, 1, waits: true));
            Settle();
            app.Popups.Pass(600);
            Assert.Single(app.Popups.Cards);
            Press(app.Popups.Window!, "Done");
            Assert.Empty(app.Popups.Cards);
        }
        finally { Platform.Current = before; }
    });

    [Fact] public Task AnsweringStaysOnForThoseWhoDidAndIsOffForSomeoneNew() => On(app =>
    {
        Assert.False(app.KeepsReport);
        Assert.DoesNotContain(Buttons(app.Window!), b => Name(b) == "Report");
        app.ChooseHowToRemind(); // The examples come with four weeks of answers.
        Settle();
        Assert.True(app.KeepsReport);
        app.Window!.Go("today");
        Settle();
        Press(app.Window, "Got It");
        Assert.DoesNotContain(Buttons(app.Window), b => Name(b) == "Got It");
        Press(app.Window, "Report");
        Assert.Equal("insights", app.Window.PageName);
        Press(app.Window, "Settings");
        Press(app.Window, "Just remind me");
        Assert.False(app.KeepsReport);
        app.ChooseHowToRemind(); // Asked only once.
        Assert.False(app.KeepsReport);
        app.Window.Go("insights");
        Assert.Equal("today", app.Window.PageName);
    });

    [Fact] public Task AFriendCanHaveTheDayOff() => On(app =>
    {
        app.Prefs.Set("waitWhileTyping", false);
        bool Comes() => app.Popups.Queue.Pending.Any(i => i.Reminder is { } id && app.Store.Reminder(id)!.Who() == Friend.Water && Cal.Day(i.FireDate) == Cal.Day(app.Now));
        app.Store.Save(new ReminderDraft { Title = "Water all day", Schedule = new() { Kind = RepeatKind.Interval, IntervalMinutes = 15, WindowStart = 0, WindowEnd = 1439 } }, null);
        var late = Cal.MinuteOfDay(app.Now) >= 1425; // Nothing is left of today.
        Assert.True(Comes() || late);
        app.SetOff(Friend.Water, true);
        Assert.False(Comes());
        Assert.DoesNotContain(app.Upcoming(400), o => o.Reminder.Who() == Friend.Water && Cal.Day(o.DueDate) == Cal.Day(app.Now));
        app.SetOff(Friend.Water, false);
        Assert.True(Comes() || late);
    });

    [Fact] public Task TheNextOneCanBeMovedOrSkippedAndBroughtBack() => On(app =>
    {
        var first = app.Upcoming(1)[0];
        app.Postpone(first, 30);
        var moved = app.Upcoming(400).First(o => o.Key == first.Key);
        Assert.Equal(first.DueDate.AddMinutes(30), moved.DueDate);
        Assert.Contains(app.Popups.Queue.Pending, i => i.FireDate == moved.DueDate && i.Reminder == first.Reminder.Uuid);
        app.SkipNext(moved);
        Assert.DoesNotContain(app.Upcoming(400), o => o.Key == first.Key);
        app.Undo(first.Reminder, first.Date);
        Assert.Contains(app.Upcoming(400), o => o.Key == first.Key && o.DueDate == first.DueDate);
    });

    [Fact] public Task ADueReminderPopsUpOnItsOwnButNotWhilePausedOrInQuietHours() => On(app =>
    {
        void DueNow() { var r = app.Store.Reminders[0]; app.Popups.Queue.Add(new(PopupItem.PlannedId(r.Uuid, app.Now), r.Uuid, app.Now, app.Now.AddSeconds(-1))); app.Plan(); Settle(); }
        app.Prefs.Set("waitWhileTyping", false);
        app.Store.Reminders[0].IsEnabled = true;
        DueNow();
        Assert.Single(app.Popups.Cards);
        app.PauseFor(PauseOption.Hour);
        Assert.Empty(app.Popups.Cards);
        Assert.All(app.Popups.Queue.Pending, i => Assert.True(i.FireDate >= app.PausedUntil));
        app.Resume();
        Assert.False(app.IsPaused);
        app.Prefs.Set("quietHoursEnabled", true);
        app.Plan();
        Assert.DoesNotContain(app.Popups.Queue.Pending, i => i.Id.StartsWith(PopupItem.PlannedPrefix) && app.Prefs.QuietHours.Contains(i.FireDate));
    });

    [Fact] public Task TheTrayIconIsARealIconFileWithEverySize() => session.Dispatch(() =>
    {
        var bytes = App.TrayIconFile(Friend.Water, false).ToArray();
        Assert.Equal([0, 0, 1, 0, 7, 0], bytes[..6]);
        for (var i = 0; i < 7; i++)
        {
            var entry = bytes.AsSpan(6 + 16 * i, 16);
            var (length, offset) = (BitConverter.ToInt32(entry[8..]), BitConverter.ToInt32(entry[12..]));
            Assert.True(entry[0] == entry[1] && entry[0] is >= 16 and <= 48 && offset + length <= bytes.Length);
        }
        return 0;
    }, TestContext.Current.CancellationToken);

    [Fact] public Task TheThemeAndLanguageChangeWhileItsOpen() => On(app =>
    {
        foreach (var theme in new[] { "dark", "light", "system" }) { app.Window!.Go("settings"); App.ApplyTheme(theme); app.Window.Rebuild(); Settle(); }
        foreach (var language in new[] { "bn", "en" })
        {
            app.Window!.Go("settings");
            Settle();
            var box = app.Window.GetVisualDescendants().OfType<ComboBox>().First(b => AutomationProperties.GetName(b) == L.T("Language"));
            box.SelectedIndex = language == "bn" ? 2 : 1;
            Settle();
            Assert.Equal(language, L.Language);
            app.Window.Go("today");
            Settle();
        }
    });

    // These ask the system for a file, a folder or a website, take over the screen, or quit.
    static readonly string[] leave = ["Back Up Now…", "Restore…", "Show in File Explorer", "Reminder History…", "Habit History…", "Check Now", "Try It", "Quit Dayglim"];

    /// <summary>Everything that can be pressed, switched or chosen, one after another, each on a fresh screen and twice over,
    /// since the second time is when leftovers of the first get in the way. Menus are opened and every entry chosen.</summary>
    static int UseEverything(AppState app, Func<Visual?> open)
    {
        // A schedule has a hundred of the same kind; the first few will do.
        static List<Control> Controls(Visual root) { var alike = 0; return [.. All(root).Where(c => c.Parent is not Placed || alike++ < 5)]; }
        static List<Control> All(Visual root) => [.. root.GetVisualDescendants().OfType<Control>().Where(c => c is Button or ComboBox or TextBox or CheckBox or RadioButton or ToggleSwitch or TimePicker or CalendarDatePicker or Slider
            && c.IsEffectivelyVisible && c.IsEffectivelyEnabled && c.TemplatedParent is null && (c is not Button || c is Avalonia.Controls.Primitives.ToggleButton || Name((Button)c) is { } name && !leave.Contains(name)))];
        var used = 0;
        void Use(Control control, int menuEntry)
        {
            used++;
            switch (control)
            {
                case Avalonia.Controls.Primitives.ToggleButton toggle: toggle.IsChecked = toggle.IsChecked != true; break;
                case Button button:
                    var before = Ui.LastMenu;
                    button.RaiseEvent(new RoutedEventArgs(Button.ClickEvent));
                    Settle();
                    if (Ui.LastMenu != before && Ui.LastMenu is { } menu)
                    {
                        var items = menu.Items.OfType<MenuItem>().Where(m => m.IsEnabled && !leave.Contains(m.Header as string)).ToList();
                        if (menuEntry < items.Count) items[menuEntry].RaiseEvent(new RoutedEventArgs(MenuItem.ClickEvent));
                        menu.Hide();
                    }
                    break;
                case ComboBox box: for (var i = 0; i < box.ItemCount; i++) { box.SelectedIndex = i; Settle(); } break;
                case TextBox box: box.Text = "Something else"; Settle(); box.Text = ""; break;
                case TimePicker picker: picker.SelectedTime = new TimeSpan(23, 45, 0); break;
                case CalendarDatePicker picker: picker.SelectedDate = DateTime.Today.AddDays(3); break;
                case Slider slider: slider.Value = 0.3; break;
            }
            Settle();
        }
        void Reset() { app.Popups.DismissAll(); if (app.Window is { } w) w.CloseSheet(); }

        var total = open() is { } first ? Controls(first).Count : 0;
        for (var index = 0; index < total; index++)
            for (var entry = 0; entry < 3; entry++)
            {
                Reset();
                if (open() is not { } root) break;
                var controls = Controls(root);
                if (index >= controls.Count) break;
                var (control, menus) = (controls[index], Ui.LastMenu);
                Use(control, entry * 4);
                // Again, on whatever is there now.
                controls = Controls(root);
                if (index < controls.Count) Use(controls[index], entry * 4 + 1);
                if (Ui.LastMenu == menus) break; // Not a menu: once is enough.
            }
        Reset();
        return used;
    }

    static Func<Visual?> Page(AppState app, string page) => () => { app.ShowWindow(page); Settle(); return app.Window; };
    static Func<Visual?> Sheet(AppState app, Action<MainWindow> show) => () =>
    {
        app.ShowWindow("insights");
        show(app.Window!);
        Settle();
        return app.Window!.GetVisualDescendants().OfType<UserControl>().Last(c => c is ReminderEditor or HabitEditor or WelcomeSheet or RestoreSheet);
    };

    [Theory, InlineData("today"), InlineData("habits"), InlineData("schedule"), InlineData("insights"), InlineData("reminders"), InlineData("sleep"), InlineData("settings")]
    public Task EverythingOnThePageWorks(string page) => On(app => { app.Prefs.Set("keepReport", true); Assert.True(UseEverything(app, Page(app, page)) > 15); });

    [Theory, InlineData("today"), InlineData("schedule"), InlineData("other")]
    public Task EverythingWorksWithoutAReport(string page) => On(app => Assert.True(UseEverything(app, Page(app, page)) > 12));

    [Fact] public Task EverythingAFriendsCardOpensWorks() => On(app =>
    {
        foreach (var friend in Friends.All)
            UseEverything(app, () =>
            {
                app.ShowWindow("today");
                app.Window!.CloseSheet();
                Settle();
                var card = Buttons(app.Window).First(b => Name(b)!.StartsWith(friend.Title() + ", "));
                card.RaiseEvent(new RoutedEventArgs(Button.ClickEvent));
                Settle();
                return FriendMenu.Last?.Content as Visual;
            });
    });

    [Fact] public Task EverythingInTheReminderEditorWorks() => On(app =>
    {
        UseEverything(app, Sheet(app, w => w.EditReminder(null, app.NewDraft(ReminderCategory.Hydration))));
        foreach (var kind in Enum.GetValues<RepeatKind>())
            UseEverything(app, Sheet(app, w => { var r = app.Store.Reminders.FirstOrDefault() ?? app.Store.Save(new ReminderDraft { Title = "Water" }, null); r.Schedule = r.Schedule with { Kind = kind }; w.EditReminder(r, new(r)); }));
    });

    [Fact] public Task EverythingInTheOtherSheetsWorks() => On(app =>
    {
        UseEverything(app, Sheet(app, w => w.EditHabit(null)));
        UseEverything(app, Sheet(app, w => w.EditHabit(app.Store.Habits.FirstOrDefault())));
        UseEverything(app, Sheet(app, w => w.ShowWelcome()));
        var backup = app.MakeBackup();
        UseEverything(app, Sheet(app, w => w.ShowSheet(new RestoreSheet(app, backup, "backup"))));
        app.Store.EraseAll();
        UseEverything(app, Sheet(app, w => { app.Store.EraseAll(); w.ShowWelcome(); }));
        UseEverything(app, Sheet(app, w => { app.Store.EraseAll(); w.ShowWelcome(); Settle(); Press(w, "Continue"); }));
    });

    [Fact] public Task ThePanelsGearOpensSettings() => On(app =>
    {
        app.TogglePanel();
        Settle();
        var before = Ui.LastMenu;
        Press(app.Panel!, "Settings and Quit");
        Assert.NotSame(before, Ui.LastMenu);
        Ui.LastMenu!.Items.OfType<MenuItem>().First(m => m.Header as string == "Settings…").RaiseEvent(new RoutedEventArgs(MenuItem.ClickEvent));
        Settle();
        Assert.Equal("settings", app.Window!.PageName);
        Assert.Null(app.Panel);
    });

    [Fact] public Task TheShortcutButtonListens() => On(app =>
    {
        app.ShowWindow("settings");
        Settle();
        var button = app.Window!.GetVisualDescendants().OfType<Button>().First(b => Says(b, app.ShortcutText));
        button.RaiseEvent(new RoutedEventArgs(Button.ClickEvent));
        Settle();
        Assert.True(Says(button, "Press the keys…"));
        static bool Says(Button button, string text) => button.GetLogicalDescendants().OfType<TextBlock>().Any(t => t.Text == text);
    });

    [Fact] public Task EverythingInThePanelAndPopupsWorks() => On(app =>
    {
        app.Prefs.Set("keepReport", true);
        UseEverything(app, () => { app.Panel?.Close(); Thread.Sleep(320); app.TogglePanel(); Settle(); return app.Panel; });
        UseEverything(app, () => { app.Preview(quietly: true); app.ShowWeeklyNow(); Settle(); return app.Popups.Window; });
    });
}
