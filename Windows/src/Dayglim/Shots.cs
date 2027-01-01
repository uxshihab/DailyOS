using Avalonia;
using Avalonia.Controls;
using Avalonia.Headless;
using Avalonia.Media.Imaging;
using Avalonia.Threading;
using Avalonia.VisualTree;
using Dayglim.Core;

namespace Dayglim;

/// <summary>`--shots folder [en-light …] [pages|cards]` draws the app's screens with example data, without a desktop.</summary>
public static class Shots
{
    public static int Run(string folder, string[] only)
    {
        Directory.CreateDirectory(folder);
        Program.Configure().UseSkia().UseHeadless(new AvaloniaHeadlessPlatformOptions { UseHeadlessDrawing = false }).SetupWithoutStarting();
        foreach (var (language, theme) in new[] { ("en", "light"), ("en", "dark"), ("bn", "light") })
        {
            if (only.Any(o => o.Contains('-')) && !only.Contains($"{language}-{theme}")) continue;
            var prefs = new Preferences();
            prefs.Set("language", language);
            prefs.Set("userName", language == "bn" ? "শিহাব" : "Alex");
            var store = new Store();
            var app = new AppState(store, prefs, isDemo: true);
            store.AddSamples(app.Now);
            App.ApplyTheme(theme);
            app.ChooseHowToRemind();
            prefs.Set("explainsLeaving", null);
            foreach (var (title, kind, schedule) in new[] { ("Long walk", ReminderCategory.PhysicalHealth, new Schedule { Kind = RepeatKind.Custom, CustomWeekdays = new HashSet<int> { 7 }, MinuteOfDay = 17 * 60, StartDate = Cal.Day(app.Now).AddDays(-28) }), ("Dentist", ReminderCategory.PersonalCare, new Schedule { Kind = RepeatKind.Once, StartDate = Cal.Day(app.Now).AddDays(2), MinuteOfDay = 16 * 60 }) })
                store.Save(new ReminderDraft { Title = title, Category = kind, Schedule = schedule }, null);
            app.Plan();
            var prefix = $"{language}-{theme}-";
            app.ShowWindow();
            var window = app.Window!;
            if (!only.Contains("pages")) { prefs.Set("keepReport", false); Card("popup"); prefs.Set("keepReport", true); Card("popup-report"); prefs.Set("keepReport", false); }
            if (only.Contains("cards")) { window.Close(); continue; }
            (window.Width, window.Height) = (1180, 742);
            // As it is for someone new, and then with a report.
            prefs.Set("keepReport", false);
            foreach (var page in new[] { "today", "reminders", "water", "schedule", "settings" }) { window.Go(page); Save(window, folder, prefix + page); }
            window.Go("schedule"); Settle(); window.MouseMove(new(80, 153)); Save(window, folder, prefix + "sidebar"); window.MouseMove(new(700, 400));
            foreach (var view in new[] { L.T("Day"), L.T("Month") }) { Settle(); Press(window, view); Save(window, folder, prefix + (view == L.T("Day") ? "day" : "month")); }
            app.SetOff(Friend.Stretch, true);
            app.PauseFor(PauseOption.Hour);
            window.Go("today"); Save(window, folder, prefix + "today-quiet");
            Panel("panel-quiet");
            app.Resume(); app.SetOff(Friend.Stretch, false);
            Panel("panel");
            window.Go("today"); Settle();
            window.GetVisualDescendants().OfType<Button>().First(b => Avalonia.Automation.AutomationProperties.GetName(b)?.StartsWith(Friend.Stretch.Title() + ",") == true).RaiseEvent(new Avalonia.Interactivity.RoutedEventArgs(Button.ClickEvent));
            Settle();
            var menu = (Control)FriendMenu.Last!.Content!;
            FriendMenu.Last.Hide(); FriendMenu.Last.Content = null;
            var frame = new Window { SizeToContent = SizeToContent.WidthAndHeight, Background = Ui.CardFill, Content = new Border { Padding = new(14), Child = menu.Free() } };
            frame.Show(); Save(frame, folder, prefix + "friend-menu"); frame.Close();
            prefs.Set("keepReport", true);
            foreach (var page in new[] { "today", "habits", "insights" }) { window.Go(page); Save(window, folder, prefix + page + (page == "today" ? "-report" : "")); }
            Panel("panel-report");
            window.Width = 900; window.Go("today"); Save(window, folder, prefix + "today-small"); window.Go("reminders"); Save(window, folder, prefix + "reminders-small"); window.Width = 1180;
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
            window.ShowSheet(new RestoreSheet(app, app.MakeBackup(), "Dayglim 2026-12-24.dayglimbackup"), 520);
            Save(window, folder, prefix + "restore");
            window.CloseSheet();
            app.ShowWeeklyNow();
            Save(app.Popups.Window!, folder, prefix + "weekly");
            app.Popups.DismissAll();
            app.ShowUpdate(new Release("v9.0", null, "## What's new\n- A calmer look for popups\n- Faster start\n- Fixes for multiple screens", new("https://github.com/uxshihab/Dayglim"), false, false, [new("Dayglim-Setup.exe", new("https://github.com/uxshihab/Dayglim/releases/download/v9.0/Dayglim-Setup.exe"), 1)]), activate: true);
            Save(app.UpdateWindow!, folder, prefix + "update");
            app.UpdateWindow!.Close();
            app.PreviewBreak();
            Save(app.BreakWindows[0], folder, prefix + "break");
            app.CancelBreak();
            window.Close();

            void Panel(string name) { app.TogglePanel(); Save(app.Panel!, folder, prefix + name); app.Panel!.Close(); Thread.Sleep(320); }
            void Card(string name)
            {
                foreach (var style in Enum.GetValues<CardStyle>())
                {
                    prefs.Set("popupStyle", style.Raw());
                    foreach (var friend in Friends.All)
                    {
                        // The large and the small size have one of them each.
                        prefs.Set("popupSize", friend == Friend.Stretch ? "large" : friend == Friend.Meals ? "compact" : "regular");
                        var reminder = store.Reminders.FirstOrDefault(r => r.Who() == friend);
                        var kind = reminder?.Kind ?? ReminderCategory.PersonalCare;
                        app.Popups.Present(new() { Reminder = reminder?.Uuid ?? Guid.NewGuid(), Occurrence = app.Now, Title = reminder?.Title ?? kind.Title(), Body = reminder?.PopupText ?? kind.Nudge(), Category = kind, WaitsForAnswer = friend == Friend.Calm });
                        app.Popups.Window!.Background = Ui.Fill(theme == "dark" ? 0x3D4657u : 0xCFDDEAu); // A desktop to float over.
                        Save(app.Popups.Window!, folder, $"{prefix}{name}-{style.Raw()}-{friend}");
                        app.Popups.Window!.MouseMove(new(260, app.Popups.Window!.ClientSize.Height - 60));
                        Save(app.Popups.Window!, folder, $"{prefix}{name}-{style.Raw()}-{friend}-pointed");
                        app.Popups.DismissAll();
                    }
                }
                prefs.Set("popupStyle", null);
                prefs.Set("popupSize", null);
            }
        }
        for (var i = 0; i < Friends.All.Length; i++) File.WriteAllBytes(Path.Combine(folder, $"tray-{i}.png"), Pictures.TrayImage(Friends.All[i], i == 5).ToArray());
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
            // This one stays until it's clicked. Another one then has to leave by itself.
            (draft.WaitsForAnswer, draft.Schedule) = (true, new() { Kind = RepeatKind.Once, StartDate = Cal.Day(due), MinuteOfDay = Cal.MinuteOfDay(due) });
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

            // Two together come one by one, here in the other two designs.
            reminder.WaitsForAnswer = false;
            app.Prefs.Set("popupStyle", CardStyle.Pixel.Raw());
            app.ShowNow(reminder);
            var up = app.Now;
            app.Popups.Present(new() { Reminder = Guid.NewGuid(), Occurrence = app.Now, Title = "The second one", Body = "It waited for its turn.", Category = ReminderCategory.PhysicalHealth });
            await Task.Delay(1200);
            Say($"PIXEL shows {app.Popups.Shown?.Title}, {app.Popups.Cards.Count} cards, {app.Popups.Window?.ClientSize}");
            if (!await Until(() => app.Popups.Window is null, 20)) { Say("FAIL the card never left by itself"); return; }
            Say($"LEFT by itself after {(app.Now - up).TotalSeconds:0.0}s");
            app.Prefs.Set("popupStyle", CardStyle.OnTop.Raw());
            if (!await Until(() => app.Popups.Shown?.Title == "The second one", 5)) { Say("FAIL the second card never came"); return; }
            await Task.Delay(1200);
            Say($"ONTOP shows {app.Popups.Shown?.Title}, {app.Popups.Cards.Count} cards, {app.Popups.Window?.ClientSize}");
            if (!await Until(() => app.Popups.Window is null && app.Popups.Cards.Count == 0, 20)) { Say("FAIL the second card never left"); return; }
            app.Prefs.Set("popupStyle", null);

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
            app.Window.ShowSheet(Ui.Button("Fail", () => { failed = true; throw new InvalidOperationException("A check of what happens when a button fails."); }, tall: 80), 300);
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

    /// <summary>Writes one of everything and reads it back. Parts of .NET are left out of the app, and a file is
    /// where a missing one would show.</summary>
    static string? FilesProblem(AppState app)
    {
        app.Store.AddSamples(app.Now);
        var written = app.MakeBackup().Encode();
        if (Archive.Decode(written).Encode() != written) return "a backup came back different";
        if (app.Store.Reminders.Count < 5 || app.Store.Habits.Count == 0) return "there was too little to write";
        var folder = Path.Combine(Path.GetTempPath(), $"dayglim-files-{Guid.NewGuid():N}");
        Directory.CreateDirectory(folder);
        string data = Path.Combine(folder, "data.json"), settings = Path.Combine(folder, "settings.json");
        new Store(data).AddSamples(app.Now);
        var again = new Store(data);
        if (again.Reminders.Count != app.Store.Reminders.Count || again.Habits.Count != app.Store.Habits.Count) return $"saved data came back with {again.Reminders.Count} reminders and {again.Habits.Count} habits";
        var prefs = new Preferences(settings);
        (string Key, object Value)[] some = [("userName", "Someone"), ("cardSeconds", 8), ("keepReport", true), ("lastUpdateCheck", app.Now)];
        foreach (var (key, value) in some) prefs.Set(key, value);
        prefs = new Preferences(settings);
        return prefs.Text("userName") == "Someone" && prefs.Number("cardSeconds") == 8 && prefs.Flag("keepReport") && prefs.Moment("lastUpdateCheck") is not null ? null : "settings came back different";
    }

    /// <summary>`--check-files report`: only that, without a desktop.</summary>
    public static int Files(string report)
    {
        Program.Configure().UseSkia().UseHeadless(new AvaloniaHeadlessPlatformOptions { UseHeadlessDrawing = false }).SetupWithoutStarting();
        string? problem;
        try { problem = FilesProblem(new AppState(new Store(), new Preferences(), isDemo: true)); } catch (Exception error) { problem = error.ToString(); }
        File.WriteAllText(report, problem ?? "PASS");
        return problem is null ? 0 : 1;
    }

    /// <summary>What's different in the copy from the Microsoft Store: opening at sign-in, its folder and its updates.</summary>
    public static async void RunStore(AppState app, string report)
    {
        void Say(string text) => File.AppendAllText(report, $"{DateTime.Now:HH:mm:ss} {text}\n");
        try
        {
            Say($"START {AppState.Version}, in a package: {StorePackage.IsIn}, folder {StorePackage.Folder}");
            if (!StorePackage.IsIn) { Say("FAIL it doesn't know it came from the Store"); return; }
            foreach (var on in new[] { true, false, true })
            {
                Platform.Current.OpensAtLogin = on;
                await Task.Delay(300);
                if (Platform.Current.OpensAtLogin != on) { Say($"FAIL opening at sign-in didn't turn {(on ? "on" : "off")}"); return; }
                Say($"SIGNIN {(on ? "on" : "off")}");
            }
            if (FilesProblem(app) is { } problem) { Say($"FAIL {problem}"); return; }
            Say("FILES saved and read back");
            app.ShowWindow("settings");
            await Task.Delay(1500);
            if (!app.Window!.GetVisualDescendants().OfType<Button>().Any(b => Avalonia.Automation.AutomationProperties.GetName(b) == L.T("Open Microsoft Store"))) { Say("FAIL Settings doesn't mention the Store"); return; }
            Say("PASS");
        }
        catch (Exception error) { Say($"FAIL {error}"); }
    }
}
