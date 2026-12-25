using System.Text.RegularExpressions;
using DailyOS.Core;
using Xunit;

namespace DailyOS.Tests;

public abstract class InUtc
{
    protected InUtc() { Cal.Zone = TimeZoneInfo.Utc; L.Use("en"); }
    protected static readonly DateTimeOffset Now = At(21, 12);
    protected static DateTimeOffset At(int day, int hour, int minute = 0) => new(2026, 12, day, hour, minute, 0, TimeSpan.Zero);
    protected static Reminder Make(Schedule schedule, ReminderCategory category = ReminderCategory.Hydration, string title = "Test") => new() { Title = title, Category = category.Raw(), Schedule = schedule };
    protected static Schedule Daily(int hour, int minute = 0) => new() { StartDate = new(2026, 12, 1), MinuteOfDay = hour * 60 + minute };
    protected static Schedule Every(int minutes, int from, int until) => new() { Kind = RepeatKind.Interval, StartDate = new(2026, 12, 1), IntervalMinutes = minutes, WindowStart = from * 60, WindowEnd = until * 60 };
}

public class ScheduleTests : InUtc
{
    [Fact] public void EveryKindFiresOnItsDays()
    {
        DateOnly monday = new(2026, 12, 21), saturday = new(2026, 12, 26);
        Assert.Equal([At(21, 9)], Daily(9).On(monday));
        Assert.Empty((Daily(9) with { Kind = RepeatKind.Weekdays }).On(saturday));
        Assert.Single((Daily(9) with { Kind = RepeatKind.Weekends }).On(saturday));
        Assert.Single((Daily(9) with { Kind = RepeatKind.Once, StartDate = monday }).On(monday));
        Assert.Empty((Daily(9) with { Kind = RepeatKind.Once, StartDate = monday }).On(saturday));
        Assert.Empty(Daily(9).On(new(2026, 11, 30)));
        Assert.Equal([540, 630, 720], Every(90, 9, 12).MinutesOfDay);
        Assert.Equal(10, Every(60, 9, 18).OccurrencesPerDay);
    }

    [Fact] public void SurvivesDaylightSaving()
    {
        Cal.Zone = TimeZoneInfo.FindSystemTimeZoneById("America/New_York");
        // 2:30 doesn't exist on 8 March 2026, so it moves on by an hour.
        Assert.Equal(new DateTimeOffset(2026, 3, 8, 3, 30, 0, TimeSpan.FromHours(-4)), Cal.At(new(2026, 3, 8), 150));
        Assert.Equal(23, (Cal.End(new(2026, 3, 8)) - Cal.Start(new(2026, 3, 8))).TotalHours);
    }

    [Fact] public void PlansTheSoonestAndLeavesOutQuietAndHandled()
    {
        var daily = Make(Daily(9));
        var plan = Planner.Plan([daily], new HashSet<string>(), QuietHours.Disabled, Now);
        Assert.Equal(7, plan.Count);
        Assert.Equal(At(22, 9), plan[0].Date);
        Assert.Equal(6, Planner.Plan([daily], new HashSet<string> { OccurrenceKey.Make(daily.Uuid, At(22, 9)) }, QuietHours.Disabled, Now).Count);
        Assert.Empty(Planner.Plan([daily], new HashSet<string>(), new(true, 8 * 60, 10 * 60), Now));
        Assert.Equal(Planner.Limit, Planner.Plan([Make(Every(30, 0, 23))], new HashSet<string>(), QuietHours.Disabled, Now).Count);
    }

    [Fact] public void QuietHoursCrossMidnightAndSayWhenTheyEnd()
    {
        var night = new QuietHours(true, 22 * 60, 7 * 60);
        Assert.Equal(At(22, 7), night.EndAfter(At(21, 23)));
        Assert.Equal(At(21, 7), night.EndAfter(At(21, 6, 59)));
        Assert.Null(night.EndAfter(Now));
        Assert.Equal(QuietHours.Coverage.All, night.Of(Daily(23)));
        Assert.Equal(QuietHours.Coverage.Some, night.Of(Every(60, 6, 9)));
        Assert.Equal(QuietHours.Coverage.None, QuietHours.Disabled.Of(Daily(23)));
    }

