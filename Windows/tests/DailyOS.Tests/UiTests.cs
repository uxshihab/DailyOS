using Avalonia;
using Avalonia.Automation;
using Avalonia.Controls;
using Avalonia.Headless;
using Avalonia.Interactivity;
using Avalonia.Threading;
using Avalonia.VisualTree;
using DailyOS.Core;
using Xunit;

namespace DailyOS.Tests;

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
        Press(window, "Sleep & Rest");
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

    [Fact] public Task ThePopupsButtonsAnswerItsReminder() => On(app =>
    {
        var reminder = app.Store.Reminders.First(r => r.Kind == ReminderCategory.Hydration);
        PopupCard Card(int minutes) => new() { Reminder = reminder.Uuid, Occurrence = app.Now.AddMinutes(-minutes), Title = reminder.Title, Category = reminder.Kind, Animation = AlertAnimation.None };
        foreach (var (button, minutes, resolved) in new[] { ("Done", 1, true), ("Skip", 2, true), ("Snooze", 3, false) })
        {
            var card = Card(minutes);
            Assert.True(app.Popups.Present(card));
            Settle();
            Press(app.Popups.Window!, button);
            Assert.Null(app.Popups.Window);
            Assert.Equal(resolved, app.Store.IsResolved(reminder.Uuid, card.Occurrence));
        }
        Assert.Contains(app.Popups.Queue.Pending, i => i.Id.StartsWith(PopupItem.SnoozePrefix));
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

    [Fact] public Task EveryButtonOnEveryPageCanBePressed() => On(app =>
    {
        var window = app.Window!;
        // These ask the system for a file, a folder or a website, or start something that takes over the screen.
        string[] leave = ["Back Up Now…", "Restore…", "Show in File Explorer", "Reminder History…", "Habit History…", "Check Now", "Try It"];
        var pressed = 0;
        foreach (var page in new[] { "today", "habits", "schedule", "insights", "reminders", "sleep", "settings" })
        {
            window.Go(page);
            Settle();
            foreach (var name in Buttons(window).Select(b => Name(b)!).Distinct().Except(leave).ToList())
            {
                window.Go(page);
                Settle();
                if (Buttons(window).FirstOrDefault(b => Name(b) == name) is not { } button) continue;
                button.RaiseEvent(new RoutedEventArgs(Button.ClickEvent));
                Settle();
                pressed++;
                window.CloseSheet();
                app.Popups.DismissAll();
            }
        }
        Assert.True(pressed > 120, $"Only {pressed} buttons");
    });
}
