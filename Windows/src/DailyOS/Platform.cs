using System.Diagnostics;
using System.Runtime.InteropServices;
using System.Runtime.Versioning;
using Avalonia.Controls;
using DailyOS.Core;
using Microsoft.Win32;

namespace DailyOS;

/// <summary>What DailyOS asks of the system. Windows answers in the app; nothing does in screenshots.</summary>
public class Platform
{
    public static Platform Current { get; set; } = new();
    /// <summary>The PC was locked or unlocked, slept or woke.</summary>
    public event Action? Changed;
    protected void RaiseChanged() => Changed?.Invoke();

    public virtual bool IsLocked => false;
    public virtual bool IsAsleep => false;
    /// <summary>Time since the last key, click or movement.</summary>
    public virtual TimeSpan Idle => TimeSpan.Zero;
    public virtual (int X, int Y) Pointer => (0, 0);
    /// <summary>A full-screen video, game, call or presentation. Working in a full-screen window doesn't count.</summary>
    public virtual bool IsPresenting => false;
    /// <summary>Windows' own "Show animations" setting.</summary>
    public virtual bool ShowsAnimations => true;
    public virtual void Start() { }
    /// <summary>Lets a window float over others without ever taking the keyboard or a place in Alt+Tab.</summary>
    public virtual void KeepInBackground(Window window) { }
    public virtual bool OpensAtLogin { get => false; set { } }
    public virtual bool RegisterHotKey(string? shortcut, Action pressed) => shortcut is null;
    public virtual void PlaySound(byte[] wave) { }
    public virtual void Beep() { }
    public virtual void Open(string target) { }
}

[SupportedOSPlatform("windows")]
public sealed partial class WindowsPlatform : Platform
{
    bool locked, asleep;
    public override bool IsLocked => locked;
    public override bool IsAsleep => asleep;

    public override bool ShowsAnimations => !SystemParametersInfo(0x1042, 0, out var on, 0) || on != 0;

    public override void Start()
    {
        SystemEvents.SessionSwitch += (_, e) =>
        {
            if (e.Reason is SessionSwitchReason.SessionLock or SessionSwitchReason.ConsoleDisconnect or SessionSwitchReason.RemoteDisconnect) locked = true;
            else if (e.Reason is SessionSwitchReason.SessionUnlock or SessionSwitchReason.ConsoleConnect or SessionSwitchReason.RemoteConnect or SessionSwitchReason.SessionLogon) locked = false;
            RaiseChanged();
        };
        SystemEvents.PowerModeChanged += (_, e) =>
        {
            if (e.Mode == PowerModes.Suspend) asleep = true; else if (e.Mode == PowerModes.Resume) asleep = false; else return;
            RaiseChanged();
        };
        SystemEvents.TimeChanged += (_, _) => { TimeZoneInfo.ClearCachedData(); Cal.Zone = TimeZoneInfo.Local; RaiseChanged(); };
    }

    public override TimeSpan Idle
    {
        get
        {
            var info = new LastInput { Size = (uint)Marshal.SizeOf<LastInput>() };
            if (!GetLastInputInfo(ref info)) return TimeSpan.Zero;
            var idle = TimeSpan.FromMilliseconds(unchecked((uint)Environment.TickCount - info.Time));
            // An "asleep" or "locked" whose end was missed mustn't hold reminders for good:
            // nobody can use the PC during sleep, so input since then means it's over.
            if (asleep && idle < TimeSpan.FromSeconds(5)) asleep = false;
            return idle;
        }
    }

    public override (int X, int Y) Pointer => GetCursorPos(out var point) ? (point.X, point.Y) : (0, 0);

    public override bool IsPresenting
    {
        get
        {
            if (SHQueryUserNotificationState(out var state) != 0) return false;
            // 3: a full-screen game, 4: presentation mode. 2 is any full-screen window, which only
            // counts when something keeps the display on, as video, calls and slide shows do.
            return state is 3 or 4 || state == 2 && CallNtPowerInformation(16, 0, 0, out var execution, 4) == 0 && (execution & 2) != 0;
        }
    }

    public override void KeepInBackground(Window window)
    {
        if (window.TryGetPlatformHandle()?.Handle is not { } handle) return;
        const int exStyle = -20;
        const long noActivate = 0x08000000, toolWindow = 0x80;
        SetWindowLongPtr(handle, exStyle, GetWindowLongPtr(handle, exStyle) | (nint)(noActivate | toolWindow));
    }

