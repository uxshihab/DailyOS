using Avalonia;
using Avalonia.Controls;
using Avalonia.Input;
using Avalonia.Layout;
using Avalonia.LogicalTree;
using Avalonia.Media;
using Avalonia.Platform.Storage;
using Dayglim.Core;
using FluentIcons.Common;

namespace Dayglim;

public sealed class SettingsPage(AppState app) : Page(app)
{
    protected override double MaximumWidth => 760;
    public override bool FollowsChanges => false;
    Preferences Prefs => App.Prefs;

    Control Toggle(string label, string key, Action? then = null, string? note = null, bool rebuild = false) =>
        Form.Row(label, Ui.Switch(Prefs.Flag(key), on => { Prefs.Set(key, on); then?.Invoke(); if (rebuild) Refresh(); }, label), note);
    Control Choose<T>(string label, string key, IReadOnlyList<(T, string)> options, T current, Action? then = null) where T : notnull =>
        Form.Row(label, Ui.Pick(options, current, value => { Prefs.Set(key, value is Enum e ? RawName(e) : value); then?.Invoke(); }, label));
    static string RawName(Enum value) { var name = value.ToString(); return char.ToLowerInvariant(name[0]) + name[1..]; }
    static (int, string)[] Minutes(int[] options, string key = "%lld minutes") => [.. options.Select(m => (m, L.T(key, m)))];
    static Control Enabled(Control control, bool on) { control.IsEnabled = on; control.Opacity = on ? 1 : 0.45; return control; }

    protected override Control Build() => Ui.Col(26, Ui.Text(L.T("Settings"), 28, FontWeight.Bold), General(), Reminders(), QuietHours(), SmartTiming(), Breaks(), App.KeepsReport ? Weekly() : null, Appearance(), Sound(), Defaults(), Tray(), Backup(), Data(), Updates(), About());

    Control General()
    {
        var name = Form.Field(Prefs.Text("userName"), L.T("Name"), text => Prefs.Set("userName", text), name: L.T("Your name")).Sized(200);
        var language = Prefs.Text("language") is { Length: > 0 } saved ? saved : "system";
        return Form.Group(L.T("General"), null, Form.Row(L.T("Your name"), name),
            Form.Row(L.T("Language"), Ui.Pick([("system", L.T("Same as Windows")), ("en", "English"), ("bn", "বাংলা")], language, choice => { Prefs.Set("language", choice); L.Use(choice); Dayglim.App.ApplyFont(); App.Window?.Rebuild(); App.Plan(); }, L.T("Language"))),
            Form.Row(L.T("Open Dayglim when you sign in"), Ui.Switch(Platform.Current.OpensAtLogin, on => { if (App.IsDemo) return; Platform.Current.OpensAtLogin = on; if (Platform.Current.OpensAtLogin != on) Refresh(); }, L.T("Open Dayglim when you sign in")), L.T("It starts in the tray, so reminders keep coming after a restart.")));
    }

    Control Reminders()
    {
        var on = Prefs.Flag("notificationsEnabled");
        return Ui.Col(10, Ui.Head(L.T("Reminders"), 14), Ui.Columns(12, [Way(false, L.T("Just remind me"), L.T("The card comes, acts it out and leaves. You never have to press anything, and nothing is counted.")),
                Way(true, L.T("Keep a report"), L.T("The card has Done and Later. You get ticks, streaks and the Report page. No answer is left blank."))]),
            Form.Group(null, L.T("Cards float in a corner of the screen, over any app. They need no permission, but Dayglim has to be running: closing its window is fine, quitting isn't."),
                Toggle(L.T("Show reminders when they're due"), "notificationsEnabled", App.Plan, rebuild: true),
                Enabled(Form.Row(L.T("The card stays for"), Ui.Pick([.. CardStay.Options.Append(Prefs.Number("cardSeconds")).Distinct().Order().Select(s => (s, L.T("%lld seconds", s)))], Prefs.Number("cardSeconds"), s => Prefs.Set("cardSeconds", s), L.T("The card stays for")), L.T("Point at it and it waits. A reminder can also be set to wait until you answer.")), on),
                Enabled(Ui.Col(9, Ui.Text(L.T("Card design"), 13.5), Ui.Columns(12, [.. Enum.GetValues<CardStyle>().Select(Design)])), on),
                Enabled(Choose(L.T("Position"), "popupCorner", [("topRight", L.T("Top right")), ("topLeft", L.T("Top left")), ("bottomRight", L.T("Bottom right")), ("bottomLeft", L.T("Bottom left"))], Prefs.Text("popupCorner"), App.Popups.LayoutChanged), on),
                Enabled(Form.Row(L.T("Size"), Ui.Segments([("compact", L.T("Compact")), ("regular", L.T("Regular")), ("large", L.T("Large"))], Prefs.Text("popupSize"), size => { Prefs.Set("popupSize", size); App.Popups.LayoutChanged(); Refresh(); })), on),
                Ui.Bar(null, Ui.Caption(App.PopupStatus, wrap: true), Ui.Button(L.T("Show a Sample"), () => App.Preview()))));
    }

