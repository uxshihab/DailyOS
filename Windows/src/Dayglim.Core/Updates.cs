using System.Text.Json;
using System.Text.Json.Serialization;

namespace Dayglim.Core;

/// <summary>A dotted version such as "1.2.0" or "v1.10".</summary>
public sealed record AppVersion : IComparable<AppVersion>
{
    readonly int[] parts;
    AppVersion(int[] parts) => this.parts = parts;

    public static AppVersion? Parse(string text)
    {
        var core = new string([.. text.Trim().TrimStart('v', 'V').TakeWhile(c => char.IsAsciiDigit(c) || c == '.')]);
        var numbers = core.Split('.').Select(p => int.TryParse(p, out var n) ? n : -1).ToList();
        if (numbers.Contains(-1)) return null;
        while (numbers.Count > 1 && numbers[^1] == 0) numbers.RemoveAt(numbers.Count - 1);
        return new([.. numbers]);
    }

    public int CompareTo(AppVersion? other)
    {
        if (other is null) return 1;
        for (var i = 0; i < Math.Max(parts.Length, other.parts.Length); i++)
            if (parts.ElementAtOrDefault(i).CompareTo(other.parts.ElementAtOrDefault(i)) is not 0 and var order) return order;
        return 0;
    }

    public bool Equals(AppVersion? other) => CompareTo(other) == 0;
    public override int GetHashCode() => parts.Aggregate(17, (hash, part) => hash * 31 + part);
    public override string ToString() => string.Join(".", parts);
}

public sealed record ReleaseAsset(string Name, [property: JsonPropertyName("browser_download_url")] Uri Url, long Size, string? Digest = null);

/// <summary>The parts of a GitHub release Dayglim uses.</summary>
public sealed record Release([property: JsonPropertyName("tag_name")] string Tag, string? Name, string? Body, [property: JsonPropertyName("html_url")] Uri Page, bool Draft, bool Prerelease, ReleaseAsset[] Assets)
{
    static readonly JsonSerializerOptions options = new() { PropertyNamingPolicy = JsonNamingPolicy.SnakeCaseLower };
    public static Release? Decode(string json) => JsonSerializer.Deserialize<Release>(json, options);
    public AppVersion? Version => AppVersion.Parse(Tag);
    /// <summary>The Windows installer. A release without one is for the Mac only, or still being built.</summary>
    public ReleaseAsset? Installer => Assets.FirstOrDefault(a => a.Name.EndsWith("-Setup.exe", StringComparison.OrdinalIgnoreCase));
}

public static class UpdatePolicy
{
    public const string Repository = "uxshihab/Dayglim";
    /// <summary>What the repository was called before 1.4.0. GitHub still sends that name on.</summary>
    const string OldRepository = "uxshihab/DailyOS";
    public static readonly TimeSpan Interval = TimeSpan.FromHours(6), RemindLater = TimeSpan.FromHours(24);

    public static bool IsNewer(string current, Release release) => !release.Draft && !release.Prerelease && release.Installer is not null
        && release.Version is { } latest && AppVersion.Parse(current) is { } installed && installed.CompareTo(latest) < 0;

    /// <summary>The newest release for Windows. The latest one may be for the Mac alone.</summary>
    public static Release? Newest(IEnumerable<Release> releases, string current) => releases.Where(r => IsNewer(current, r)).MaxBy(r => r.Version);

    public static bool IsCheckDue(DateTimeOffset? last, DateTimeOffset now) => last is not { } check || now - check >= Interval || now < check;
    public static bool ShouldPrompt(string version, string skipped, string remindVersion, DateTimeOffset? remindAt, DateTimeOffset now) =>
        version != skipped && (version != remindVersion || remindAt is not { } at || now >= at);

    /// <summary>Only files attached to one of Dayglim's own releases are downloaded and run.</summary>
    public static bool IsTrusted(Uri url) => url is { Scheme: "https", Host: "github.com", UserInfo: "" }
        && new[] { Repository, OldRepository }.Any(r => url.AbsolutePath.StartsWith($"/{r}/releases/download/", StringComparison.OrdinalIgnoreCase));
}

/// <summary>Release notes as lines, up to the Install section.</summary>
public static class ReleaseNotes
{
    public enum Kind { Heading, Bullet, Text }
    public static List<(Kind Kind, string Text)> Lines(string? markdown)
    {
        List<(Kind, string)> result = [];
        foreach (var line in (markdown ?? "").Split('\n').Select(l => l.Trim()).Where(l => l != ""))
        {
            if (line.StartsWith('#'))
            {
                var title = line.TrimStart('#').Trim();
                if (title.StartsWith("install", StringComparison.OrdinalIgnoreCase)) break;
                result.Add((Kind.Heading, title));
            }
            else if (line.StartsWith("- ") || line.StartsWith("* ")) result.Add((Kind.Bullet, line[2..].Trim().Replace("**", "")));
            else result.Add((Kind.Text, line.Replace("**", "")));
        }
        return result;
    }
}
