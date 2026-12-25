using Avalonia;
using Avalonia.Controls;
using Avalonia.Controls.ApplicationLifetimes;
using Avalonia.Media;
using Avalonia.Media.Imaging;
using Avalonia.Platform;
using Avalonia.Styling;
using Avalonia.Themes.Fluent;
using DailyOS.Core;

namespace DailyOS;

public sealed class App : Application
{
    TrayIcon? tray;
    public static WindowIcon WindowIcon => new(AssetLoader.Open(new Uri("avares://DailyOS/Assets/DailyOS.ico")));
    public static Control Logo(double size) => new Image { Source = new Bitmap(AssetLoader.Open(new Uri("avares://DailyOS/Assets/DailyOS.png"))), Width = size, Height = size };

    public override void Initialize()
    {
        Styles.Add(new FluentTheme { Palettes = { [ThemeVariant.Light] = new() { Accent = Color.Parse("#1D7D8F") }, [ThemeVariant.Dark] = new() { Accent = Color.Parse("#3DB8CC") } } });
        ApplyFont();
        Styles.Add(new Style(x => x.OfType<ToolTip>()) { Setters = { new Setter(Avalonia.Controls.Primitives.TemplatedControl.CornerRadiusProperty, new CornerRadius(7)) } });
        foreach (var (variant, line, hover) in new[] { (ThemeVariant.Light, "#24000000", "#40000000"), (ThemeVariant.Dark, "#2EFFFFFF", "#50FFFFFF") })
        {
            var colors = new ResourceDictionary();
            foreach (var box in new[] { "TextControlBorderBrush", "ComboBoxBorderBrush", "TimePickerButtonBorderBrush", "CalendarDatePickerBorderBrush", "TimePickerSpacerFill" })
            {
                colors[box] = Brush.Parse(line);
                colors[box + "PointerOver"] = Brush.Parse(hover);
            }
            Resources.ThemeDictionaries[variant] = colors;
        }
        ActualThemeVariantChanged += (_, _) => ThemeChanged();
    }

    public static void ApplyTheme(string choice)
    {
        if (Current is not App app) return;
        app.RequestedThemeVariant = choice switch { "light" => ThemeVariant.Light, "dark" => ThemeVariant.Dark, _ => ThemeVariant.Default };
        app.ThemeChanged();
    }

    /// <summary>One font that's installed, not a list of wishes: with a list, every piece of text looks for each of them.
    /// Letters it lacks still come from others.</summary>
    public static void ApplyFont()
    {
        if (Current is not App app) return;
        var installed = FontManager.Current.SystemFonts.Select(f => f.Name).ToHashSet();
        string[] wanted = L.Language == "bn" ? ["Nirmala UI", "Segoe UI", "Inter"] : ["Segoe UI Variable Text", "Segoe UI", "Inter"];
        app.Resources["ContentControlThemeFontFamily"] = wanted.FirstOrDefault(installed.Contains) is { } name ? new FontFamily(name) : FontManager.Current.DefaultFontFamily;
    }

    void ThemeChanged()
    {
        var dark = ActualThemeVariant == ThemeVariant.Dark;
        if (dark == Ui.Dark) return;
        Ui.Dark = dark;
        AppState.Current?.Window?.Rebuild();
        AppState.Current?.Popups.Window?.Refresh(null);
    }

    public override void OnFrameworkInitializationCompleted()
    {
        if (ApplicationLifetime is IClassicDesktopStyleApplicationLifetime desktop)
        {
            // Closing the window leaves DailyOS in the tray, so reminders keep coming.
            desktop.ShutdownMode = ShutdownMode.OnExplicitShutdown;
            var app = Program.MakeState();
            ApplyTheme(app.Prefs.Text("appearance"));
            app.Start();
            tray = new TrayIcon();
            tray.Clicked += (_, _) => app.TogglePanel();
            app.Changed += () => DrawTray(app);
            DrawTray(app);
            TrayIcon.SetIcons(this, [tray]); // Without this it never reaches Windows.
            desktop.Exit += (_, _) => tray.Dispose();
            if (!Program.StartsMinimized) app.ShowWindow();
            Program.Ready(app);
        }
        base.OnFrameworkInitializationCompleted();
    }

