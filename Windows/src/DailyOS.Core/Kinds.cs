namespace DailyOS.Core;

public enum ReminderCategory { Hydration, EyeCare, PhysicalHealth, Nutrition, Sleep, PersonalCare, Productivity, MentalWellness }
public enum RepeatKind { Once, Daily, Weekdays, Weekends, Custom, Interval }
public enum LogStatus { Completed, Skipped, Snoozed }
public enum ReminderSound { None, System, Glass, Ping, Pop, Purr, Tink, Hero, Submarine, Funk, Bottle, Blow }
public enum AlertAnimation { Gentle, Slide, Bounce, Pulse, None }
public enum HabitColor { Blue, Teal, Green, Mint, Orange, Red, Pink, Purple, Indigo, Yellow }

/// <summary>1 is Sunday and 7 is Saturday.</summary>
public static class Weekdays
{
    public static readonly IReadOnlySet<int> All = new HashSet<int> { 1, 2, 3, 4, 5, 6, 7 };
    public static readonly IReadOnlySet<int> Work = new HashSet<int> { 2, 3, 4, 5, 6 };
    public static readonly IReadOnlySet<int> Weekend = new HashSet<int> { 1, 7 };
}

public static class Kinds
{
    /// <summary>How a value is written in files, as the Mac app does: "eyeCare".</summary>
    public static string Raw<T>(this T value) where T : struct, Enum { var name = value.ToString(); return char.ToLowerInvariant(name[0]) + name[1..]; }

    public static T Parse<T>(string? raw, T fallback) where T : struct, Enum =>
        !string.IsNullOrEmpty(raw) && !char.IsDigit(raw[0]) && Enum.TryParse<T>(raw, true, out var value) ? value : fallback;
    /// <summary>A sound as it was saved. Version 1.3.0 also had water drops, whose place Bottle took.</summary>
    public static ReminderSound Sound(string? raw, ReminderSound fallback) => raw == "drops" ? ReminderSound.Bottle : Parse(raw, fallback);

    public static string Title(this ReminderCategory category) => category switch
    {
        ReminderCategory.Hydration => L.T("Hydration"), ReminderCategory.EyeCare => L.T("Eye Care"),
        ReminderCategory.PhysicalHealth => L.T("Physical Health"), ReminderCategory.Nutrition => L.T("Food & Nutrition"),
        ReminderCategory.Sleep => L.T("Sleep & Rest"), ReminderCategory.PersonalCare => L.T("Personal Care"),
        ReminderCategory.Productivity => L.T("Work & Productivity"), _ => L.T("Mental Wellness"),
    };

    /// <summary>For spreadsheets, whose columns are the same whatever language Dayglim shows.</summary>
    public static string ExportName(this ReminderCategory category) => category switch
    {
        ReminderCategory.Hydration => "Hydration", ReminderCategory.EyeCare => "Eye Care", ReminderCategory.PhysicalHealth => "Physical Health",
        ReminderCategory.Nutrition => "Food & Nutrition", ReminderCategory.Sleep => "Sleep & Rest", ReminderCategory.PersonalCare => "Personal Care",
        ReminderCategory.Productivity => "Work & Productivity", _ => "Mental Wellness",
    };

    public static string Summary(this ReminderCategory category) => category switch
    {
        ReminderCategory.Hydration => L.T("Stay hydrated with regular water breaks throughout the day."),
        ReminderCategory.EyeCare => L.T("Rest your eyes from the screen and reduce digital eye strain."),
        ReminderCategory.PhysicalHealth => L.T("Move, stretch and keep good posture while you work."),
        ReminderCategory.Nutrition => L.T("Keep regular, balanced meals and mindful snacks."),
        ReminderCategory.Sleep => L.T("Wind down on time and protect a consistent sleep schedule."),
        ReminderCategory.PersonalCare => L.T("Medication, vitamins, skincare and everyday self-care."),
        ReminderCategory.Productivity => L.T("Plan, focus and close the day with intention."),
        _ => L.T("Pause, breathe and check in with how you feel."),
    };

    /// <summary>What a popup says when the reminder has no notes.</summary>
    public static string Nudge(this ReminderCategory category) => category switch
    {
        ReminderCategory.Hydration => L.T("Time for a glass of water."), ReminderCategory.EyeCare => L.T("Look at something 20 feet away for 20 seconds."),
        ReminderCategory.PhysicalHealth => L.T("Stand up, stretch and move a little."), ReminderCategory.Nutrition => L.T("Take a moment to eat something nourishing."),
        ReminderCategory.Sleep => L.T("Start winding down for a restful night."), ReminderCategory.PersonalCare => L.T("A small moment of self-care."),
        ReminderCategory.Productivity => L.T("Check in with your priorities."), _ => L.T("Take a slow, deep breath."),
    };

    /// <summary>Reminders that ask you to step away from the screen; time away can satisfy them.</summary>
    public static bool IsBreak(this ReminderCategory category) => category is ReminderCategory.EyeCare or ReminderCategory.PhysicalHealth;

    public static string Title(this RepeatKind kind) => kind switch
    {
        RepeatKind.Once => L.T("Does not repeat"), RepeatKind.Daily => L.T("Every day"), RepeatKind.Weekdays => L.T("Weekdays"),
        RepeatKind.Weekends => L.T("Weekends"), RepeatKind.Custom => L.T("Specific days"), _ => L.T("At an interval"),
    };

    public static string Title(this ReminderSound sound) => sound switch
    { ReminderSound.None => L.T("None"), ReminderSound.System => L.T("System Default"), _ => sound.ToString() };

    public static string Title(this CardStyle style) => style switch { CardStyle.Scene => L.T("Small scene"), CardStyle.Pixel => L.T("All pixel"), _ => L.T("Sitting on top") };

    public static string Title(this AlertAnimation animation) => animation switch
    {
        AlertAnimation.Gentle => L.T("Gentle fade"), AlertAnimation.Slide => L.T("Slide in"), AlertAnimation.Bounce => L.T("Bounce"),
        AlertAnimation.Pulse => L.T("Pulse"), _ => L.T("None"),
    };

    public static string Title(this HabitColor color) => color switch
    {
        HabitColor.Blue => L.T("Blue"), HabitColor.Teal => L.T("Teal"), HabitColor.Green => L.T("Green"), HabitColor.Mint => L.T("Mint"),
        HabitColor.Orange => L.T("Orange"), HabitColor.Red => L.T("Red"), HabitColor.Pink => L.T("Pink"), HabitColor.Purple => L.T("Purple"),
        HabitColor.Indigo => L.T("Indigo"), _ => L.T("Yellow"),
    };
}
