using System.Text.RegularExpressions;
using Dayglim.Core;
using Xunit;

namespace Dayglim.Tests;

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

    [Fact] public void CardsTakeTurns()
    {
        PopupCard Card(string title, bool waits = false, bool preview = false) => new() { Reminder = Guid.NewGuid(), Title = title, WaitsForAnswer = waits, IsPreview = preview };
        var cards = new[] { Card("Medicine", waits: true), Card("Water"), Card("Your week") with { Weekly = new WeeklySummary() }, Card("Eyes"), Card("Sample", preview: true) };
        Assert.Equal(["Sample", "Water", "Eyes", "Medicine", "Your week"], PopupCard.InTurn(cards).Select(c => c.Title));
    }

    [Fact] public void ACardInPixelsCanBeRead()
    {
        static double Light(int color) => new[] { (16, 0.2126), (8, 0.7152), (0, 0.0722) }.Sum(p => { var v = (color >> p.Item1 & 255) / 255.0; return p.Item2 * (v <= 0.04045 ? v / 12.92 : Math.Pow((v + 0.055) / 1.055, 2.4)); });
        static double Contrast(int a, int b) { var (x, y) = (Light(a) + 0.05, Light(b) + 0.05); return Math.Max(x, y) / Math.Min(x, y); }
        foreach (var friend in Friends.All)
            foreach (var dark in new[] { false, true })
            {
                var paint = CardPaint.Of(friend, dark);
                Assert.True(Contrast(paint.Words, paint.Fill) >= 7 && Contrast(paint.Quiet, paint.Fill) >= 4.5 && Contrast(paint.Edge, paint.Fill) >= 3, $"{friend}, dark {dark}: {paint}");
            }
        Assert.Equal(new CardPaint(0x9CD2FF, 0x14203D, 0x0A1226, 0x14203D, 0x2A3C5C), CardPaint.Of(Friend.Water, false));
        Assert.True(PixelFont.CanWrite("Drink a glass of water, à la carte…") && PixelFont.CanWrite(""));
        Assert.False(PixelFont.CanWrite("পানি পান করুন") || PixelFont.CanWrite("Tea ☕"));
    }

    [Fact] public void AFriendCanStandWithoutTheirLandscape()
    {
        foreach (var friend in Friends.All)
        {
            var art = FriendScene.Draw(friend, 2, alone: true);
            Assert.Equal((FriendScene.Width, FriendScene.AloneHeight), (art.Width, art.Height));
            Assert.Equal(0, art.Data[3]);
            Assert.InRange(Enumerable.Range(0, art.Width * art.Height).Count(i => art.Data[i * 4 + 3] > 0), 2000, 9000);
            var scene = FriendScene.Draw(friend, null).Data;
            Assert.DoesNotContain(Enumerable.Range(0, scene.Length / 4), i => scene[i * 4 + 3] != 255);
        }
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
        Assert.False(missed.IsResolved);
        Assert.Equal("Dayglim, next: Test in 1 hr", DayStatus.Tip(early, Now));
        Assert.Equal("Dayglim, nothing more today", DayStatus.Tip(early with { Date = At(22, 9) }, Now));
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
        // One from when the app was called DailyOS is listed with the rest, and counts as that day's.
        File.Copy(AutoBackup.List(folder)[0].Path, Path.Combine(folder, "DailyOS 2026-12-21.dailyosbackup"));
        Assert.False(AutoBackup.RunIfDue(folder, store.MakeArchive([], "1"), new(2026, 12, 21)));
        Assert.Equal(new DateOnly(2026, 12, 21), AutoBackup.List(folder)[0].Day);
        File.Delete(AutoBackup.List(folder)[0].Path);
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

/// <summary>Before 1.3.0 the app was called DailyOS.</summary>
public sealed class NewNameTests : IDisposable
{
    readonly string roaming = Directory.CreateTempSubdirectory("dayglim").FullName;
    public void Dispose() => Directory.Delete(roaming, recursive: true);

    [Fact] public void WhatTheOldNameKnewMovesAlong()
    {
        Directory.CreateDirectory(Path.Combine(roaming, "DailyOS", "Backups"));
        File.WriteAllText(Path.Combine(roaming, "DailyOS", "dailyos.json"), "kept");
        var folder = Store.FolderIn(roaming);
        Assert.Equal(Path.Combine(roaming, "Dayglim"), folder);
        Assert.Equal("kept", File.ReadAllText(Path.Combine(folder, "dailyos.json")));
        Assert.True(Directory.Exists(Path.Combine(folder, "Backups")));
        Assert.False(Directory.Exists(Path.Combine(roaming, "DailyOS")));
        // Only once: a later folder with the old name is left alone.
        Directory.CreateDirectory(Path.Combine(roaming, "DailyOS"));
        Assert.Equal(folder, Store.FolderIn(roaming));
        Assert.True(Directory.Exists(Path.Combine(roaming, "DailyOS")));
    }

    [Fact] public void TheStoresCopyTakesTheOldDataAlongOnce()
    {
        var own = Path.Combine(roaming, "package");
        Assert.Equal(Path.Combine(own, "Dayglim"), Store.FolderForStore(own, Path.Combine(roaming, "nobody")));
        Assert.False(Directory.Exists(Path.Combine(own, "Dayglim")));

        Directory.CreateDirectory(Path.Combine(roaming, "Dayglim", "Backups"));
        File.WriteAllText(Path.Combine(roaming, "Dayglim", "Backups", "one.txt"), "kept");
        var folder = Store.FolderForStore(own, roaming);
        Assert.Equal("kept", File.ReadAllText(Path.Combine(folder, "Backups", "one.txt")));
        Assert.True(File.Exists(Path.Combine(roaming, "Dayglim", "Backups", "one.txt"))); // The other copy keeps its own.

        File.WriteAllText(Path.Combine(roaming, "Dayglim", "Backups", "one.txt"), "changed later");
        Assert.Equal("kept", File.ReadAllText(Path.Combine(Store.FolderForStore(own, roaming), "Backups", "one.txt")));
    }

    [Fact] public void SomeoneNewStartsWithTheNewName() => Assert.Equal(Path.Combine(roaming, "Dayglim"), Store.FolderIn(roaming));
}

public class UpdateTests : InUtc
{
    static Release Make(string tag, bool installer = true, bool prerelease = false) => Release.Decode($$"""
        {"tag_name": "{{tag}}", "name": "x", "body": "## What's new\r\n- **Fast**\n\n## Install\n1. Run", "html_url": "https://github.com/uxshihab/DailyOS/releases/tag/{{tag}}", "draft": false, "prerelease": {{(prerelease ? "true" : "false")}},
         "assets": [{"name": "Dayglim.dmg", "size": 1, "browser_download_url": "https://github.com/a"}{{(installer ? ", {\"name\": \"Dayglim-Setup.exe\", \"size\": 9, \"digest\": \"sha256:ab\", \"browser_download_url\": \"https://github.com/uxshihab/DailyOS/releases/download/v1/Dayglim-Setup.exe\"}" : "")}}]}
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
        Assert.True(UpdatePolicy.IsTrusted(new("https://github.com/uxshihab/Dayglim/releases/download/v1/Dayglim-Setup.exe")));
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

public class FriendTests : InUtc
{
    static List<Occurrence> On(params Reminder[] reminders) => [.. reminders.SelectMany(r => r.Schedule.On(new(2026, 12, 21)).Select(d => new Occurrence(r, d, null))).OrderBy(o => o.Date)];

    [Fact] public void EveryCategoryHasItsFriendAndTheSeventhJoinsWhenNeeded()
    {
        Assert.Equal([Friend.Water, Friend.Eyes, Friend.Stretch, Friend.Meals, Friend.Sleep, Friend.Other, Friend.Other, Friend.Calm], Enum.GetValues<ReminderCategory>().Select(Friends.Of));
        Assert.All(Friends.All, f => { Assert.Equal(f, Friends.Of(f.Category())); Assert.NotEmpty(f.Ideas()); });
        Assert.Equal(Template.All.Length, Friends.All.Sum(f => f.Ideas().Count()));
        // Each of the six has one in the set Dayglim recommends.
        Assert.Equal(Friends.Regulars.Order(), Template.Recommended.Select(t => Friends.Of(t.Category)).Order());
        Assert.Equal(6, FriendDay.Of([Make(Daily(9))], [], new HashSet<Friend>()).Count);
        Assert.Equal(7, FriendDay.Of([Make(Daily(9), ReminderCategory.Productivity)], [], new HashSet<Friend>()).Count);
    }

    [Fact] public void AFriendsDayKnowsWhatCameAndWhatIsNext()
    {
        var water = Make(Every(60, 9, 18));
        var today = On(water);
        FriendDay Day(QuietHours quiet, params Friend[] off) => FriendDay.Of([water], today, off.ToHashSet())[0];
        var day = Day(QuietHours.Disabled);
        Assert.Equal((4, 0), (day.Came(Now, QuietHours.Disabled), day.Done(Now)));
        Assert.Equal(At(21, 13), day.Next(Now, QuietHours.Disabled)!.DueDate);
        Assert.Equal(At(21, 15), day.Next(At(21, 14), QuietHours.Disabled)!.DueDate); // A pause until two.
        QuietHours lunch = new(true, 12 * 60, 14 * 60);
        Assert.Equal(At(21, 14), day.Next(Now, lunch)!.DueDate);
        Assert.Equal(3, day.Came(Now, lunch));
        Assert.Null(Day(QuietHours.Disabled, Friend.Water).Next(Now, QuietHours.Disabled));
        Assert.Equal("Every hour", day.Summary);
        today[5] = today[5] with { Log = new() { Outcome = LogStatus.Skipped } };
        Assert.Equal(At(21, 14), Day(QuietHours.Disabled).SkippedAhead(Now)!.Date);
    }

    [Fact] public void ADayOffLastsOneDay()
    {
        DateOnly monday = new(2026, 12, 21);
        var note = DayNote.Off(monday, [Friend.Sleep, Friend.Water]);
        Assert.Equal([Friend.Water, Friend.Sleep], DayNote.Off(note, monday).Order());
        Assert.Empty(DayNote.Off(note, monday.AddDays(1)));
        Assert.Empty(DayNote.Off("2026-12-21|Nobody,3", monday));
        Assert.Empty(DayNote.Off("", monday));
        Assert.Equal((3, 0), (DayNote.Breaks(DayNote.Write(monday, "3"), monday), DayNote.Breaks(DayNote.Write(monday, "3"), monday.AddDays(1))));
        var (water, walk) = (Make(Every(60, 9, 18)), Make(Daily(13), ReminderCategory.PhysicalHealth));
        var plan = Planner.Plan([water, walk], new HashSet<string>(), QuietHours.Disabled, Now, (r, day) => day == monday && r.Who() == Friend.Water);
        Assert.Equal((At(21, 13), walk.Uuid), (plan[0].Date, plan[0].Reminder));
        Assert.Equal((At(22, 9), water.Uuid), (plan[1].Date, plan[1].Reminder));
    }

    [Fact] public void CardsLeaveUnlessTheyWaitForAnAnswer()
    {
        Assert.True(new PopupCard().LeavesByItself());
        Assert.False(new PopupCard { WaitsForAnswer = true }.LeavesByItself());
        Assert.False(new PopupCard { Weekly = new() }.LeavesByItself());
        Assert.Equal((5, 2), (CardStay.Seconds((int)Preferences.Defaults["cardSeconds"]), CardStay.Seconds(0)));
    }

    [Fact] public void WaitingForAnAnswerIsSavedAndOlderFilesDoNotHaveIt()
    {
        var reminder = Make(Daily(8), ReminderCategory.PersonalCare, "Medicine");
        new ReminderDraft(reminder) { WaitsForAnswer = true }.WriteTo(reminder);
        var text = new Archive { Reminders = [reminder] }.Encode();
        Assert.True(Assert.Single(Archive.Decode(text).Reminders).WaitsForAnswer);
        Assert.False(Assert.Single(Archive.Decode(Regex.Replace(text, "\\s*\"waitsForAnswer\": true,", "")).Reminders).WaitsForAnswer);
    }
}

public class PictureTests : InUtc
{
    [Theory, InlineData(7, DayView.Lake), InlineData(12, DayView.Kite), InlineData(15, DayView.Forest), InlineData(18, DayView.Clouds), InlineData(21, DayView.Night), InlineData(3, DayView.Night)]
    public void TheViewFollowsTheDay(int hour, DayView view)
    {
        // One day in six is a rainy one. All of its daytime is, but not its early morning or its night.
        var seen = Enumerable.Range(1, 28).Select(day => Views.At(At(day, hour))).ToList();
        Assert.All(seen, v => Assert.True(v == view || v == DayView.Rain));
        Assert.InRange(seen.Count(v => v == view), 14, 28);
        if (view is DayView.Night or DayView.Lake) Assert.DoesNotContain(DayView.Rain, seen);
    }

    [Theory, InlineData(DayView.Lake), InlineData(DayView.Kite), InlineData(DayView.Forest), InlineData(DayView.Clouds), InlineData(DayView.Night), InlineData(DayView.Rain)]
    public void AViewIsWholeAndMoves(DayView view)
    {
        var (first, again, later) = (Views.Draw(view, 5), Views.Draw(view, 5), Views.Draw(view, 6.5, sky: 40));
        Assert.Equal((296, 72), (first.Width, first.Height));
        Assert.Equal(112, later.Height);
        Assert.Equal(first.Data, again.Data);
        for (var i = 3; i < later.Data.Length; i += 4) Assert.Equal(255, later.Data[i]);
        Assert.NotEqual(first.Data, later.Data[^first.Data.Length..]);
    }

    [Fact] public void EveryFriendActsAndStandsStill()
    {
        foreach (var friend in Friends.All)
        {
            var still = FriendScene.Draw(friend, null);
            Assert.Equal(still.Data, FriendScene.Draw(friend, null).Data);
            Assert.Contains(Enumerable.Range(1, 12).Select(i => FriendScene.Draw(friend, i * 0.45).Data), d => !d.SequenceEqual(still.Data));
            Assert.Contains((byte)0, Sprites.Icon(friend).Data.Where((_, i) => i % 4 == 3)); // Nothing around them.
            Assert.Equal(FriendScene.BannerWidth, FriendScene.Banner(friend).Width);
        }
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
        Assert.Equal("1 idea", L.T("%lld ideas", 1));
        Assert.Equal("4 ideas", L.T("%lld ideas", 4));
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

public class SoundTests
{
    [Fact] public void OnlyWaterHasItsOwnSoundAndItGoesAlongWithTheFriend()
    {
        var draft = new ReminderDraft { DefaultSound = ReminderSound.Ping };
        Assert.Equal(ReminderSound.Bottle, draft.Sound);
        draft.Category = ReminderCategory.Sleep;
        Assert.Equal(ReminderSound.Ping, draft.Sound);
        draft.Category = ReminderCategory.Hydration;
        Assert.Equal(ReminderSound.Bottle, draft.Sound);
        draft.Sound = ReminderSound.Hero;
        draft.Category = ReminderCategory.EyeCare;
        Assert.Equal(ReminderSound.Hero, draft.Sound);
        Assert.Equal(ReminderSound.None, new ReminderDraft { DefaultSound = ReminderSound.None }.UsualSound(ReminderCategory.Hydration));
        Assert.Equal("bottle", ReminderSound.Bottle.Raw());
    }

    [Fact] public void TheWaterDropsOfAnOlderVersionBecomeBottle()
    {
        var old = new Store().Save(new ReminderDraft { Title = "Water" }, null);
        old.Sound = "drops";
        Assert.Equal(ReminderSound.Bottle, old.SoundKind);
        Assert.Equal(ReminderSound.Bottle, new ReminderDraft(old).Sound);
        Assert.Equal(ReminderSound.Glass, Kinds.Sound("something new", ReminderSound.Glass));
        Assert.DoesNotContain("Drops", Enum.GetNames<ReminderSound>());
    }

    [Fact] public void AStarterSetGivesWaterItsSoundAndNothingOldChanges()
    {
        var store = new Store();
        var old = store.Save(new ReminderDraft { Title = "Water at work", Sound = ReminderSound.Glass }, null);
        store.Add(Template.Recommended, new ReminderDraft { DefaultSound = ReminderSound.Tink });
        Assert.Equal(ReminderSound.Glass, old.SoundKind);
        Assert.Equal(ReminderSound.Glass, new ReminderDraft(old).Sound);
        Assert.All(store.Reminders.Where(r => r != old), r => Assert.Equal(r.Kind == ReminderCategory.Hydration ? ReminderSound.Bottle : ReminderSound.Tink, r.SoundKind));
        Assert.Equal(6, store.Reminders.Count(r => r != old));
    }

    [Fact] public void EverySoundIsAFileThatPlays()
    {
        foreach (var sound in Enum.GetValues<ReminderSound>().Where(s => s > ReminderSound.System))
        {
            var wave = Chimes.Make(sound, 0.7);
            Assert.Equal("RIFF"u8.ToArray(), wave[..4]);
            Assert.Equal(wave.Length - 44, BitConverter.ToInt32(wave, 40));
            var peak = Enumerable.Range(22, wave.Length / 2 - 22).Max(i => Math.Abs((int)BitConverter.ToInt16(wave, i * 2)));
            Assert.InRange(peak, 5_000, 24_000);
        }
    }
}
