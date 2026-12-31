using System.Security.Cryptography;
using Avalonia;
using Avalonia.Controls;
using Avalonia.Layout;
using Avalonia.Media;
using Avalonia.Media.Imaging;
using Avalonia.Platform;
using Avalonia.Threading;
using Dayglim.Core;
using FluentIcons.Common;

namespace Dayglim;

public sealed partial class AppState
{
    static readonly HttpClient http = MakeClient();
    static HttpClient MakeClient()
    {
        var client = new HttpClient { Timeout = TimeSpan.FromSeconds(30) };
        // Requests carry nothing about you or this PC.
        client.DefaultRequestHeaders.UserAgent.ParseAdd("Dayglim");
        client.DefaultRequestHeaders.Accept.ParseAdd("application/vnd.github+json");
        return client;
    }

    public UpdateWindow? UpdateWindow { get; private set; }
    public bool IsCheckingForUpdates { get; private set; }

    async void StartUpdateChecks()
    {
        if (IsDemo || StorePackage.IsIn) return; // The Store brings its own updates.
        await Task.Delay(TimeSpan.FromSeconds(10));
        checksForUpdates = true;
        for (var isLaunch = true; ; isLaunch = false)
        {
            if (isLaunch || UpdatePolicy.IsCheckDue(Prefs.Moment("lastUpdateCheck"), Now)) await LookForUpdate();
            await Task.Delay(TimeSpan.FromMinutes(15));
        }
    }

    bool checksForUpdates;

    /// <summary>The window came forward. In the tray Dayglim runs for days, so a new version could wait for hours.</summary>
    async void LookForUpdateOnOpening()
    {
        if (checksForUpdates && !(Prefs.Moment("lastUpdateCheck") is { } last && Now >= last && Now - last < TimeSpan.FromMinutes(10))) await LookForUpdate();
    }

    async Task LookForUpdate()
    {
        if (!Prefs.Flag("automaticUpdateChecks") || IsCheckingForUpdates) return;
        try
        {
            // Like reminders, the window waits while you're away, presenting or paused.
            if (await FindUpdate() is { } release && Hold is null && !IsPaused && Break is null && UpdateWindow is null
                && UpdatePolicy.ShouldPrompt(release.Tag, Prefs.Text("skippedUpdateVersion"), Prefs.Text("remindUpdateVersion"), Prefs.Moment("remindUpdateUntil"), Now))
                ShowUpdate(release, activate: false);
        }
        catch (Exception error) when (error is HttpRequestException or TaskCanceledException or System.Text.Json.JsonException) { } // Offline: tried again later.
    }

    async Task<Release?> FindUpdate()
    {
        IsCheckingForUpdates = true;
        try
        {
            var json = await http.GetStringAsync($"https://api.github.com/repos/{UpdatePolicy.Repository}/releases?per_page=20");
            Prefs.Set("lastUpdateCheck", Now);
            return UpdatePolicy.Newest(System.Text.Json.JsonDocument.Parse(json).RootElement.EnumerateArray().Select(r => Release.Decode(r.GetRawText())!), Version);
        }
        finally { IsCheckingForUpdates = false; }
    }

    /// <summary>Settings → Check Now: always answers.</summary>
    public async void CheckForUpdates()
    {
        if (IsCheckingForUpdates) return;
        try { if (await FindUpdate() is { } release) ShowUpdate(release, activate: true); else Say(L.T("Dayglim is up to date")); }
        catch (Exception error) when (error is HttpRequestException or TaskCanceledException or System.Text.Json.JsonException) { Say(L.T("Couldn't check for updates")); }
    }

    public void ShowUpdate(Release release, bool activate)
    {
        // However it's closed, the same version isn't shown on its own again for a day.
        Prefs.Set("remindUpdateVersion", release.Tag);
        Prefs.Set("remindUpdateUntil", Now + UpdatePolicy.RemindLater);
        UpdateWindow?.Close();
        UpdateWindow = new UpdateWindow(this, release) { ShowActivated = activate };
        UpdateWindow.Closed += (_, _) => UpdateWindow = null;
        UpdateWindow.Show();
    }