    /// <summary>One of the looks a card can have, as a small copy of the real thing. Choosing it shows a sample.</summary>
    Control Design(CardStyle style)
    {
        var on = App.CardStyle == style;
        var sample = new PopupCard { Occurrence = App.Now, Title = L.T("Drink a glass of water"), Body = L.T("Small sips add up."), Category = ReminderCategory.Hydration, Animation = AlertAnimation.None, IsPreview = true };
        var card = new CardMaker(App, App.Popups).Make(sample, PopupMetrics.For("regular"), style).View;
        card.Margin = new(8, 0, 8, 24);
        // It's a picture: its buttons can't be pressed, reached with Tab or read aloud.
        foreach (var part in card.GetLogicalDescendants().OfType<Control>()) { part.Focusable = false; Avalonia.Automation.AutomationProperties.SetAccessibilityView(part, Avalonia.Automation.AccessibilityView.Raw); }
        var picture = new Viewbox { Child = card, Height = 122, Stretch = Stretch.Uniform, IsHitTestVisible = false };
        var tap = Ui.Tap(Ui.Col(8, picture, Ui.Row(8, Ui.Radio(on), Ui.Text(style.Title(), 13.5, FontWeight.Medium))), () => { Prefs.Set("popupStyle", style.Raw()); App.Popups.LayoutChanged(); Refresh(); }, name: style.Title());
        Ui.Choice(tap, on);
        tap.Padding = new(12);
        return tap;
    }

    /// <summary>One of the two ways reminders can behave.</summary>
    Control Way(bool report, string title, string detail)
    {
        var on = App.KeepsReport == report;
        var tap = Ui.Tap(Ui.Col(8, Ui.Row(9, Ui.Radio(on), Ui.Text(title, 15, FontWeight.SemiBold)), Ui.Text(detail, 13, color: Ui.Secondary, wrap: true)), () => { Prefs.Set("keepReport", report); App.Plan(); Refresh(); }, name: title);
        Ui.Choice(tap, on);
        return tap;
    }

    Control QuietHours()
    {
        var on = Prefs.Flag("quietHoursEnabled");
        void Changed() { App.Plan(); Refresh(); }
        Control Time(string label, string key) => Enabled(Form.Row(label, Ui.Clock(Prefs.Number(key), minute => { Prefs.Set(key, minute); App.Plan(); }, label)), on);
        return Form.Group(L.T("Quiet Hours"), L.T("No notifications are delivered during quiet hours. Reminders still appear in your timeline."), Form.Row(L.T("Quiet hours"), Ui.Switch(on, value => { Prefs.Set("quietHoursEnabled", value); Changed(); }, L.T("Quiet hours"))),
            Time(L.T("From"), "quietHoursStart"), Time(L.T("Until"), "quietHoursEnd"),
            App.QuietText is { } quiet ? Ui.Bar(Ui.Icon(Symbol.WeatherMoon, 15, Ui.Orange, true), Ui.Text(L.T("%@. Nothing pops up now.", quiet), 12, color: Ui.Orange, wrap: true), null, 7) : null);
    }

    Control SmartTiming()
    {
        var timing = Prefs.SmartTiming;
        return Form.Group(L.T("Smart Timing"), L.T("Away means locked, asleep, or no keyboard or mouse input. Working in an ordinary full-screen window doesn't hold reminders. Eye and stretch reminders that come due during a break don't come afterwards. While you type, a popup waits for a gap of 3 seconds, up to a minute."),
            Presence.Line(App), Toggle(L.T("Hold reminders while I'm away"), "holdWhenAway", rebuild: true),
            Enabled(Choose(L.T("Away after"), "awayMinutes", Minutes(SmartTimingSettings.AwayOptions, "%lld minutes without input"), timing.AwayMinutes), timing.HoldWhenAway),
            Toggle(L.T("Hold during full-screen video, calls and presentations"), "holdInFullScreen"),
            Choose(L.T("When I'm back"), "catchUpStyle", [.. Enum.GetValues<CatchUpStyle>().Select(s => (s, s.Title()))], timing.CatchUp),
            Toggle(L.T("Count time away as a break"), "countAwayAsBreak", rebuild: true), Enabled(Choose(L.T("A break is at least"), "breakMinutes", Minutes(SmartTimingSettings.BreakOptions), timing.BreakMinutes), timing.CountAwayAsBreak),
            Toggle(L.T("Wait for a gap when I'm typing"), "waitWhileTyping"));
    }