    const string RunKey = @"Software\Microsoft\Windows\CurrentVersion\Run";
    public override bool OpensAtLogin
    {
        get { using var key = Registry.CurrentUser.OpenSubKey(RunKey); return key?.GetValue("DailyOS") is string; }
        set
        {
            using var key = Registry.CurrentUser.CreateSubKey(RunKey);
            if (value) key.SetValue("DailyOS", $"\"{Environment.ProcessPath}\" --minimized"); else key.DeleteValue("DailyOS", throwOnMissingValue: false);
        }
    }

    // The global shortcut has a small thread of its own, which waits for Windows to report it.
    uint hotKeyThread;
    public override bool RegisterHotKey(string? shortcut, Action pressed)
    {
        if (hotKeyThread != 0) { PostThreadMessage(hotKeyThread, 0x0012, 0, 0); hotKeyThread = 0; }
        if (shortcut is null) return true;
        if (Shortcut.Parse(shortcut) is not { } parsed) return false;
        var result = new TaskCompletionSource<bool>();
        var thread = new Thread(() =>
        {
            hotKeyThread = GetCurrentThreadId();
            var registered = RegisterHotKey(0, 1, parsed.Modifiers | 0x4000, parsed.Key);
            result.SetResult(registered);
            if (!registered) return;
            while (GetMessage(out var message, 0, 0, 0) > 0) if (message.Id == 0x0312) pressed();
            UnregisterHotKey(0, 1);
        }) { IsBackground = true, Name = "DailyOS shortcut" };
        thread.Start();
        return result.Task.Result;
    }

    byte[]? playing; // Windows reads from this while the sound plays.
    public override void PlaySound(byte[] wave) { playing = wave; PlaySound(playing, 0, 0x0004 | 0x0001 | 0x0002); }
    public override void Beep() => MessageBeep(0x40);
    public override void Open(string target) { try { Process.Start(new ProcessStartInfo(target) { UseShellExecute = true }); } catch (Exception error) when (error is System.ComponentModel.Win32Exception or InvalidOperationException) { } }

    [StructLayout(LayoutKind.Sequential)] struct LastInput { public uint Size, Time; }
    [StructLayout(LayoutKind.Sequential)] struct Point { public int X, Y; }
    [StructLayout(LayoutKind.Sequential)] struct Message { public nint Window; public uint Id; public nuint W; public nint L; public uint Time; public Point At; }

    [LibraryImport("user32.dll")] [return: MarshalAs(UnmanagedType.Bool)] private static partial bool GetLastInputInfo(ref LastInput info);
    [LibraryImport("user32.dll")] [return: MarshalAs(UnmanagedType.Bool)] private static partial bool GetCursorPos(out Point point);
    [LibraryImport("user32.dll", EntryPoint = "SystemParametersInfoW")] [return: MarshalAs(UnmanagedType.Bool)] private static partial bool SystemParametersInfo(uint action, uint parameter, out int value, uint update);
    [LibraryImport("shell32.dll")] private static partial int SHQueryUserNotificationState(out int state);
    [LibraryImport("powrprof.dll")] private static partial int CallNtPowerInformation(int level, nint input, uint inputSize, out uint output, uint outputSize);
    [LibraryImport("user32.dll", EntryPoint = "GetWindowLongPtrW")] private static partial nint GetWindowLongPtr(nint window, int index);
    [LibraryImport("user32.dll", EntryPoint = "SetWindowLongPtrW")] private static partial nint SetWindowLongPtr(nint window, int index, nint value);
    [LibraryImport("user32.dll", SetLastError = true)] [return: MarshalAs(UnmanagedType.Bool)] private static partial bool RegisterHotKey(nint window, int id, uint modifiers, uint key);
    [LibraryImport("user32.dll")] [return: MarshalAs(UnmanagedType.Bool)] private static partial bool UnregisterHotKey(nint window, int id);
    [LibraryImport("user32.dll", EntryPoint = "GetMessageW")] private static partial int GetMessage(out Message message, nint window, uint first, uint last);
    [LibraryImport("user32.dll", EntryPoint = "PostThreadMessageW")] [return: MarshalAs(UnmanagedType.Bool)] private static partial bool PostThreadMessage(uint thread, uint message, nuint w, nint l);
    [LibraryImport("kernel32.dll")] private static partial uint GetCurrentThreadId();
    [LibraryImport("winmm.dll", EntryPoint = "PlaySoundW")] [return: MarshalAs(UnmanagedType.Bool)] private static partial bool PlaySound(byte[] sound, nint module, uint flags);
    [LibraryImport("user32.dll")] [return: MarshalAs(UnmanagedType.Bool)] private static partial bool MessageBeep(uint type);
}

