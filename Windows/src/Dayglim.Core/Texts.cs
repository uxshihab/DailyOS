using System.Globalization;
using System.Reflection;
using System.Text;
using System.Text.Json;
using System.Text.RegularExpressions;

namespace Dayglim.Core;

/// <summary>
/// Interface texts. A text's key is its English wording with the Mac catalog's placeholders
/// (%@ and %lld), so `L.T("%lld of %lld done", 3, 8)` finds the same translation on both.
/// </summary>
public static partial class L
{
    static readonly Dictionary<string, string> bangla = [];
    static readonly Dictionary<string, (string One, string Other)> plurals = [];
    public static string Language { get; private set; } = "en";
    public static CultureInfo Culture { get; private set; } = CultureInfo.CurrentCulture;

    static L()
    {
        using var catalog = JsonDocument.Parse(Resource("Localizable.xcstrings"));
        foreach (var entry in catalog.RootElement.GetProperty("strings").EnumerateObject())
        {
            if (!entry.Value.TryGetProperty("localizations", out var languages)) continue;
            if (languages.TryGetProperty("bn", out var bn) && bn.TryGetProperty("stringUnit", out var unit))
                bangla[entry.Name] = unit.GetProperty("value").GetString()!;
            if (languages.TryGetProperty("en", out var en) && en.TryGetProperty("variations", out var variations))
            {
                var plural = variations.GetProperty("plural");
                string Form(string name) => plural.GetProperty(name).GetProperty("stringUnit").GetProperty("value").GetString()!;
                plurals[entry.Name] = (Form("one"), Form("other"));
            }
        }
        // Texts only the Windows app has.
        foreach (var (key, value) in JsonSerializer.Deserialize<Dictionary<string, string>>(Resource("Texts.windows.json"))!) bangla[key] = value;
    }

    static Stream Resource(string name) => Assembly.GetExecutingAssembly().GetManifestResourceStream(name)!;

    /// <summary>"system", "en" or "bn". Bangla brings Bangla numbers and dates.</summary>
    public static void Use(string choice)
    {
        Language = choice == "bn" || choice == "system" && CultureInfo.InstalledUICulture.TwoLetterISOLanguageName == "bn" ? "bn" : "en";
        var system = CultureInfo.InstalledUICulture;
        Culture = Language == "bn" ? CultureInfo.GetCultureInfo("bn-BD")
            : CultureInfo.CurrentCulture.TwoLetterISOLanguageName == "en" ? CultureInfo.CurrentCulture
            : system.TwoLetterISOLanguageName == "en" ? system : CultureInfo.GetCultureInfo("en-US");
    }

    public static bool HasBangla(string key) => bangla.ContainsKey(key);
    /// <summary>A text in the other language, to recognise a template that was added in it.</summary>
    public static string Bangla(string key) => bangla.GetValueOrDefault(key, key);

    public static string T(string key, params object[] values)
    {
        var text = key;
        if (Language == "bn") text = bangla.GetValueOrDefault(key, key);
        else if (plurals.TryGetValue(key, out var forms)) text = values.OfType<int>().FirstOrDefault() == 1 ? forms.One : forms.Other;
        var next = 0;
        return Placeholder().Replace(text, match =>
        {
            if (match.Value == "%%") return "%";
            var index = match.Groups[1].Success ? int.Parse(match.Groups[1].Value) - 1 : next++;
            return index >= values.Length ? "" : values[index] is int number ? N(number) : values[index].ToString() ?? "";
        });
    }

    [GeneratedRegex(@"%%|%(?:(\d+)\$)?(?:lld|@|d)")] private static partial Regex Placeholder();

    /// <summary>A number in the language's own digits.</summary>
    public static string N(int value) => Digits(value.ToString("N0", Culture));
    public static string Digits(string text) => Language == "bn" ? new StringBuilder(text).ReplaceDigits().ToString() : text;

    static StringBuilder ReplaceDigits(this StringBuilder text)
    {
        for (var i = 0; i < text.Length; i++) if (text[i] is >= '0' and <= '9') text[i] = (char)(text[i] - '0' + '০');
        return text;
    }
}