    [Fact] public void DraftsValidate()
    {
        var draft = new ReminderDraft { Title = " ", Schedule = Every(15, 0, 23) };
        Assert.Contains("Give your reminder a title.", draft.TitleIssues());
        Assert.Contains("That's more than 48 alerts a day. Increase the interval or shorten the window.", draft.ScheduleIssues(Now));
        draft.Schedule = Every(60, 12, 9);
        Assert.Contains("The end time must be after the start time.", draft.ScheduleIssues(Now));
        draft.Schedule = Daily(9) with { Kind = RepeatKind.Once, StartDate = new(2026, 12, 21) };
        Assert.Contains("This date and time has already passed.", draft.ScheduleIssues(Now));
        Assert.Empty(draft.ScheduleIssues(Now, checkPast: false));
        Assert.Equal(3, new HabitDraft { TargetCount = 0, Days = [] }.Issues().Count());
    }
}

public class PopupTests : InUtc
{
    static readonly Guid water = Guid.NewGuid(), walk = Guid.NewGuid();
    static PopupItem Planned(Guid id, int minute) => new(PopupItem.PlannedId(id, At(21, 12, minute)), id, At(21, 12, minute), At(21, 12, minute));

    [Fact] public void TakesWhatIsDueOnceAndOnlyTheLatestOfEach()
    {
        var queue = new PopupQueue();
        queue.ReplacePlanned([Planned(water, 0), Planned(water, 20), Planned(walk, 30), Planned(water, 40), Planned(walk, 59)], At(21, 11));
        Assert.Empty(queue.TakeDue(At(21, 11, 59)));
        Assert.Equal([walk, water], queue.TakeDue(At(21, 12, 45)).Select(i => i.Reminder!.Value));
        Assert.Equal(At(21, 12, 59), queue.NextFire);
        Assert.Empty(queue.TakeDue(At(21, 12, 45)));
    }

    [Fact] public void ANewPlanKeepsSnoozesAndWhatIsAlreadyDue()
    {
        var queue = new PopupQueue();
        queue.Add(new(PopupItem.SnoozeId(water, Now), water, Now, At(21, 12, 10)));
        queue.ReplacePlanned([Planned(walk, 5), Planned(water, 50)], Now);
        queue.ReplacePlanned([Planned(water, 55)], At(21, 12, 6));
        Assert.Equal([5, 10, 55], queue.Pending.Select(i => i.FireDate.Minute).Order());
        queue.Remove(water, Now);
        queue.RemoveUpcoming(At(21, 12, 6));
        Assert.Equal(walk, Assert.Single(queue.Pending).Reminder);
    }

    [Fact] public void AReminderHasOneCard()
    {
        List<PopupCard> cards = [];
        Assert.True(PopupCard.Present(cards, new() { Reminder = water, Occurrence = Now }));
        Assert.False(PopupCard.Present(cards, new() { Reminder = water, Occurrence = Now }));
        Assert.True(PopupCard.Present(cards, new() { Reminder = water, Occurrence = Now.AddMinutes(5) }));
        Assert.True(PopupCard.Present(cards, new() { IsPreview = true }));
        Assert.Equal(2, cards.Count);
    }

    [Fact] public void WaitsWhileTypingButNotForever()
    {
        Assert.True(TypingPause.ShouldWait(TimeSpan.FromSeconds(1), TimeSpan.FromSeconds(10)));
        Assert.False(TypingPause.ShouldWait(TimeSpan.FromSeconds(1), TimeSpan.FromSeconds(60)));
        Assert.False(TypingPause.ShouldWait(TimeSpan.FromSeconds(4), TimeSpan.Zero));
    }

