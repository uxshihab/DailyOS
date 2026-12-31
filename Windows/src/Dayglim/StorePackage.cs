using System.Runtime.InteropServices;
using System.Runtime.Versioning;

namespace Dayglim;

/// <summary>The copy of Dayglim that comes from the Microsoft Store. Windows keeps such an app in a package:
/// the Store updates it, its data has a folder of its own, and opening at sign-in is asked of Windows.</summary>
public static unsafe partial class StorePackage
{
    static readonly string? family = OperatingSystem.IsWindows() ? Family() : null;
    public static bool IsIn => family is not null;
    /// <summary>Where the package's data belongs. Windows removes it together with the app.</summary>
    public static string? Folder => family is null ? null : Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "Packages", family, "LocalState");
    /// <summary>At sign-in Windows can't pass a word along on every version, so the package holds a second name for the app.</summary>
    public static bool IsAtSignIn => IsIn && Path.GetFileNameWithoutExtension(Environment.ProcessPath) == "DayglimAtSignIn";

    [SupportedOSPlatform("windows")]
    static string? Family()
    {
        uint length = 0;
        if (GetCurrentPackageFamilyName(ref length, null) != 122) return null; // 122: there is a name, and it needs room.
        var name = new char[length];
        fixed (char* start = name) return GetCurrentPackageFamilyName(ref length, start) == 0 ? new string(start) : null;
    }

    // Windows' StartupTask, called directly: its .NET wrapper would add 25 MB to the app.
    static readonly Guid statics = new("ee5b60bd-a148-41a7-b26e-e8b88a1e62f8"), asyncInfo = new("00000036-0000-0000-c000-000000000046");
    enum Startup { Disabled, DisabledByUser, Enabled, DisabledByPolicy, EnabledByPolicy }

    public static bool OpensAtSignIn => Ask(null) is Startup.Enabled or Startup.EnabledByPolicy;
    /// <summary>False when Windows didn't follow, as after turning it off in Task Manager.</summary>
    public static bool OpenAtSignIn(bool on) => (Ask(on) is Startup.Enabled or Startup.EnabledByPolicy) == on;

    /// <summary>On a thread of its own, since Windows answers later and the interface mustn't be in the middle of something else.</summary>
    static Startup Ask(bool? turn) => Task.Run(() => OperatingSystem.IsWindows() ? Call(turn) : Startup.Disabled).GetAwaiter().GetResult();

    [SupportedOSPlatform("windows")]
    static Startup Call(bool? turn)
    {
        nint type = 0, id = 0, factory = 0, wait = 0, task = 0;
        try
        {
            Check(WindowsCreateString("Windows.ApplicationModel.StartupTask", 36, out type));
            Check(WindowsCreateString("DayglimAtSignIn", 15, out id));
            Check(RoGetActivationFactory(type, statics, out factory));
            Check(((delegate* unmanaged<nint, nint, nint*, int>)Slot(factory, 7))(factory, id, &wait)); // GetAsync
            Finish(wait);
            Check(((delegate* unmanaged<nint, nint*, int>)Slot(wait, 8))(wait, &task)); // GetResults
            int state;
            if (turn == true)
            {
                nint asked = 0;
                try
                {
                    Check(((delegate* unmanaged<nint, nint*, int>)Slot(task, 6))(task, &asked)); // RequestEnableAsync
                    Finish(asked);
                    Check(((delegate* unmanaged<nint, int*, int>)Slot(asked, 8))(asked, &state));
                }
                finally { Release(asked); }
                return (Startup)state;
            }
            if (turn == false) Check(((delegate* unmanaged<nint, int>)Slot(task, 7))(task)); // Disable
            Check(((delegate* unmanaged<nint, int*, int>)Slot(task, 8))(task, &state)); // State
            return (Startup)state;
        }
        catch (COMException) { return Startup.Disabled; }
        finally { Release(task); Release(wait); Release(factory); WindowsDeleteString(id); WindowsDeleteString(type); }
    }

    static nint Slot(nint thing, int number) => (*(nint**)thing)[number];
    static void Check(int result) { if (result < 0) throw new COMException("Windows didn't answer about opening at sign-in.", result); }
    static void Release(nint thing) { if (thing != 0) Marshal.Release(thing); }

    static void Finish(nint wait)
    {
        Check(Marshal.QueryInterface(wait, asyncInfo, out var info));
        try
        {
            var status = 0;
            for (var i = 0; i < 500; i++, Thread.Sleep(10)) { Check(((delegate* unmanaged<nint, int*, int>)Slot(info, 7))(info, &status)); if (status != 0) break; }
            if (status != 1) throw new COMException("Windows didn't answer about opening at sign-in.");
        }
        finally { Release(info); }
    }

    [LibraryImport("kernel32.dll")] private static partial int GetCurrentPackageFamilyName(ref uint length, char* name);
    [LibraryImport("combase.dll")] private static partial int RoGetActivationFactory(nint type, in Guid kind, out nint factory);
    [LibraryImport("combase.dll", StringMarshalling = StringMarshalling.Utf16)] private static partial int WindowsCreateString(string text, int length, out nint made);
    [LibraryImport("combase.dll")] private static partial int WindowsDeleteString(nint text);
}