/// <summary>Times, durations and lists as people read them.</summary>
public static class Fmt
{
    public static string Time(DateTimeOffset moment) => L.Digits(Cal.Local(moment).ToString(TimePattern, L.Culture));
    public static string Time(int minuteOfDay) => Time(Cal.At(DateOnly.FromDateTime(DateTime.Today), minuteOfDay));
    // Bangla's own day periods aren't used on the Mac either; AM and PM are what people read.
    static string TimePattern => L.Language == "bn" ? "h:mm" + "' '" + "tt" : L.Culture.DateTimeFormat.ShortTimePattern;
    public static string ShortDate(DateOnly day) => L.Digits(day.ToString("ddd, d MMM", L.Culture));
    public static string LongDate(DateOnly day) => L.Digits(day.ToString("dddd, d MMMM", L.Culture));
    public static string DayMonth(DateOnly day) => L.Digits(day.ToString("d MMM", L.Culture));
    public static string MonthYear(DateOnly day) => L.Digits(day.ToString("MMMM yyyy", L.Culture));
    public static string WeekdayName(int weekday, bool brief = true) =>
        brief ? L.Culture.DateTimeFormat.AbbreviatedDayNames[weekday - 1] : L.Culture.DateTimeFormat.DayNames[weekday - 1];
    public static string WeekdayLetter(int weekday) => L.Culture.DateTimeFormat.ShortestDayNames[weekday - 1];
    public static string Hour(int hour) => Time(hour * 60);
    /// <summary>"8 AM", for the edge of a chart.</summary>
    public static string HourName(int hour) => L.Language != "bn" && L.Culture.DateTimeFormat.ShortTimePattern.Contains('H') ? Hour(hour) : L.Digits(new DateTime(2026, 1, 1, hour % 24, 0, 0).ToString("h' 'tt", L.Culture));
    public static int FirstWeekday => (int)L.Culture.DateTimeFormat.FirstDayOfWeek + 1;

    public static string Interval(int minutes)
    {
        var (hours, rest) = (minutes / 60, minutes % 60);
        if (hours == 0) return L.T("Every %lld min", rest);
        if (rest == 0) return hours == 1 ? L.T("Every hour") : L.T("Every %lld hours", hours);
        return L.T("Every %lld hr %lld min", hours, rest);
    }

    public static string Duration(int minutes)
    {
        if (minutes < 60) return L.T("%lld min", minutes);
        var (hours, rest) = (minutes / 60, minutes % 60);
        return rest == 0 ? L.T("%lld hr", hours) : L.T("%lld hr %lld min", hours, rest);
    }

    public static string WeekdayList(IReadOnlySet<int> days)
    {
        if (days.SetEquals(Core.Weekdays.All)) return L.T("Every day");
        if (days.SetEquals(Core.Weekdays.Work)) return L.T("Weekdays");
        if (days.SetEquals(Core.Weekdays.Weekend)) return L.T("Weekends");
        return string.Join(", ", Cal.OrderedWeekdays(FirstWeekday).Where(days.Contains).Select(d => WeekdayName(d)));
    }

    /// <summary>"in 25 min", "2 hr ago", "now".</summary>
    public static string Relative(DateTimeOffset now, DateTimeOffset date)
    {
        var minutes = (int)Math.Round((date - now).TotalMinutes, MidpointRounding.AwayFromZero);
        if (minutes == 0) return L.T("now");
        var size = Math.Abs(minutes);
        var text = Duration(size >= 180 ? size / 60 * 60 : size);
        return minutes > 0 ? L.T("in %@", text) : L.T("%@ ago", text);
    }

    /// <summary>"21 minutes", or "1 hr 15 min", counted as a clock does.</summary>
    public static string Until(DateTimeOffset now, DateTimeOffset date)
    { var minutes = Math.Max((int)Math.Ceiling((date - now).TotalMinutes), 1); return minutes < 60 ? L.T("%lld minutes", minutes) : Duration(minutes); }

    /// <summary>"in 12 min": counts whole minutes as a clock does, down to "in 1 min".</summary>
    public static string Countdown(DateTimeOffset now, DateTimeOffset date) =>
        L.T("in %@", Duration(Math.Max((int)Math.Ceiling((date - now).TotalMinutes), 1)));

    public static string Percent(double value) => L.N((int)Math.Round(value * 100, MidpointRounding.AwayFromZero)) + "%";
}