    (int Filled, bool Held, bool Done)? drawn;

    void DrawTray(AppState app)
    {
        if (tray is null) return;
        var status = DayStatus.Of(app.Store.Occurrences(Cal.Day(app.Now)), app.Prefs.QuietHours, app.Now);
        var stopped = app.PauseText is { } pause ? L.T("Reminders paused %@", pause) : app.Hold is { } hold ? L.T("Reminders on hold %@", hold.Phrase()) : app.QuietText;
        var tip = status.Tip(app.Now) + (stopped is null ? "" : "\n" + stopped);
        tray.ToolTipText = tip.Length > 120 ? tip[..120] : tip;
        var look = ((int)(status.Progress * 40), stopped is not null, status.IsAllDone);
        if (look != drawn) { drawn = look; tray.Icon = new(TrayIconFile(status.Progress, stopped is not null, status.IsAllDone)); }
        var menu = new NativeMenu();
        void Add(string text, Action action) { var item = new NativeMenuItem(text); item.Click += (_, _) => action(); menu.Add(item); }
        Add(L.T("Open DailyOS"), () => app.ShowWindow());
        Add(L.T("New Reminder…"), () => { app.ShowWindow(); app.Window?.EditReminder(null, app.NewDraft()); });
        menu.Add(new NativeMenuItemSeparator());
        if (app.IsPaused) Add(L.T("Resume Reminders"), app.Resume);
        else foreach (var option in Enum.GetValues<PauseOption>()) Add($"{L.T("Pause reminders")}: {option.Title()}", () => app.PauseFor(option));
        menu.Add(new NativeMenuItemSeparator());
        Add(L.T("Settings…"), () => app.ShowWindow("settings"));
        Add(L.T("Quit DailyOS"), app.Quit);
        tray.Menu = menu;
    }

    /// <summary>A ring that fills through the day, with a check when all is done and pause bars while nothing pops up.</summary>
    public static MemoryStream TrayImage(double progress, bool held, bool done, int size = 32)
    {
        using var bitmap = new RenderTargetBitmap(new(size, size));
        using (var context = bitmap.CreateDrawingContext())
        using (context.PushTransform(Matrix.CreateScale(size / 32.0, size / 32.0)))
        {
            // The taskbar can be light or dark whatever the app is, so the ring brings its own colour.
            var tint = Ui.Hex(0x2BA6BA);
            Ring.Draw(context, new(1, 1, 30, 30), progress, 5, Ui.Fill(tint, 0.38), Ui.Fill(tint));
            var pen = new Pen(Ui.Fill(tint), 3.4, lineCap: PenLineCap.Round);
            if (done) { context.DrawLine(pen, new(11, 16.5), new(14.8, 20.2)); context.DrawLine(pen, new(14.8, 20.2), new(21.5, 12.2)); }
            else if (held) { context.DrawLine(pen, new(13, 12.5), new(13, 19.5)); context.DrawLine(pen, new(19, 12.5), new(19, 19.5)); }
        }
        var file = new MemoryStream();
        bitmap.Save(file, PngBitmapEncoderOptions.Default);
        file.Position = 0;
        return file;
    }

    /// <summary>The same picture drawn at each size the taskbar uses, from 100% to 300%, in one icon file.</summary>
    public static MemoryStream TrayIconFile(double progress, bool held, bool done)
    {
        int[] sizes = [16, 20, 24, 28, 32, 40, 48];
        var pictures = sizes.Select(size => TrayImage(progress, held, done, size).ToArray()).ToList();
        var file = new MemoryStream();
        var writer = new BinaryWriter(file);
        writer.Write((short)0); writer.Write((short)1); writer.Write((short)sizes.Length);
        var offset = 6 + 16 * sizes.Length;
        for (var i = 0; i < sizes.Length; offset += pictures[i++].Length)
        {
            writer.Write((byte)sizes[i]); writer.Write((byte)sizes[i]); writer.Write((short)0); // no palette
            writer.Write((short)1); writer.Write((short)32); writer.Write(pictures[i].Length); writer.Write(offset);
        }
        foreach (var picture in pictures) writer.Write(picture);
        file.Position = 0;
        return file;
    }
}
