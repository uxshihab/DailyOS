using Avalonia;
using Avalonia.Controls;
using Avalonia.Headless;
using Avalonia.Media.Imaging;
using Avalonia.Threading;
using Avalonia.VisualTree;
using DailyOS.Core;

namespace DailyOS;

/// <summary>`--shots folder [en-light …]` draws the app's screens with example data, without a desktop.</summary>
public static class Shots
{
    public static int Run(string folder, string[] only)
    {
        Directory.CreateDirectory(folder);
        Program.Configure().UseSkia().UseHeadless(new AvaloniaHeadlessPlatformOptions { UseHeadlessDrawing = false }).SetupWithoutStarting();
        foreach (var (language, theme) in new[] { ("en", "light"), ("en", "dark"), ("bn", "light") })
        {
            if (only.Length > 0 && !only.Contains($"{language}-{theme}")) continue;
            var prefs = new Preferences();
            prefs.Set("language", language);
            prefs.Set("userName", language == "bn" ? "শিহাব" : "Alex");
            var store = new Store();
            var app = new AppState(store, prefs, isDemo: true);
            store.AddSamples(app.Now);
            App.ApplyTheme(theme);
            app.Plan();
            var prefix = $"{language}-{theme}-";
            app.ShowWindow();
            var window = app.Window!;
            foreach (var page in new[] { "today", "habits", "schedule", "insights", "reminders", "eyeCare", "settings" }) { window.Go(page); Save(window, folder, prefix + page); }
            window.Width = 1000; window.Go("today"); Save(window, folder, prefix + "today-small"); window.Width = 1120;
            window.Go("schedule");
            foreach (var view in new[] { L.T("Day"), L.T("Month") }) { Settle(); Press(window, view); Save(window, folder, prefix + (view == L.T("Day") ? "day" : "month")); }
            window.Height = 3700; window.Go("settings"); Save(window, folder, prefix + "settings-all");
            window.Height = 1900; window.Go("insights"); Save(window, folder, prefix + "insights-all");
            window.Height = 1250; window.Go("today");
            var draft = app.NewDraft(ReminderCategory.EyeCare);
            draft.Apply(Core.Template.For(ReminderCategory.EyeCare).First());
            window.EditReminder(null, draft);
            Save(window, folder, prefix + "editor-all"); window.CloseSheet();
            window.Height = 760;
            window.EditReminder(null, app.NewDraft(ReminderCategory.EyeCare));
            Save(window, folder, prefix + "editor");
            window.EditHabit(store.Habits[0]);
            Save(window, folder, prefix + "habit-editor");
            window.ShowWelcome();
            Save(window, folder, prefix + "welcome");
            window.ShowSheet(new RestoreSheet(app, app.MakeBackup(), "DailyOS 2026-12-24.dailyosbackup"), 520);
            Save(window, folder, prefix + "restore");
            window.CloseSheet();

            var reminder = store.Reminders.First(r => r.Kind == ReminderCategory.EyeCare);
            app.Popups.Present(new() { Reminder = reminder.Uuid, Occurrence = app.Now, Title = reminder.Title, Body = reminder.PopupText, Category = reminder.Kind, Animation = AlertAnimation.None });
            app.Preview(quietly: true);
            Save(app.Popups.Window!, folder, prefix + "popup");
            app.Popups.DismissAll();
            app.ShowWeeklyNow();
            Save(app.Popups.Window!, folder, prefix + "weekly");
            app.Popups.DismissAll();
            app.TogglePanel();
            Save(app.Panel!, folder, prefix + "panel");
            app.Panel!.Close();
            app.ShowUpdate(new Release("v9.0", null, "## What's new\n- A calmer look for popups\n- Faster start\n- Fixes for multiple screens", new("https://github.com/uxshihab/DailyOS"), false, false, [new("DailyOS-Setup.exe", new("https://github.com/uxshihab/DailyOS/releases/download/v9.0/DailyOS-Setup.exe"), 1)]), activate: true);
            Save(app.UpdateWindow!, folder, prefix + "update");
            app.UpdateWindow!.Close();
            app.PreviewBreak();
            Save(app.BreakWindows[0], folder, prefix + "break");
            app.CancelBreak();
            window.Close();
        }
        for (var i = 0; i < 4; i++) File.WriteAllBytes(Path.Combine(folder, $"tray-{i}.png"), App.TrayImage(i / 3.0, i == 1, i == 3).ToArray());
        return 0;
    }

    static void Press(Visual root, string name) => root.GetVisualDescendants().OfType<Button>().First(b => Avalonia.Automation.AutomationProperties.GetName(b) == name).RaiseEvent(new Avalonia.Interactivity.RoutedEventArgs(Button.ClickEvent));

    /// <summary>Lets layout and entrances finish.</summary>
    static void Settle() { for (var i = 0; i < 10; i++) { Dispatcher.UIThread.RunJobs(); AvaloniaHeadlessPlatform.ForceRenderTimerTick(); Thread.Sleep(55); } }

    static void Save(TopLevel window, string folder, string name)
    {
        Settle();
        window.CaptureRenderedFrame()?.Save(Path.Combine(folder, name + ".png"), PngBitmapEncoderOptions.Default);
        Console.WriteLine(name);
    }
}