    [Fact] public void OnlyDueRemindersCanBeAnsweredAndTheTipCountsDown()
    {
        var early = new Occurrence(Make(Daily(13)), At(21, 13), null);
        Assert.False(early.CanAct(Now));
        Assert.True(early.CanAct(At(21, 13)));
        var missed = new Occurrence(Make(Daily(9)), At(21, 9), null);
        var status = DayStatus.Of([early, missed], QuietHours.Disabled, Now);
        Assert.Equal("DailyOS, 0 of 2 done, next one in 1 hr", status.Tip(Now));
        Assert.Equal("DailyOS, 0 of 2 done", DayStatus.Of([early, missed], new(true, 12 * 60, 14 * 60), Now).Tip(Now));
        Assert.Equal("in 12 min", Fmt.Countdown(Now.AddSeconds(59), At(21, 12, 12).AddSeconds(0)));
        Assert.Equal("in 1 min", Fmt.Countdown(At(21, 12, 11).AddSeconds(59), At(21, 12, 12)));
    }

    [Fact] public void GuidesOnlyBreaksThatNeedOne()
    {
        Assert.Equal(BreakKind.Eyes, BreakGuide.For(ReminderCategory.EyeCare, ""));
        Assert.Null(BreakGuide.For(ReminderCategory.PhysicalHealth, "Take a short walk"));
        Assert.Null(BreakGuide.For(ReminderCategory.PhysicalHealth, "একটু হাঁটুন"));
        Assert.Equal(BreakKind.Breathing, BreakGuide.For(ReminderCategory.MentalWellness, "Mindful breathing"));
        Assert.Equal("1:05", BreakGuide.Remaining(55, 120));
        Assert.Equal("1", BreakGuide.Remaining(19.9, 20));
        Assert.Equal(1, BreakGuide.Breath(4), 3);
    }
}

public class SmartTimingTests : InUtc
{
    static readonly SmartTimingSettings settings = new();
    static PresenceSample Sample(int minute, double idle = 0, bool locked = false, bool full = false, int second = 0) => new(At(21, 9, minute).AddSeconds(second), TimeSpan.FromMinutes(idle), locked, false, full);

    [Fact] public void AwayHoldsAndComingBackEndsABreak()
    {
        var tracker = new PresenceTracker();
        tracker.Update(Sample(0), settings);
        Assert.False(tracker.Update(Sample(10, 4), settings).Hold);
        Assert.True(tracker.Update(Sample(11, 5), settings).Hold);
        Assert.Equal(HoldReason.Away, tracker.Reason);
        var back = tracker.Update(Sample(30), settings);
        Assert.Equal(new Period(At(21, 9, 6), At(21, 9, 30)), back.EndedBreak);
        Assert.Equal(new Hold(HoldReason.Away, At(21, 9, 11), At(21, 9, 30)), back.EndedHold);
        Assert.Equal(At(21, 9, 30), tracker.ActiveSince);
    }

    [Fact] public void FullScreenHasToLast()
    {
        var tracker = new PresenceTracker();
        tracker.Update(Sample(0, full: true), settings);
        Assert.False(tracker.Update(Sample(0, full: true, second: 15), settings).Hold);
        Assert.True(tracker.Update(Sample(0, full: true, second: 25), settings).Hold);
        Assert.Equal(HoldReason.FullScreen, tracker.Reason);
    }

    [Fact] public void BreaksDuringTimeAwayAreDoneAndTheRestCaughtUp()
    {
        var eyes = Make(Every(20, 9, 12), ReminderCategory.EyeCare, "Eyes");
        var water = Make(Every(60, 9, 12), title: "Water");
        List<Occurrence> all = [.. new[] { eyes, water }.SelectMany(r => r.Schedule.On(new(2026, 12, 21)).Select(d => new Occurrence(r, d, null)))];
        var plan = CatchUp.Plan(all, new(HoldReason.Locked, At(21, 9, 10), At(21, 10, 50)), new(At(21, 9, 10), At(21, 10, 50)), settings);
        Assert.Equal([At(21, 9, 20), At(21, 9, 40), At(21, 10), At(21, 10, 20), At(21, 10, 40), At(21, 11)], plan.AutoComplete.Select(o => o.Date));
        Assert.Equal("Water", Assert.Single(plan.Missed).Reminder.Title);
        Assert.Empty(CatchUp.Plan(all, new(HoldReason.Locked, At(21, 9, 10), At(21, 10, 50)), null, settings with { CatchUp = CatchUpStyle.Quiet }).Missed);
        Assert.Equal("A, B and 2 more", CatchUp.Summary(["A", "B", "C", "D"], HoldReason.Away).Body);
    }

