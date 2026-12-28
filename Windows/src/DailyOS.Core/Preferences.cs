using System.Text.Json;

namespace DailyOS.Core;

/// <summary>
/// Settings, by the Mac app's names so a backup carries them across. Kept in their own file;
/// what belongs to this PC alone isn't part of a backup.
/// </summary>
public sealed class Preferences
{
    public static readonly IReadOnlyDictionary<string, object> Defaults = new Dictionary<string, object>
    {
        ["userName"] = "", ["appearance"] = "system", ["showCompletedInToday"] = true, ["showSidebarCounts"] = false, ["notificationsEnabled"] = true,
        // Without a report nothing is counted, and nobody has to press anything.
        ["keepReport"] = false, ["cardSeconds"] = 5,
        ["popupCorner"] = "bottomRight", ["popupSize"] = "regular", ["popupStyle"] = "scene", ["soundsEnabled"] = true, ["defaultSound"] = "glass", ["soundVolume"] = 0.7,
        ["animationsEnabled"] = true, ["defaultAnimation"] = "gentle", ["defaultSnoozeMinutes"] = 10, ["defaultCategory"] = "hydration",
        ["quietHoursEnabled"] = false, ["quietHoursStart"] = 22 * 60, ["quietHoursEnd"] = 7 * 60, ["holdWhenAway"] = true, ["awayMinutes"] = 5,
        ["holdInFullScreen"] = true, ["countAwayAsBreak"] = true, ["breakMinutes"] = 5, ["catchUpStyle"] = "each", ["waitWhileTyping"] = true,
        ["guidedBreaks"] = true, ["eyeBreakSeconds"] = 20, ["movementBreakSeconds"] = 120, ["weeklySummary"] = true, ["weeklySummaryDay"] = 1,
        ["weeklySummaryTime"] = 18 * 60, ["automaticBackups"] = true, ["exportRange"] = "month", ["automaticUpdateChecks"] = true,
    };

    readonly Dictionary<string, JsonElement> values = [];
    readonly string? path;
    public event Action<string>? Changed;

    public Preferences(string? path = null)
    {
        this.path = path;
        if (path is null || !File.Exists(path)) return;
        try { values = JsonSerializer.Deserialize<Dictionary<string, JsonElement>>(File.ReadAllText(path)) ?? []; }
        catch (Exception error) when (error is JsonException or IOException) { } // Settings start from their defaults.
    }

    public bool Has(string key) => values.ContainsKey(key);
    public string Text(string key) => values.TryGetValue(key, out var v) && v.ValueKind == JsonValueKind.String ? v.GetString()! : Defaults.GetValueOrDefault(key) as string ?? "";
    public bool Flag(string key) => values.TryGetValue(key, out var v) && v.ValueKind is JsonValueKind.True or JsonValueKind.False ? values[key].GetBoolean() : Defaults.GetValueOrDefault(key) is true;
    public int Number(string key) => values.TryGetValue(key, out var v) && v.ValueKind == JsonValueKind.Number && v.TryGetDouble(out var n) ? (int)n : Defaults.GetValueOrDefault(key) as int? ?? 0;
    public double Amount(string key) => values.TryGetValue(key, out var v) && v.ValueKind == JsonValueKind.Number && v.TryGetDouble(out var n) ? n : Defaults.GetValueOrDefault(key) as double? ?? 0;
    public DateTimeOffset? Moment(string key) => DateTimeOffset.TryParse(Text(key), System.Globalization.CultureInfo.InvariantCulture, out var date) ? date : null;

    public void Set(string key, object? value)
    {
        if (value is null) values.Remove(key);
        else values[key] = JsonSerializer.SerializeToElement(value is DateTimeOffset date ? date.ToString("O") : value);
        Save();
        Changed?.Invoke(key);
    }

    void Save()
    {
        if (path is null) return;
        try
        {
            Directory.CreateDirectory(Path.GetDirectoryName(path)!);
            Store.WriteSafely(path, JsonSerializer.Serialize(values, new JsonSerializerOptions { WriteIndented = true }));
        }
        catch (Exception error) when (error is IOException or UnauthorizedAccessException) { } // Kept in memory, and saved with the next change.
    }

    public Dictionary<string, JsonElement> Exportable() => Defaults.Keys.ToDictionary(k => k, k => values.TryGetValue(k, out var v) ? v : JsonSerializer.SerializeToElement(Defaults[k]));

    /// <summary>Takes settings from a backup. Unknown ones and values of the wrong kind are ignored.</summary>
    public int Apply(Dictionary<string, JsonElement> backup)
    {
        var applied = 0;
        foreach (var (key, value) in backup)
        {
            if (!Defaults.TryGetValue(key, out var fallback)) continue;
            var fits = fallback switch { bool => value.ValueKind is JsonValueKind.True or JsonValueKind.False, string => value.ValueKind == JsonValueKind.String, _ => value.ValueKind == JsonValueKind.Number };
            if (!fits) continue;
            values[key] = value.Clone();
            applied++;
        }
        Save();
        Changed?.Invoke("");
        return applied;
    }

    public QuietHours QuietHours => new(Flag("quietHoursEnabled"), Number("quietHoursStart"), Number("quietHoursEnd"));
    public WeeklySchedule WeeklySchedule => new(Math.Clamp(Number("weeklySummaryDay"), 1, 7), Math.Clamp(Number("weeklySummaryTime"), 0, 24 * 60 - 1));
    public SmartTimingSettings SmartTiming => new()
    {
        HoldWhenAway = Flag("holdWhenAway"), AwayMinutes = Math.Max(Number("awayMinutes"), 1), HoldInFullScreen = Flag("holdInFullScreen"),
        CountAwayAsBreak = Flag("countAwayAsBreak"), BreakMinutes = Math.Max(Number("breakMinutes"), 1), CatchUp = Kinds.Parse(Text("catchUpStyle"), CatchUpStyle.Each),
    };
}