    Control Breaks()
    {
        static string Length(int seconds) => seconds < 60 ? L.T("%lld seconds", seconds) : Fmt.Duration(seconds / 60);
        var on = Prefs.Flag("guidedBreaks");
        return Form.Group(L.T("Guided Breaks"), L.T("Eye, stretch and breathing cards get a Start button. It fills the screen with a quiet landscape and a countdown. Press Esc to leave early."),
            Toggle(L.T("Offer a guided break"), "guidedBreaks", rebuild: true), Enabled(Choose(L.T("Eye breaks"), "eyeBreakSeconds", [.. BreakGuide.EyeOptions.Select(s => (s, Length(s)))], Prefs.Number("eyeBreakSeconds")), on),
            Enabled(Choose(L.T("Stretch breaks"), "movementBreakSeconds", [.. BreakGuide.MovementOptions.Select(s => (s, Length(s)))], Prefs.Number("movementBreakSeconds")), on), Ui.Bar(null, new Panel(), Ui.Button(L.T("Try It"), App.PreviewBreak)));
    }

    Control Weekly()
    {
        var on = Prefs.Flag("weeklySummary");
        return Form.Group(L.T("Weekly Summary"), L.T("Once a week: what you got done, how it compares with the week before, your best streak and what you left blank most. It's also at the top of Report."),
            Toggle(L.T("Sum up my week"), "weeklySummary", App.Plan, rebuild: true), Enabled(Choose(L.T("Day"), "weeklySummaryDay", [.. Cal.OrderedWeekdays(Fmt.FirstWeekday).Select(d => (d, Fmt.WeekdayName(d, brief: false)))], Prefs.WeeklySchedule.Weekday, App.Plan), on),
            Enabled(Form.Row(L.T("Time"), Ui.Clock(Prefs.WeeklySchedule.MinuteOfDay, minute => { Prefs.Set("weeklySummaryTime", minute); App.Plan(); }, L.T("Time"))), on), Ui.Bar(null, new Panel(), Ui.Button(L.T("Show It Now"), App.ShowWeeklyNow)));
    }

    Control Appearance() => Form.Group(L.T("Appearance"), null,
        Form.Row(L.T("Theme"), Ui.Segments([("system", L.T("System")), ("light", L.T("Light")), ("dark", L.T("Dark"))], Prefs.Text("appearance"), choice => { Prefs.Set("appearance", choice); Dayglim.App.ApplyTheme(choice); App.Window?.Rebuild(); })), Toggle(L.T("Show counts in sidebar"), "showSidebarCounts"));

    Control Sound()
    {
        var on = Prefs.Flag("soundsEnabled");
        var volume = new Slider { Minimum = 0, Maximum = 1, Value = Prefs.Amount("soundVolume"), Width = 200, VerticalAlignment = VerticalAlignment.Center };
        volume.PropertyChanged += (_, e) => { if (e.Property == Slider.ValueProperty) Prefs.Set("soundVolume", Math.Round(volume.Value, 2)); };
        return Form.Group(L.T("Sound"), null, Toggle(L.T("Play sounds"), "soundsEnabled", rebuild: true),
            Enabled(Form.Row(L.T("Default sound"), Ui.Row(4, Ui.IconButton(Symbol.PlayCircle, L.T("Preview sound"), () => Chimes.Play(App.DefaultSound, Prefs.Amount("soundVolume"))), Ui.Pick(Form.Sounds, App.DefaultSound, s => Prefs.Set("defaultSound", s.Raw()), L.T("Default sound")))), on),
            Enabled(Form.Row(L.T("Volume"), Ui.Row(8, Ui.Icon(Symbol.Speaker0, 16, Ui.Secondary), volume, Ui.Icon(Symbol.Speaker2, 16, Ui.Secondary))), on));
    }

    Control Defaults()
    {
        var on = Prefs.Flag("animationsEnabled");
        return Ui.Col(26, Form.Group(L.T("Animation"), Form.Detail(App.DefaultAnimation), Toggle(L.T("Animate cards and pictures"), "animationsEnabled", rebuild: true),
                Enabled(Form.Row(L.T("Default style"), Ui.Row(8, Ui.Button(L.T("Preview"), () => App.Preview(quietly: true)), Ui.Pick(Form.Animations(App.DefaultAnimation), App.DefaultAnimation, a => { Prefs.Set("defaultAnimation", a.Raw()); Refresh(); }, L.T("Default style")))), on)),
            Form.Group(L.T("Reminder Defaults"), null, Choose(L.T("A new reminder is for"), "defaultCategory", [.. Friends.All.Select(f => (f.Category(), f.Title()))], Friends.Of(Kinds.Parse(Prefs.Text("defaultCategory"), ReminderCategory.Hydration)).Category()),
                Choose(L.T("Later means after"), "defaultSnoozeMinutes", Form.Durations(ReminderDraft.SnoozeOptions, Prefs.Number("defaultSnoozeMinutes")), Prefs.Number("defaultSnoozeMinutes"))));
    }