    [Fact] public void AHoldThatCutsACatchUpShortCoversItToo()
    {
        var pending = new PendingCatchUp(At(21, 9, 10), At(21, 9, 41));
        Assert.Equal(At(21, 9, 10), pending.Extend(new(HoldReason.Away, At(21, 9, 40), At(21, 10))).Start);
        Assert.Equal(At(21, 9, 50), pending.Extend(new(HoldReason.Away, At(21, 9, 50), At(21, 10))).Start);
    }
}

public class ProgressTests : InUtc
{
    [Fact] public void StreaksIgnoreAnUnfinishedToday()
    {
        var habit = new Habit { CreatedAt = At(14, 0), TargetCount = 2 };
        var today = new DateOnly(2026, 12, 21);
        var counts = new Dictionary<DateOnly, int> { [today] = 1, [today.AddDays(-1)] = 2, [today.AddDays(-2)] = 3, [today.AddDays(-4)] = 2, [today.AddDays(-5)] = 2, [today.AddDays(-6)] = 2 };
        var progress = new HabitProgress(habit, counts);
        Assert.Equal(2, progress.CurrentStreak(today));
        Assert.Equal(3, progress.LongestStreak(today));
        Assert.Equal(0.5, progress.Ratio(today));
        Assert.Equal(5 / 8.0, progress.CompletionRate(8, today));
    }

    [Fact] public void InsightsCountOnlyThePast()
    {
        var water = Make(Every(60, 9, 18), title: "Water");
        List<ReminderLog> logs = [.. new[] { 9, 10 }.Select(h => new ReminderLog { ReminderUuid = water.Uuid, Occurrence = At(21, h), Outcome = LogStatus.Completed }), new() { ReminderUuid = water.Uuid, Occurrence = At(21, 11), Outcome = LogStatus.Skipped }];
        var insights = new Insights([water], logs);
        Assert.Equal(new Outcomes(2, 1, 1), insights.Outcomes(1, Now));
        Assert.Equal(0.2, insights.Summary(new(2026, 12, 21)).Rate, 3);
        Assert.Equal(1, insights.MissedCounts(1, Now)["Water"]);
        Assert.Equal(10, Assert.Single(insights.Categories(1, new(2026, 12, 21))).Scheduled);
        Assert.Equal(8, insights.Weekly(8, new(2026, 12, 21), 1).Count);
    }

    [Fact] public void TheWeekIsSummedUp()
    {
        var store = new Store();
        store.AddSamples(Now);
        var week = WeeklySummary.Make(store.Reminders, store.Logs, store.Habits.Select(h => (h.Name, store.Progress(h).CurrentStreak(new(2026, 12, 21)))), Now);
        Assert.Equal(7, week.Days.Count);
        Assert.InRange(week.Rate, 0.6, 0.9);
        Assert.NotNull(week.Comparison);
        Assert.Matches(@"^\d+ of \d+ reminders done$", week.DoneText);
    }

    [Fact] public void TheWeeklySummaryAvoidsQuietHours()
    {
        var sunday = new WeeklySchedule();
        Assert.Equal(At(27, 18), sunday.NextFire(Now, At(20, 18, 1), QuietHours.Disabled));
        Assert.Equal(Now, sunday.NextFire(Now, At(13, 18), QuietHours.Disabled)); // Missed yesterday's.
        Assert.Equal(At(28, 7), sunday.NextFire(Now, At(20, 18, 1), new(true, 17 * 60, 7 * 60)));
    }
}