/// <summary>A global shortcut, written "Ctrl+Alt+D".</summary>
public sealed record Shortcut(uint Modifiers, uint Key)
{
    public const string Standard = "Ctrl+Alt+D";
    public static Shortcut? Parse(string text)
    {
        uint modifiers = 0, key = 0;
        foreach (var part in text.Split('+'))
            switch (part)
            {
                case "Alt": modifiers |= 1; break;
                case "Ctrl": modifiers |= 2; break;
                case "Shift": modifiers |= 4; break;
                case "Win": modifiers |= 8; break;
                case { Length: 1 } when char.IsAsciiLetterUpper(part[0]) || char.IsAsciiDigit(part[0]): key = part[0]; break;
                case ['F', .. var number] when int.TryParse(number, out var n) && n is >= 1 and <= 24: key = (uint)(0x6F + n); break;
                case "Space": key = 0x20; break;
                default: return null;
            }
        // Shift alone would steal ordinary typing.
        return key != 0 && (modifiers & ~4u) != 0 ? new(modifiers, key) : null;
    }
}

/// <summary>Short chimes made here, each name with a pitch and character of its own, and the water drops, which are a file shared with the Mac.</summary>
public static class Chimes
{
    public static void Play(ReminderSound sound, double volume)
    {
        if (sound == ReminderSound.None) return;
        if (sound == ReminderSound.System) { Platform.Current.Beep(); return; }
        Platform.Current.PlaySound(Make(sound, Math.Clamp(volume, 0, 1)));
    }

    public static byte[] Make(ReminderSound sound, double volume)
    {
        if (sound == ReminderSound.Drops) return Wave([.. drops.Value.Select(s => (short)(s * volume))]);
        // Notes as (start, frequency, how quickly it fades), and how glassy the tone is.
        ((double At, double Hz, double Fade)[] notes, double shine) = sound switch
        {
            ReminderSound.Glass => (new[] { (0.0, 1568.0, 5.0) }, 0.5), ReminderSound.Ping => ([(0, 1175, 7)], 0.2), ReminderSound.Pop => ([(0, 520, 38)], 0.05),
            ReminderSound.Purr => ([(0, 220, 9), (0.09, 220, 9), (0.18, 220, 9)], 0.3), ReminderSound.Tink => ([(0, 2637, 22)], 0.4),
            ReminderSound.Hero => ([(0, 523, 5), (0.11, 659, 5), (0.22, 784, 3.5)], 0.25), ReminderSound.Submarine => ([(0, 330, 2.6)], 0.1),
            ReminderSound.Funk => ([(0, 392, 12), (0.12, 311, 9)], 0.35), ReminderSound.Bottle => ([(0, 294, 6)], 0.6), _ => ([(0, 440, 4), (0.05, 554, 4)], 0.05),
        };
        var samples = new short[(int)(rate * 1.4)];
        for (var i = 0; i < samples.Length; i++)
        {
            double t = (double)i / rate, value = 0;
            foreach (var (at, hz, fade) in notes)
            {
                if (t < at) continue;
                var s = t - at;
                var attack = Math.Min(1, s / 0.004);
                value += attack * Math.Exp(-fade * s) * (Math.Sin(2 * Math.PI * hz * s) + shine * Math.Exp(-fade * s) * Math.Sin(2 * Math.PI * hz * 2.76 * s) + shine * 0.4 * Math.Exp(-2 * fade * s) * Math.Sin(2 * Math.PI * hz * 5.4 * s));
            }
            samples[i] = (short)(Math.Clamp(value * 0.32 * volume, -1, 1) * short.MaxValue);
        }
        return Wave(samples);
    }

    /// <summary>The file has nothing but the usual 44 bytes before its samples.</summary>
    static readonly Lazy<short[]> drops = new(() =>
    {
        using var file = typeof(Chimes).Assembly.GetManifestResourceStream("WaterDrops.wav")!;
        var bytes = new byte[file.Length];
        file.ReadExactly(bytes);
        return MemoryMarshal.Cast<byte, short>(bytes.AsSpan(44)).ToArray();
    });

    const int rate = 44100;

    static byte[] Wave(short[] samples)
    {
        using var file = new MemoryStream();
        using var writer = new BinaryWriter(file);
        writer.Write("RIFF"u8); writer.Write(36 + samples.Length * 2); writer.Write("WAVEfmt "u8); writer.Write(16); writer.Write((short)1); writer.Write((short)1);
        writer.Write(rate); writer.Write(rate * 2); writer.Write((short)2); writer.Write((short)16); writer.Write("data"u8); writer.Write(samples.Length * 2);
        foreach (var sample in samples) writer.Write(sample);
        return file.ToArray();
    }
}