    Control Tray()
    {
        var on = Prefs.Text("windowsShortcutOff") == "";
        var recording = false;
        Button recorder = null!;
        recorder = Ui.Button(App.ShortcutText, () => { recording = true; Show(L.T("Press the keys…")); recorder.Focus(); });
        void Show(string text) => ((TextBlock)recorder.Content!).Text = text;
        recorder.LostFocus += (_, _) => { recording = false; Show(App.ShortcutText); };
        recorder.AddHandler(KeyDownEvent, (_, e) =>
        {
            if (!recording) return;
            e.Handled = true;
            if (e.Key == Key.Escape) { recording = false; Show(App.ShortcutText); return; }
            var name = e.Key switch { >= Key.A and <= Key.Z or >= Key.F1 and <= Key.F24 or Key.Space => e.Key.ToString(), >= Key.D0 and <= Key.D9 => ((int)(e.Key - Key.D0)).ToString(), _ => null };
            if (name is null) return;
            var parts = new (KeyModifiers, string)[] { (KeyModifiers.Control, "Ctrl"), (KeyModifiers.Alt, "Alt"), (KeyModifiers.Shift, "Shift"), (KeyModifiers.Meta, "Win") }.Where(m => e.KeyModifiers.HasFlag(m.Item1)).Select(m => m.Item2).Append(name);
            var text = string.Join('+', parts);
            if (Shortcut.Parse(text) is null) { Show(L.T("Add Ctrl, Alt or Win")); return; }
            recording = false;
            Prefs.Set("windowsShortcut", text);
            App.ApplyShortcut();
            Refresh();
        }, Avalonia.Interactivity.RoutingStrategies.Tunnel);
        return Form.Group(L.T("Tray and Shortcut"), L.T("Dayglim lives in the tray, next to the clock. Its icon is whoever comes next. Windows puts new icons behind the arrow there."),
            Form.Row(L.T("Always show it next to the clock"), Ui.Button(L.T("Taskbar Settings…"), () => Platform.Current.Open("ms-settings:taskbar")), L.T("Turn on Dayglim under “Other system tray icons”, or drag it out from behind the arrow.")),
            Form.Row(L.T("Global shortcut"), Ui.Switch(on, value => { Prefs.Set("windowsShortcutOff", value ? "" : "off"); App.ApplyShortcut(); Refresh(); }, L.T("Global shortcut")), on ? L.T("Press %@ in any app to open the Dayglim panel.", App.ShortcutText) : null),
            Enabled(Form.Row(L.T("Shortcut"), recorder), on), on && App.ShortcutTaken ? Ui.Text(L.T("Another app is already using this shortcut. Record a different one."), 12, color: Ui.Orange, wrap: true) : null);
    }

    Control Backup()
    {
        var backups = AutoBackup.List(AppState.BackupFolder);
        var last = App.IsDemo || backups.Count == 0 ? L.T("No automatic backups yet") : backups[0].Day == Today ? L.T("Last backup: today") : backups[0].Day == Today.AddDays(-1) ? L.T("Last backup: yesterday") : L.T("Last backup: %@", Fmt.ShortDate(backups[0].Day));
        var note = App.IsDemo || backups.Count == 0 ? L.T("The first one is made once you have reminders or habits.") : null;
        var restore = Ui.MenuButton(Symbol.History, L.T("Restore"), () => backups.Select(b => new Ui.MenuEntry(Fmt.LongDate(b.Day), () => App.OpenBackup(b.Path)))
            .Append(Ui.MenuEntry.Divider).Concat(AppState.SafetyCopies.Select(c => new Ui.MenuEntry(L.T("Before a restore, %@", $"{Fmt.ShortDate(Cal.Day(c.Made))}, {Fmt.Time(c.Made)}"), () => App.OpenBackup(c.Path)))));
        var range = Kinds.Parse(Prefs.Text("exportRange"), ExportRange.Month);
        return Form.Group(L.T("Backup & Export"), L.T("Automatic backups keep the last %lld days in Dayglim's own folder on this PC. Restoring shows what a backup contains before anything changes. Backups work on Dayglim for Mac too.", AutoBackup.KeepDays),
            Form.Row(L.T("Backup"), Ui.Row(8, Ui.Button(L.T("Back Up Now…"), App.SaveBackup), Ui.Button(L.T("Restore…"), App.ChooseBackup)), L.T("One file with every reminder, habit, history entry and setting.")), Toggle(L.T("Back up automatically every day"), "automaticBackups", App.RunAutomaticBackup),
            Form.Row(last, Ui.Row(4, backups.Count == 0 || App.IsDemo ? null : restore, Ui.IconButton(Symbol.FolderOpen, L.T("Show in File Explorer"), () => { Directory.CreateDirectory(AppState.BackupFolder); Platform.Current.Open(AppState.BackupFolder); })), note),
            Choose(L.T("History to export"), "exportRange", [.. Enum.GetValues<ExportRange>().Select(r => (r, r.Title()))], range),
            Form.Row(L.T("Export as spreadsheet (CSV)"), Ui.Row(8, Ui.Button(L.T("Reminder History…"), () => App.ExportHistory(false)), Ui.Button(L.T("Habit History…"), () => App.ExportHistory(true)))));
    }