public class FileTests : InUtc
{
    [Fact] public void ASaveThatFailsIsReportedAndTriedAgain()
    {
        var folder = Directory.CreateTempSubdirectory("dailyos").FullName;
        var path = Path.Combine(folder, "dailyos.json");
        var store = new Store(path);
        Directory.CreateDirectory(path); // Something in the way.
        var changes = 0;
        store.Changed += () => changes++;
        store.Save(new ReminderDraft { Title = "Water" }, null);
        Assert.NotNull(store.Problem);
        Assert.Equal(1, changes);
        Directory.Delete(path);
        store.Save(new ReminderDraft { Title = "Walk" }, null);
        Assert.Null(store.Problem);
        Assert.Equal(["Water", "Walk"], new Store(path).Reminders.Select(r => r.Title));
        Directory.Delete(folder, recursive: true);
    }

    readonly string folder = Directory.CreateTempSubdirectory("dailyos").FullName;

    [Fact] public void DataComesBackAsItWas()
    {
        var path = Path.Combine(folder, "data", "dailyos.json");
        var store = new Store(path);
        store.AddSamples(Now);
        var again = new Store(path);
        Assert.Null(again.Problem);
        Assert.Equal((store.Reminders.Count, store.Logs.Count, store.Habits.Count, store.Entries.Count), (again.Reminders.Count, again.Logs.Count, again.Habits.Count, again.Entries.Count));
        Assert.Equal(store.Reminders[3].Schedule, again.Reminders[3].Schedule);
        Assert.Empty(Directory.GetFiles(Path.GetDirectoryName(path)!, "*.new"));
    }

    [Fact] public void ADamagedFileIsKeptNotOverwritten()
    {
        var path = Path.Combine(folder, "dailyos.json");
        File.WriteAllText(path, "{\"format\": \"DailyOS Backup\", \"version\": 1, \"reminders\": [");
        var store = new Store(path);
        Assert.NotNull(store.Problem);
        store.Save(new ReminderDraft { Title = "New" }, null);
        Assert.StartsWith("{\"format\"", File.ReadAllText(Assert.Single(Directory.GetFiles(folder, "*.damaged"))));
    }

    [Fact] public void BackupProblemsAreToldApart()
    {
        BackupProblem Problem(string text) => Assert.Throws<BackupException>(() => Archive.Decode(text)).Problem;
        Assert.Equal(BackupProblem.NotABackup, Problem("hello"));
        Assert.Equal(BackupProblem.NotABackup, Problem("[]"));
        Assert.Equal(BackupProblem.NewerVersion, Problem("{\"format\":\"DailyOS Backup\",\"version\":2}"));
        Assert.Equal(BackupProblem.Damaged, Problem("{\"format\":\"DailyOS Backup\",\"version\":1,\"created\":7}"));
    }

    [Fact] public void MergingKeepsWhatIsHereAndTwiceAddsNothing()
    {
        var from = new Store(); from.AddSamples(Now);
        var archive = Archive.Decode(from.MakeArchive(new Preferences().Exportable(), "1").Encode());
        var here = new Store(); here.Save(new ReminderDraft { Title = "Mine" }, null);
        var plan = RestorePlan.Make(archive, here.Existing(), new());
        Assert.StartsWith("Adds 13 reminders, 5 habits and ", plan.Summary(here.Existing()));
        here.Restore(plan);
        Assert.Equal(14, here.Reminders.Count);
        var again = RestorePlan.Make(archive, here.Existing(), new());
        Assert.True(again.IsEmpty);
        Assert.Equal("Nothing to add: this PC already has everything in the backup.", again.Summary(here.Existing()));
        Assert.StartsWith("Replaces your 14 reminders and 5 habits and their history with 13 reminders", RestorePlan.Make(archive, here.Existing(), new(Replace: true)).Summary(here.Existing()));
    }