/// <summary>`--check report.txt` walks through the real app on a real desktop: a reminder comes due and
/// pops up, someone clicks Done, then the tray panel, a break and the window each show for a moment.
/// installer/check.ps1 does the clicking and takes the pictures.</summary>
public static class Checks
{
    public static async void Run(AppState app, string report)
    {
        void Say(string text) => File.AppendAllText(report, $"{DateTime.Now:HH:mm:ss} {text}\n");
        async Task<bool> Until(Func<bool> condition, double seconds)
        { for (var end = DateTime.Now.AddSeconds(seconds); DateTime.Now < end; await Task.Delay(200)) if (condition()) return true; return false; }
        try
        {
            // Nobody touches a test machine, which isn't the same as being away.
            app.Prefs.Set("awayMinutes", 600);
            var due = Cal.At(Cal.Day(app.Now), Cal.MinuteOfDay(app.Now) + (Cal.Local(app.Now).Second > 45 ? 2 : 1));
            var draft = app.NewDraft(ReminderCategory.Hydration);
            draft.Apply(Core.Template.For(ReminderCategory.Hydration).First());
            draft.Schedule = new() { Kind = RepeatKind.Once, StartDate = Cal.Day(due), MinuteOfDay = Cal.MinuteOfDay(due) };
            var reminder = app.Store.Save(draft, null);
            var platform = Platform.Current;
            Say($"START {AppState.Version}, due {due:HH:mm:ss}. {app.PopupStatus}. Shortcut taken: {app.ShortcutTaken}, idle {platform.Idle.TotalSeconds:0}s, presenting {platform.IsPresenting}, locked {platform.IsLocked}");

            if (!await Until(() => app.Popups.Window is { IsVisible: true }, 160)) { Say($"FAIL no popup. {app.PopupStatus}, hold {app.Hold}, waiting {app.Popups.Queue.Pending.Count}"); return; }
            var window = app.Popups.Window!;
            var late = (app.Now - due).TotalSeconds;
            await Task.Delay(1200);
            var done = window.GetVisualDescendants().OfType<Button>().First(b => Avalonia.Automation.AutomationProperties.GetName(b) == L.T("Done"));
            var at = done.PointToScreen(new(done.Bounds.Width / 2, done.Bounds.Height / 2));
            Say($"POPUP {late:0.0}s after its time, at {window.Position}, {window.ClientSize}, scale {window.RenderScaling}, took the keyboard: {window.IsActive}");
            Say($"CLICK {at.X} {at.Y}");
            if (!await Until(() => app.Store.IsResolved(reminder.Uuid, due), 40)) { Say("FAIL clicking Done did nothing"); return; }
            Say($"DONE clicked. Popup gone: {app.Popups.Window is null}");

            app.ShowWindow("today");
            app.Window!.EditReminder(null, app.NewDraft(ReminderCategory.Hydration));
            await Task.Delay(1500);
            async Task<bool> Click(string what, Control target, Func<bool> worked)
            {
                var middle = target.PointToScreen(new(target.Bounds.Width / 2, target.Bounds.Height / 2));
                Say($"CLICK {middle.X} {middle.Y} {what}");
                return await Until(worked, 15);
            }
            Button Find(string name) => app.Window!.GetVisualDescendants().OfType<Button>().Last(b => Avalonia.Automation.AutomationProperties.GetName(b) == name);
            var wanted = Core.Template.For(ReminderCategory.Hydration).First().Title;
            if (!await Click("a suggestion", Find(wanted), () => app.Window!.GetVisualDescendants().OfType<TextBox>().Any(b => b.Text == wanted))) { Say("FAIL the suggestion didn't fill the form"); return; }
            await Task.Delay(400);
            Say("EDITOR filled by a suggestion");
            await Task.Delay(1500);
            var count = app.Store.Reminders.Count;
            if (!await Click("Add Reminder", Find(L.T("Add Reminder")), () => app.Store.Reminders.Count == count + 1)) { Say("FAIL the reminder wasn't added"); return; }
            Say("ADDED with the mouse");
            var failed = false;
            app.Window.ShowSheet(Ui.Button("Fail", () => { failed = true; throw new InvalidOperationException("A check of what happens when a button fails."); }, height: 80), 300);
            await Task.Delay(800);
            if (!await Click("a button that fails", Find("Fail"), () => failed)) { Say("FAIL the failing button wasn't pressed"); return; }
            await Task.Delay(1500);
            app.Window.CloseSheet();
            Say("SURVIVED a button that fails");

            app.Store.AddSamples(app.Now);
            await Task.Delay(500);
            Say("TRAY waiting for a click on the icon next to the clock");
            if (!await Until(() => app.Panel is not null, 45)) { Say("FAIL the tray icon didn't open the panel"); return; }
            await Task.Delay(1500);
            Say($"PANEL at {app.Panel?.Position}, {app.Panel?.ClientSize}");
            await Task.Delay(4000);
            app.Panel?.Close();
            app.PreviewBreak();
            await Task.Delay(1500);
            Say($"BREAK {app.BreakWindows.Count} window, {app.BreakWindows[0].ClientSize} at {app.BreakWindows[0].Position}");
            await Task.Delay(4000);
            app.CancelBreak();
            app.Preview();
            app.ShowWeeklyNow();
            app.ShowWindow("today");
            await Task.Delay(1500);
            Say($"WINDOW {app.Window?.ClientSize}, cards {app.Popups.Cards.Count}");
            await Task.Delay(4000);
            Say("PASS");
        }
        catch (Exception error) { Say($"FAIL {error}"); }
    }
}