    Control Data() => Form.Group(L.T("Data"), null, Form.Row(L.T("Recommended reminders"), Ui.Button(L.T("Add"), App.AddRecommended), L.T("Adds a gentle starter set for water, eyes, movement, lunch, breathing and wind-down.")),
        Form.Row(L.T("Erase all data"), Ui.Button(L.T("Erase…"), () => Window.Confirm(L.T("Erase all Dayglim data?"), L.T("All reminders, habits and history will be permanently deleted. This can't be undone."), L.T("Erase All Data"), App.EraseAll), Ui.Kind.Danger)));

    Control Updates() => StorePackage.IsIn
        ? Form.Group(L.T("Updates"), null, Form.Row(L.T("Version %@", AppState.Version), Ui.Button(L.T("Open Microsoft Store"), () => Platform.Current.Open("ms-windows-store://downloadsandupdates")), L.T("The Microsoft Store keeps Dayglim up to date by itself.")))
        : Form.Group(L.T("Updates"), L.T("Dayglim asks GitHub for its newest version when it opens and every few hours. Nothing about you or your data is sent."), Toggle(L.T("Check for updates automatically"), "automaticUpdateChecks"),
        Ui.Bar(null, Ui.Caption(Prefs.Moment("lastUpdateCheck") is { } checkedAt ? L.T("Version %@. Last checked %@", AppState.Version, $"{Fmt.ShortDate(Cal.Day(checkedAt))}, {Fmt.Time(checkedAt)}") : L.T("Version %@", AppState.Version)), Ui.Button(L.T("Check Now"), App.CheckForUpdates)));

    Control About() => Ui.Card(Ui.Bar(Dayglim.App.Logo(52), Ui.Col(3, Ui.Head("Dayglim", 16), Ui.Caption(L.T("Gentle reminders and habits for water, movement, eye breaks, meals and rest."), wrap: true), Ui.Caption(L.T("No account, no analytics, no tracking.")),
        Ui.Caption(L.T("© 2026 Dayglim. Not a medical device: Dayglim doesn't diagnose or treat any condition."), Ui.Tertiary, wrap: true)), Ui.Button(L.T("Welcome Tour"), () => Window.ShowWelcome()), 16));
}

/// <summary>How long you've been at the PC, or why reminders are on hold.</summary>
public static class Presence
{
    public static Control Line(AppState app)
    {
        if (app.Hold is { } hold) return Ui.Row(6, Ui.Icon(Symbol.PauseCircle, 14, Ui.Orange), Ui.Caption(L.T("Reminders on hold %@", hold.Phrase()), Ui.Orange));
        var minutes = Math.Max(0, (int)(app.Now - (app.ActiveSince ?? app.Now)).TotalMinutes);
        var color = minutes >= 90 ? Ui.Orange : Ui.Secondary;
        var line = Ui.Row(6, Ui.Icon(minutes >= 90 ? Symbol.PersonWalking : Symbol.Desktop, 14, color), Ui.Caption(minutes < 1 ? L.T("At your PC") : L.T("At your PC for %@", Fmt.Duration(minutes)), color));
        line.Background = Brushes.Transparent;
        ToolTip.SetTip(line, minutes >= 90 ? L.T("It's been a while since your last break") : L.T("Time since your last break"));
        return line;
    }
}

public sealed partial class AppState
{
    static readonly FilePickerFileType backupType = new("Dayglim") { Patterns = ["*." + Archive.Extension, "*." + Archive.OldExtension] };

    async void Try(string problem, Func<Task> work)
    {
        try { await work(); }
        catch (Exception error) when (error is IOException or UnauthorizedAccessException or BackupException) { Window?.Confirm(problem, error.Message, L.T("OK"), () => { }, danger: false); }
    }