    [Fact] public void AutomaticBackupsKeepTwoWeeks()
    {
        var store = new Store(); store.AddSamples(Now);
        for (var i = 0; i < 20; i++) Assert.True(AutoBackup.RunIfDue(folder, store.MakeArchive([], "1"), new DateOnly(2026, 12, 1).AddDays(i)));
        Assert.False(AutoBackup.RunIfDue(folder, store.MakeArchive([], "1"), new(2026, 12, 20)));
        var kept = AutoBackup.List(folder);
        Assert.Equal((AutoBackup.KeepDays, new DateOnly(2026, 12, 20)), (kept.Count, kept[0].Day));
    }

    [Fact] public void SpreadsheetsAreSafeAndSorted()
    {
        Assert.Equal("\"a, \"\"b\"\"\"", HistoryCsv.Escape("a, \"b\""));
        Assert.Equal("'=1+1", HistoryCsv.Escape("=1+1"));
        var csv = HistoryCsv.Reminders([new() { Title = "Water", Occurrence = At(21, 9), LoggedAt = At(21, 9, 5), Outcome = LogStatus.Completed }], null, Now);
        Assert.Equal("\uFEFFDate,Time,Reminder,Category,Status,Snoozed Until,Logged At\n2026-12-21,09:00,Water,Hydration,Done,,2026-12-21 09:05\n", csv);
    }

    [Fact] public void SettingsKeepTheirKinds()
    {
        var path = Path.Combine(folder, "settings.json");
        var settings = new Preferences(path);
        Assert.Equal((5, true, 0.7, "glass"), (settings.Number("awayMinutes"), settings.Flag("holdWhenAway"), settings.Amount("soundVolume"), settings.Text("defaultSound")));
        settings.Set("awayMinutes", 10); settings.Set("holdWhenAway", false); settings.Set("pausedUntil", Now);
        var again = new Preferences(path);
        Assert.Equal((10, false, Now), (again.Number("awayMinutes"), again.Flag("holdWhenAway"), again.Moment("pausedUntil")));
        Assert.False(again.Exportable().ContainsKey("pausedUntil"));
        var backup = System.Text.Json.JsonDocument.Parse("""{"awayMinutes": "ten", "soundVolume": 1, "showInDock": true, "userName": "A"}""").RootElement.EnumerateObject().ToDictionary(p => p.Name, p => p.Value);
        Assert.Equal(2, again.Apply(backup));
        Assert.Equal((10, 1.0, "A"), (again.Number("awayMinutes"), again.Amount("soundVolume"), again.Text("userName")));
    }
}

public class UpdateTests : InUtc
{
    static Release Make(string tag, bool installer = true, bool prerelease = false) => Release.Decode($$"""
        {"tag_name": "{{tag}}", "name": "x", "body": "## What's new\r\n- **Fast**\n\n## Install\n1. Run", "html_url": "https://github.com/uxshihab/DailyOS/releases/tag/{{tag}}", "draft": false, "prerelease": {{(prerelease ? "true" : "false")}},
         "assets": [{"name": "DailyOS.dmg", "size": 1, "browser_download_url": "https://github.com/a"}{{(installer ? ", {\"name\": \"DailyOS-Setup.exe\", \"size\": 9, \"digest\": \"sha256:ab\", \"browser_download_url\": \"https://github.com/uxshihab/DailyOS/releases/download/v1/DailyOS-Setup.exe\"}" : "")}}]}
        """)!;

    [Fact] public void OffersTheNewestReleaseForWindows()
    {
        Assert.Equal("v1.10.0", UpdatePolicy.Newest([Make("v2.0.0", installer: false), Make("v1.2.0"), Make("v1.10.0"), Make("v3.0", prerelease: true)], "1.1.0")!.Tag);
        Assert.Null(UpdatePolicy.Newest([Make("v1.1.0")], "1.1"));
        Assert.Equal([(ReleaseNotes.Kind.Heading, "What's new"), (ReleaseNotes.Kind.Bullet, "Fast")], ReleaseNotes.Lines(Make("v1").Body));
    }