    /// <summary>Downloads the installer, checks it against GitHub's own fingerprint, and returns where it is.</summary>
    public static async Task<string> Download(Release release, Action<double> progress)
    {
        var asset = release.Installer!;
        if (!UpdatePolicy.IsTrusted(asset.Url)) throw new InvalidDataException(L.T("The update isn't hosted where Dayglim publishes its releases, so it wasn't downloaded."));
        using var response = await http.GetAsync(asset.Url, HttpCompletionOption.ResponseHeadersRead);
        response.EnsureSuccessStatusCode();
        var path = Path.Combine(Path.GetTempPath(), $"Dayglim-{release.Version}-Setup.exe");
        long total = 0;
        using (var hash = IncrementalHash.CreateHash(HashAlgorithmName.SHA256))
        {
            await using (var file = File.Create(path))
            await using (var stream = await response.Content.ReadAsStreamAsync())
            {
                var buffer = new byte[81920];
                for (int count; (count = await stream.ReadAsync(buffer)) > 0; total += count, progress(Math.Min(1, (double)total / asset.Size))) { hash.AppendData(buffer, 0, count); await file.WriteAsync(buffer.AsMemory(0, count)); }
            }
            var digest = "sha256:" + Convert.ToHexStringLower(hash.GetHashAndReset());
            if (total != asset.Size || asset.Digest is { } expected && expected != digest) { File.Delete(path); throw new InvalidDataException(L.T("The download didn't finish. Check your connection and try again.")); }
        }
        return path;
    }
}

/// <summary>Tells you about a newer version, downloads it and installs it.</summary>
public sealed class UpdateWindow : Window
{
    readonly AppState app;
    readonly Release release;
    readonly StackPanel actions = new() { Spacing = 8 };
    readonly TextBlock title = Ui.Text(L.T("Update available"), 22, FontWeight.Bold), detail;

    public UpdateWindow(AppState app, Release release)
    {
        (this.app, this.release) = (app, release);
        detail = Ui.Text(L.T("Dayglim %@ is out. You have %@.", release.Tag.TrimStart('v'), AppState.Version), 13, color: Ui.Secondary, wrap: true);
        (Title, Width, SizeToContent, CanResize, WindowStartupLocation, Icon) = (L.T("Dayglim Update"), 420, SizeToContent.Height, false, WindowStartupLocation.CenterScreen, App.WindowIcon);
        (ExtendClientAreaToDecorationsHint, CanMinimize, CanMaximize, Topmost) = (true, false, false, true);
        var notes = Ui.Col(9, [.. ReleaseNotes.Lines(release.Body).Take(14).Select(line => line.Kind switch
        {
            ReleaseNotes.Kind.Heading => (Control)Ui.Head(line.Text, 13),
            ReleaseNotes.Kind.Bullet => Ui.Bar(Top(Ui.Icon(Symbol.Checkmark, 14, Ui.Link)), Ui.Text(line.Text, 13, wrap: true), null, 9),
            _ => Ui.Text(line.Text, 13, wrap: true),
        })]);
        var column = Ui.Col(14, App.Logo(68), title, detail, notes.Children.Count == 0 ? null : new Border { Background = Ui.Subtle, CornerRadius = new(12), Padding = new(16), Child = new ScrollViewer { MaxHeight = 260, Content = notes } }, actions);
        foreach (var child in column.Children.Take(3)) child.HorizontalAlignment = HorizontalAlignment.Center;
        detail.TextAlignment = TextAlignment.Center;
        Content = new Border { Background = Ui.Page, Padding = new(26, 44, 26, 26), Child = column };
        Ask();
    }
    static Control Top(Control control) { control.VerticalAlignment = VerticalAlignment.Top; control.Margin = new(0, 2, 0, 0); return control; }

    void Set(params Control[] controls) { actions.Children.Clear(); actions.Children.AddRange(controls); }

    void Ask() => Set(Ui.Button(L.T("Update Now"), Start, Ui.Kind.Primary, fill: true),
        Ui.Columns(8, [Ui.Button(L.T("Skip This Version"), () => { app.Prefs.Set("skippedUpdateVersion", release.Tag); Close(); }, tall: Ui.Tall, fill: true), Ui.Button(L.T("Remind Me Later"), Close, tall: Ui.Tall, fill: true)]));

    async void Start()
    {
        var bar = new ProgressBar { Minimum = 0, Maximum = 1, Height = 8, CornerRadius = new(4), Foreground = Ui.ChartFill };
        Set(Ui.Text(L.T("Downloading…"), 13), bar);
        try
        {
            var path = await AppState.Download(release, value => Dispatcher.UIThread.Post(() => bar.Value = value));
            // The installer waits for Dayglim to close, replaces it and opens it again.
            Set(Ui.Text(L.T("Updating…"), 13));
            try { System.Diagnostics.Process.Start(new System.Diagnostics.ProcessStartInfo(path, "/S /RESTART") { UseShellExecute = true }); app.Quit(); }
            catch (System.ComponentModel.Win32Exception) { Fail(L.T("Windows didn't start the installer.")); }
        }
        catch (Exception error) when (error is HttpRequestException or IOException or TaskCanceledException or InvalidDataException) { Fail(error is InvalidDataException ? error.Message : L.T("The download didn't finish. Check your connection and try again.")); }
    }

    void Fail(string message) => Set(Ui.Text(message, 13, color: Ui.Orange, wrap: true), Ui.Button(L.T("Try Again"), Start, Ui.Kind.Primary, fill: true), Ui.Button(L.T("Later"), Close, tall: Ui.Tall, fill: true));
}