    async Task<bool> SaveText(string name, string extension, string text)
    {
        if (Window is null) return false;
        using var file = await Window.StorageProvider.SaveFilePickerAsync(new() { SuggestedFileName = name, DefaultExtension = extension, FileTypeChoices = [new(extension == "csv" ? "CSV" : "Dayglim") { Patterns = ["*." + extension] }] });
        if (file is null) return false;
        await using var stream = await file.OpenWriteAsync();
        stream.SetLength(0);
        await stream.WriteAsync(new System.Text.UTF8Encoding(false).GetBytes(text));
        return true;
    }

    public void SaveBackup() => Try(L.T("Couldn't save the backup"), async () => { if (await SaveText($"Dayglim {Cal.Day(Now):yyyy-MM-dd}", Archive.Extension, MakeBackup().Encode())) Say(L.T("Backup saved")); });

    public void ExportHistory(bool habits) => Try(L.T("Couldn't export the history"), async () =>
    {
        var from = Kinds.Parse(Prefs.Text("exportRange"), ExportRange.Month).Start(Now);
        var text = habits ? HistoryCsv.Habits(Store.Entries, Store.Habits, from, Now) : HistoryCsv.Reminders(Store.Logs, from, Now);
        if (await SaveText($"Dayglim {(habits ? L.T("Habits") : L.T("Reminders"))} {Cal.Day(Now):yyyy-MM-dd}", "csv", text)) Say(L.T("History exported"));
    });

    public void ChooseBackup() => Try(L.T("Couldn't restore the backup"), async () =>
    {
        if (Window is null) return;
        var files = await Window.StorageProvider.OpenFilePickerAsync(new() { FileTypeFilter = [backupType] });
        if (files.Count > 0 && files[0].TryGetLocalPath() is { } path) OpenBackup(path);
    });

    /// <summary>Shows what a backup holds and what restoring would do.</summary>
    public void OpenBackup(string path) => Try(L.T("Couldn't restore the backup"), async () =>
    {
        var archive = Archive.Decode(await File.ReadAllTextAsync(path));
        ShowWindow();
        Window!.ShowSheet(new RestoreSheet(this, archive, Path.GetFileName(path)), 520);
    });

    public void Restore(Archive archive, RestoreOptions options) => Try(L.T("Couldn't restore the backup"), () =>
    {
        // Replacing keeps a way back.
        if (options.Replace && !Store.IsEmpty)
        {
            Directory.CreateDirectory(BackupFolder);
            Core.Store.WriteSafely(Path.Combine(BackupFolder, $"Before restore {Now:yyyy-MM-dd HH.mm.ss}.{Archive.Extension}"), MakeBackup().Encode());
        }
        var plan = RestorePlan.Make(archive, Store.Existing(), options);
        Popups.DismissAll();
        Popups.Queue.Clear();
        snoozesWithdrawn = true;
        Store.Restore(plan);
        if (plan.Preferences.Count > 0)
        {
            Prefs.Apply(plan.Preferences);
            // A backup from before reports could be turned off, with answers in it, was from someone who kept one.
            if (!plan.Preferences.ContainsKey("keepReport") && plan.Logs.Count > 0) Prefs.Set("keepReport", true);
            App.ApplyTheme(Prefs.Text("appearance")); }
        Plan();
        Window?.CloseSheet();
        Window?.Rebuild();
        Say(L.T("Backup restored"));
        return Task.CompletedTask;
    });

    /// <summary>What was here before each restore that replaced everything.</summary>
    public static IEnumerable<(string Path, DateTimeOffset Made)> SafetyCopies => !Directory.Exists(BackupFolder) ? [] :
        Directory.EnumerateFiles(BackupFolder, $"Before restore *.{Archive.Extension}").Select(path => (path, (DateTimeOffset)File.GetLastWriteTime(path))).OrderByDescending(c => c.Item2).Take(5);

    public void EraseAll() { Popups.DismissAll(); Popups.Queue.Clear(); Store.EraseAll(); Say(L.T("All data erased")); }
}

public sealed class RestoreSheet : UserControl
{
    RestoreOptions options = new();