    [Fact] public void OnlyItsOwnDownloadsAreTrusted()
    {
        Assert.True(UpdatePolicy.IsTrusted(Make("v1").Installer!.Url));
        foreach (var url in new[] { "http://github.com/uxshihab/DailyOS/releases/download/v1/a-Setup.exe", "https://github.com/other/DailyOS/releases/download/v1/a.exe", "https://github.com.evil.example/uxshihab/DailyOS/releases/download/v1/a.exe", "https://github.com/uxshihab/DailyOS/releases/download/../../../../x/a.exe" })
            Assert.False(UpdatePolicy.IsTrusted(new(url)));
    }

    [Fact] public void AsksAgainAfterADayUnlessSkipped()
    {
        Assert.False(UpdatePolicy.ShouldPrompt("1.2", "1.2", "", null, Now));
        Assert.False(UpdatePolicy.ShouldPrompt("1.2", "", "1.2", Now.AddHours(1), Now));
        Assert.True(UpdatePolicy.ShouldPrompt("1.2", "1.1", "1.2", Now.AddHours(-1), Now));
        Assert.True(UpdatePolicy.IsCheckDue(Now.AddHours(1), Now)); // A clock set back still checks.
    }
}

public partial class TextTests : InUtc
{
    static string Root([System.Runtime.CompilerServices.CallerFilePath] string here = "") => Path.GetFullPath(Path.Combine(Path.GetDirectoryName(here)!, "../.."));
    [GeneratedRegex(@"(?:L\.T\(|(?:At|Every)\(ReminderCategory\.\w+, )""((?:[^""\\]|\\.)*)""(?:, ""((?:[^""\\]|\\.)*)"")?")] private static partial Regex Uses();
    [GeneratedRegex(@"%(?:(\d+)\$)?(lld|@|d)")] private static partial Regex Placeholder();

    [Fact] public void EveryTextHasABanglaTranslationThatFits()
    {
        List<string> missing = [];
        var found = 0;
        foreach (var file in Directory.EnumerateFiles(Path.Combine(Root(), "src"), "*.cs", SearchOption.AllDirectories).Where(f => !f.Contains("/obj/") && !f.Contains("\\obj\\")))
            foreach (Match use in Uses().Matches(File.ReadAllText(file)))
                foreach (var key in new[] { use.Groups[1], use.Value.StartsWith("L.T") ? null : use.Groups[2] }.OfType<Group>().Where(g => g.Success).Select(g => Regex.Unescape(g.Value)))
                {
                    found++;
                    if (!key.Any(char.IsLetter) || Placeholder().Replace(key, "").All(c => !char.IsLetter(c))) continue;
                    if (!L.HasBangla(key)) missing.Add(key);
                    else if (Placeholder().Count(key) != Placeholder().Count(L.Bangla(key))) missing.Add("(placeholders) " + key);
                }
        Assert.True(found > 200, $"Only {found} texts were found");
        Assert.True(missing.Count == 0, $"{missing.Count} without Bangla:\n" + string.Join("\n", missing.Distinct()));
    }

    [Fact] public void BanglaHasItsOwnNumbersAndOrder()
    {
        Assert.Equal("1 more habit", L.T("%lld more habits", 1));
        Assert.Equal("4 more habits", L.T("%lld more habits", 4));
        L.Use("bn");
        Assert.Equal("৩৬টির মধ্যে ৩টি হয়েছে", L.T("%lld of %lld done", 3, 36));
        Assert.Equal("৯:০০ AM", Fmt.Time(At(21, 9)));
        Assert.Equal("১২ মিনিট পরে", Fmt.Countdown(Now, At(21, 12, 12)));
        var store = new Store();
        store.Save(new ReminderDraft { Title = "Drink a glass of water" }, null);
        Assert.Equal(5, store.Add(Template.Recommended, new())); // The one in English isn't added again.
        L.Use("en");
    }
}
