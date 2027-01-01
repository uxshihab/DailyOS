using Avalonia;
using Avalonia.Threading;
using Dayglim.Core;

namespace Dayglim;

public static class Program
{
    static string[] arguments = [];
    public static bool StartsMinimized => arguments.Contains("--minimized") || IsCheck || StorePackage.IsAtSignIn;
    static bool IsCheck => arguments is ["--check" or "--check-store", _];
    /// <summary>A check has data of its own.</summary>
    public static string DataFolder => folder.Value;
    static readonly Lazy<string> folder = new(() => IsCheck ? Path.Combine(Path.GetTempPath(), "Dayglim-check")
        : StorePackage.Folder is { } own ? Store.FolderForStore(own, Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData))
        : Store.FolderIn(Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData)));
    static EventWaitHandle? wake, quit;

    [STAThread]
    public static int Main(string[] args)
    {
        arguments = args;
        if (args is ["--shots", var folder, .. var only]) return Shots.Run(folder, only);
        if (args is ["--check-files", var file]) return Checks.Files(file);

        // Opening Dayglim again brings forward the one that's running.
        using var single = new Mutex(true, "Dayglim.Running", out var isFirst);
        wake = new EventWaitHandle(false, EventResetMode.AutoReset, OperatingSystem.IsWindows() ? "Dayglim.Show" : null);
        quit = new EventWaitHandle(false, EventResetMode.AutoReset, OperatingSystem.IsWindows() ? "Dayglim.Quit" : null);
        if (!isFirst) { (args is ["--quit"] ? quit : wake).Set(); return 0; }
        if (args is ["--quit"]) return 0;
        if (OperatingSystem.IsWindows()) Platform.Current = new WindowsPlatform();
        AppDomain.CurrentDomain.UnhandledException += (_, e) => Log(e.ExceptionObject);
        try { return Configure().UsePlatformDetect().StartWithClassicDesktopLifetime(args); }
        catch (Exception error) { Log(error); throw; }
    }

    public static AppBuilder Configure() => AppBuilder.Configure<App>();

    public static AppState MakeState()
    {
        // The file keeps the name it had when the app was called DailyOS, so it's found whichever version made it.
        return new(new Store(Path.Combine(DataFolder, "dailyos.json")), new Preferences(Path.Combine(DataFolder, "settings.json")), isDemo: false);
    }

    public static void Ready(AppState app)
    {
        ThreadPool.RegisterWaitForSingleObject(wake!, (_, _) => Dispatcher.UIThread.Post(() => app.ShowWindow()), null, Timeout.Infinite, executeOnlyOnce: false);
        ThreadPool.RegisterWaitForSingleObject(quit!, (_, _) => Dispatcher.UIThread.Post(app.Quit), null, Timeout.Infinite, executeOnlyOnce: true);
        // One button that goes wrong mustn't end Dayglim, or reminders stop coming. It's written down and
        // you're told. Something that keeps failing does end it, rather than loop.
        var problems = new Queue<DateTime>();
        Dispatcher.UIThread.UnhandledException += (_, e) =>
        {
            Log(e.Exception);
            problems.Enqueue(DateTime.Now);
            while (problems.Peek() < DateTime.Now.AddSeconds(-30)) problems.Dequeue();
            if (problems.Count > 8) return;
            e.Handled = true;
            app.Say(L.T("Something went wrong, but Dayglim is still running. Try again."));
        };
        if (arguments is ["--check", var report]) Checks.Run(app, report);
        if (arguments is ["--check-store", var storeReport]) Checks.RunStore(app, storeReport);
    }

    /// <summary>Keeps the last problem in Dayglim's folder. Nothing is sent anywhere.</summary>
    static void Log(object problem)
    {
        try { Directory.CreateDirectory(DataFolder); File.WriteAllText(Path.Combine(DataFolder, "last-problem.txt"), $"Dayglim {AppState.Version}, {DateTimeOffset.Now:O}\n{problem}"); }
        catch (Exception error) when (error is IOException or UnauthorizedAccessException) { }
    }
}