    public RestoreSheet(AppState app, Archive archive, string source)
    {
        void Build()
        {
            var existing = app.Store.Existing();
            var plan = RestorePlan.Make(archive, existing, options);
            Control Fact(string label, string value) => Ui.Row(14, Ui.Text(label, 13, color: Ui.Secondary).Sized(100), Ui.Text(value, 13));
            var history = archive.HistoryRange is not { } range ? L.T("None") : L.T("%lld entries, %@", archive.HistoryCount, range.First == range.Last ? Fmt.DayMonth(range.First) : $"{Fmt.DayMonth(range.First)} – {Fmt.DayMonth(range.Last)}");
            Control Mode(string text, bool replace)
            { var button = new RadioButton { Content = Ui.Text(text, 13, wrap: true), IsChecked = options.Replace == replace, GroupName = "mode" }; button.IsCheckedChanged += (_, _) => { if (button.IsChecked == true && options.Replace != replace) { options = options with { Replace = replace }; Build(); } }; return button; }
            Control Option(string text, bool on, bool possible, Func<RestoreOptions, bool, RestoreOptions> change)
            { var box = new CheckBox { Content = Ui.Text(text, 13), IsChecked = on && possible, IsEnabled = possible }; box.IsCheckedChanged += (_, _) => { options = change(options, box.IsChecked == true); Build(); }; return box; }
            var restore = Ui.Button(options.Replace ? L.T("Replace…") : L.T("Restore"), () =>
            {
                if (!options.Replace) app.Restore(archive, options);
                else app.Window!.Confirm(L.T("Replace all Dayglim data with this backup?"), L.T("Your current reminders, habits and history are saved as a backup first, in Settings → Backup & Export → Automatic Backups."), L.T("Replace All Data"), () => app.Restore(archive, options));
            }, Ui.Kind.Primary);
            restore.IsEnabled = !plan.IsEmpty;
            var warn = options.Replace;
            Content = MainWindow.SheetLayout(Ui.Bar(Ui.Tile(Symbol.History, Ui.Hex(0x2F86FF), 38), Ui.Col(1, Ui.Text(L.T("Restore from Backup"), 17, FontWeight.SemiBold), Ui.Caption(source)), null),
                Ui.Col(16, new Border { Background = Ui.Subtle, CornerRadius = new(10), Padding = new(14), Child = Ui.Col(6, Fact(L.T("Made"), $"{Fmt.ShortDate(Cal.Day(archive.Created))}, {Fmt.Time(archive.Created)}{L.T(" · Dayglim %@", archive.AppVersion)}"), Fact(L.T("Reminders"), L.N(archive.Reminders.Count)), Fact(L.T("Habits"), L.N(archive.Habits.Count)), Fact(L.T("History"), history)) },
                    Ui.Col(2, Mode(L.T("Add what's missing. Keeps everything you have now."), false), Mode(L.T("Replace all data with this backup."), true),
                        Option(L.T("Include history (%lld entries)", archive.HistoryCount), options.IncludeHistory, archive.HistoryCount > 0, (o, on) => o with { IncludeHistory = on }), Option(L.T("Include settings"), options.IncludeSettings, archive.Preferences.Count > 0, (o, on) => o with { IncludeSettings = on })),
                    Ui.Bar(Ui.Icon(warn ? Symbol.Warning : Symbol.Info, 18, warn ? Ui.Orange : Ui.Link, true), Ui.Col(4, Ui.Text(plan.Summary(existing), 13, wrap: true), warn && existing.Reminders.Count + existing.Habits.Count > 0 ? Ui.Caption(L.T("Your current data is saved as a backup first, so you can go back."), wrap: true) : null), null, 10)),
                MainWindow.Right(Ui.Button(L.T("Cancel"), () => app.Window!.CloseSheet(), tall: Ui.Tall), restore));
        }
        Build();
    }
}

/// <summary>First launch: what Dayglim does, a starter set, and a look at a popup.</summary>
public sealed class WelcomeSheet : UserControl
{
    int step;
    readonly AppState app;
    readonly HashSet<string> chosen = [.. Core.Template.Recommended.Select(t => t.TitleKey)];
    bool opensAtLogin = true;

    public WelcomeSheet(AppState app) { this.app = app; Build(); }

    void Build()
    {
        var fresh = app.Store.Reminders.Count == 0;
        var steps = fresh ? 3 : 2; // Someone who has reminders doesn't need a starter set.
        var last = step == steps - 1;
        Control page = step == 0 ? Hello() : last ? PopupStep() : Starters();
        var next = Ui.Button(last ? L.T("Start Using Dayglim") : step == 1 && chosen.Count == 0 ? L.T("Start Without Reminders") : L.T("Continue"), () => { if (last) Finish(); else { step++; Build(); } }, Ui.Kind.Primary);
        Content = new Border { Padding = new(32, 28, 32, 22), Child = Ui.Col(26, page, Ui.Bar(step == 0 ? Ui.Button(L.T("Skip"), () => app.Window!.CloseSheet(), Ui.Kind.Quiet, tall: Ui.Tall) : Ui.Button(L.T("Back"), () => { step--; Build(); }, tall: Ui.Tall), Center(Ui.Caption(L.T("Step %lld of %lld", step + 1, steps))), next)) };
    }
    static Control Center(Control control) { control.HorizontalAlignment = HorizontalAlignment.Center; return control; }

    void Finish()
    {
        if (app.Store.Reminders.Count == 0 && chosen.Count > 0) app.Store.Add(Core.Template.Recommended.Where(t => chosen.Contains(t.TitleKey)), app.NewDraft());
        if (!app.IsDemo && opensAtLogin) Platform.Current.OpensAtLogin = true;
        app.Window!.CloseSheet();
    }

    Control Hello()
    {
        static Control Feature(Symbol icon, IBrush tint, string title, string detail) { var i = Ui.Icon(icon, 24, tint); i.VerticalAlignment = VerticalAlignment.Top; return Ui.Bar(i, Ui.Col(2, Ui.Head(title), Ui.Text(detail, 13, color: Ui.Secondary, wrap: true)), null, 14); }
        return Ui.Col(24, Ui.Bar(App.Logo(68), Ui.Col(3, Ui.Text(L.T("Welcome to Dayglim"), 25, FontWeight.Bold), Ui.Text(L.T("Small, regular breaks for a healthier day at your PC."), 14, color: Ui.Secondary, wrap: true)), null, 18),
            Ui.Col(16, Feature(Symbol.Alert, Ui.Fill(0x007AFF), L.T("Reminders that fit your day"), L.T("Water, movement, eye breaks, meals and rest. They hold while you're away or presenting, then catch up gently.")),
                Feature(Symbol.CheckmarkCircle, Ui.Green, L.T("Nothing to tick"), L.T("Reminders come and go by themselves. Habits, streaks and a weekly report are there if you want them.")), Feature(Symbol.LockClosed, Ui.Orange, L.T("Private by design"), L.T("No account and no tracking. Everything stays on this PC, with daily backups."))),
            Ui.Col(7, Ui.Head(L.T("What should Dayglim call you?")), Form.Field(app.Prefs.Text("userName"), L.T("First name (optional)"), text => app.Prefs.Set("userName", text)).Sized(280).AtLeft()));
    }

    Control Starters()
    {
        var list = Ui.Col(0);
        foreach (var template in Core.Template.Recommended)
        {
            var box = new CheckBox { IsChecked = chosen.Contains(template.TitleKey), Content = Ui.Row(12, new Border { Width = 28, Child = Pictures.Icon(Friends.Of(template.Category)) }, Ui.Col(1, Ui.Head(template.Title), Ui.Caption(template.Schedule.Summary()))), Padding = new(10, 6), HorizontalAlignment = HorizontalAlignment.Stretch };
            box.IsCheckedChanged += (_, _) => { if (box.IsChecked == true) chosen.Add(template.TitleKey); else chosen.Remove(template.TitleKey); Build(); };
            list.Children.Add(box);
        }
        return Ui.Col(16, Ui.Col(4, Ui.Text(L.T("Pick your starting reminders"), 22, FontWeight.Bold), Ui.Text(L.T("A gentle set to begin with. You can change the times, or add more, at any time."), 13.5, color: Ui.Secondary, wrap: true)),
            new Border { Background = Ui.Subtle, CornerRadius = new(10), Padding = new(12, 6), Child = list },
            Ui.Row(4, Ui.Button(L.T("Select All"), () => { chosen.UnionWith(Core.Template.Recommended.Select(t => t.TitleKey)); Build(); }, Ui.Kind.Quiet), Ui.Button(L.T("Select None"), () => { chosen.Clear(); Build(); }, Ui.Kind.Quiet)));
    }

    Control PopupStep()
    {
        var login = new CheckBox { Content = Ui.Text(L.T("Open Dayglim when you sign in, so reminders keep coming after a restart"), 13, wrap: true), IsChecked = opensAtLogin };
        login.IsCheckedChanged += (_, _) => opensAtLogin = login.IsChecked == true;
        return Ui.Col(20, Ui.Col(4, Ui.Text(L.T("Reminders come, and leave by themselves"), 22, FontWeight.Bold), Ui.Text(L.T("When one is due, a card comes up in the corner of your screen, over any app, and goes after 5 seconds. You don't have to press anything. If you'd like ticks and streaks, choose “Keep a report” in Settings."), 13.5, color: Ui.Secondary, wrap: true)),
            Ui.Card(Ui.Bar(Pictures.Scene(Friend.Water, 92, 12), Ui.Col(3, Ui.Text(L.T("Drink a glass of water"), 17, FontWeight.SemiBold), Ui.Text(L.T("Point at a card and it waits, with Done and Later."), 13, color: Ui.Secondary, wrap: true)), Ui.Button(L.T("Show Me"), () => app.Preview(), Ui.Kind.Primary), 16), 14),
            Ui.Col(6, login, Ui.Caption(L.T("Dayglim keeps reminding you with its window closed, but not after you quit it. Find it in the tray, next to the clock."), wrap: true)));
    }
}
