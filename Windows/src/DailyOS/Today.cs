using Avalonia;
using Avalonia.Controls;
using Avalonia.Layout;
using Avalonia.Media;
using DailyOS.Core;
using FluentIcons.Common;

namespace DailyOS;

/// <summary>Who comes by today and when. Nothing on it has to be ticked.</summary>
public sealed class TodayPage(AppState app) : Page(app)
{
    DayView shown;
    PixelView? view;
    int sky;

    protected override Control Frame(Control built) => built;

    protected override Control Build()
    {
        var all = App.Store.Occurrences(Today);
        var friends = FriendDay.Of(App.Store.Reminders, all, App.OffToday);
        var body = Ui.Col(12, Leaving(), Parts.TurnedOff(App), App.Store.Problem is { } problem ? Ui.Card(Ui.Text(problem, 13, color: Ui.Orange, wrap: true)) : null);
        if (App.Store.Reminders.Count == 0) body.Children.Add(Onboarding());
        else body.Children.AddRange([Ui.Col(12, Ui.Tiled(236, 12, friends.Where(f => f.Friend != Friend.Other).Select(FriendCard)), friends.Find(f => f.Friend == Friend.Other) is { } other ? FriendCard(other) : null), TheDay([.. friends.Where(f => !f.IsOff).SelectMany(f => f.Today)]), Facts(all)]);
        return Ui.Col(0, Top(), new Border { Padding = new(24, 16, 24, 22), MaxWidth = 1280, Child = body });
    }

    // The view, and what's next

    Control Top()
    {
        var now = App.IsPaused ? DayView.Rain : Views.At(Now);
        // In a small window the view is low, so it gets more sky, to keep the text off the trees.
        var height = Math.Clamp(AvailableWidth * 0.235, 236, 340);
        sky = Math.Max(0, (int)Math.Ceiling(height / Math.Max(AvailableWidth, 1) * Views.Width) - Views.Height);
        if (view is null || now != shown) (shown, view) = (now, Pictures.View(App, now, () => sky));
        else view.Draw();
        view.Plays = App.CanAnimate;
        var ink = Ui.Fill((uint)now.Ink());
        var name = App.Prefs.Text("userName").Trim();
        var hour = Cal.Local(Now).Hour;
        var greeting = hour switch { >= 5 and < 12 => L.T("Good morning"), >= 12 and < 17 => L.T("Good afternoon"), >= 17 and < 22 => L.T("Good evening"), _ => L.T("Hello") };
        var words = Ui.Col(3, Ui.Text(Fmt.LongDate(Today).ToUpper(L.Culture), 12, FontWeight.SemiBold, ink), Ui.Text(name == "" ? greeting : $"{greeting}, {name}", 28, FontWeight.Bold, ink), Ui.Text(Next(), 15, color: ink));
        (words.HorizontalAlignment, words.VerticalAlignment, words.Margin) = (HorizontalAlignment.Left, VerticalAlignment.Top, new(28, 24, 190, 0));
        var add = Ui.Button(L.T("Add Reminder"), () => Window.EditReminder(null, App.NewDraft()), Ui.Kind.Primary, Symbol.Add, 34);
        (add.Background, add.HorizontalAlignment, add.VerticalAlignment, add.Margin) = (Ui.Fill(0x1D7D8F), HorizontalAlignment.Right, VerticalAlignment.Top, new(0, 22, 24, 0));
        foreach (var child in ((StackPanel)add.Content!).Children) if (child is TextBlock text) text.Foreground = Brushes.White; else if (child is FluentIcons.Avalonia.SymbolIcon icon) icon.Foreground = Brushes.White;
        return new Panel { Height = height, ClipToBounds = true, Children = { view.Free(), words, add } };
    }

    string Next()
    {
        if (App.Store.Reminders.Count == 0) return L.T("Set up a few reminders to shape your day.");
        if (!App.Prefs.Flag("notificationsEnabled")) return L.T("Reminders are turned off");
        if (App.IsPaused) return App.PausedUntil == Cal.End(Today) ? L.T("Quiet until tomorrow.") : L.T("Quiet until %@.", Fmt.Time(App.PausedUntil!.Value));
        if (App.QuietText is { } quiet) return quiet;
        if (App.Upcoming(1) is not [var next] || Cal.Day(next.DueDate) != Today) return L.T("That's everyone for today.");
        return L.T("Next up: %@ in %@.", next.Reminder.Who().Phrase(next.Reminder.Title), Fmt.Until(Now, next.DueDate));
    }

    /// <summary>Told once to people who knew DailyOS before cards left by themselves.</summary>
    Control? Leaving() => App.Prefs.Text("explainsLeaving") == "" ? null : Ui.Card(Ui.Bar(Pictures.Icon(Friend.Other, 3), Ui.Col(3, Ui.Head(L.T("Cards now leave by themselves")),
        Ui.Text(L.T("One stays for %lld seconds and goes, and you don't have to press anything. For medicine and the like, open the reminder and turn on “Wait until I answer”.", App.Prefs.Number("cardSeconds")), 13, color: Ui.Secondary, wrap: true),
        App.KeepsReport ? Ui.Text(L.T("Your ticks and streaks go on as before, because you've been keeping them. Settings can turn that off."), 13, color: Ui.Secondary, wrap: true) : null),
        Ui.Button(L.T("Got It"), () => App.Prefs.Set("explainsLeaving", null)), 16), 16);

    // The friends

    Control FriendCard(FriendDay day)
    {
        var (friend, isOn) = (day.Friend, day.HasReminders && !day.IsOff);
        DateTimeOffset? pointed = null;
        var picture = new PixelView(t => FriendScene.Draw(friend, pointed is null ? null : t), () => pointed is { } since ? (App.Now - since).TotalSeconds : 0) { Width = 80, Opacity = isOn ? 1 : 0.42 };
        var (text, strong) = Status(day);
        var words = Ui.Col(1, Ui.Text(friend.Title(), 15.5, FontWeight.SemiBold, isOn ? null : Ui.Secondary), Ui.Text(friend == Friend.Other ? string.Join(", ", day.Reminders.Where(r => r.IsEnabled).Select(r => r.Title)) is { Length: > 0 } names ? names : day.Summary : day.Summary, 12.5, color: Ui.Secondary), Ui.Text(text, 12.5, strong ? FontWeight.SemiBold : FontWeight.Normal, strong ? Ui.Primary : Ui.Secondary));
        words.VerticalAlignment = VerticalAlignment.Center;
        words.Margin = new(13, 0, 4, 0);
        Button tap = null!;
        tap = Ui.Tap(new Grid { ColumnDefinitions = new("Auto,*"), Children = { picture, Second(words) } }, () => { if (day.Reminders.Count == 0) Window.EditReminder(null, App.NewDraft(friend.Category())); else FriendMenu.Open(App, day, tap); }, name: $"{friend.Title()}, {text}");
        tap.VerticalContentAlignment = VerticalAlignment.Stretch;
        Control side = day.Reminders.Count == 0 ? Ui.IconButton(Symbol.Add, L.T("Add Reminder"), () => Window.EditReminder(null, App.NewDraft(friend.Category())), 32)
            : Ui.Switch(isOn, on => Turn(day, on), friend.Title());
        side.Margin = new(0, 0, day.Reminders.Count == 0 ? 10 : 2, 0);
        ToolTip.SetTip(side, isOn ? L.T("Give them the day off") : null);
        var card = new Border
        {
            Height = friend == Friend.Other ? 70 : 90, CornerRadius = new(14), ClipToBounds = true, Background = isOn ? Ui.CardFill : Ui.Subtle, BorderBrush = Ui.CardLine, BorderThickness = new(1),
            Child = new Grid { ColumnDefinitions = new("*,Auto"), Children = { tap, Second(side) } },
        };
        if (isOn && App.CanAnimate)
        {
            card.PointerEntered += (_, _) => { pointed = App.Now.AddSeconds(-0.6); picture.Plays = true; };
            card.PointerExited += (_, _) => { pointed = null; picture.Plays = false; picture.Draw(); };
        }
        return card;
    }
    static Control Second(Control control) { Grid.SetColumn(control, 1); return control; }

    void Turn(FriendDay day, bool on)
    {
        // All of theirs may have been switched off one by one.
        if (on && !day.HasReminders) foreach (var reminder in day.Reminders) App.Store.SetEnabled(reminder, true);
        App.SetOff(day.Friend, !on);
        App.Say(on ? L.T("%@ is back on", day.Friend.Title()) : L.T("%@ is off for today", day.Friend.Title()));
    }

    (string Text, bool IsStrong) Status(FriendDay day)
    {
        if (day.Reminders.Count == 0) return (L.T("Add one"), false);
        if (!day.HasReminders) return (L.T("Switched off"), false);
        if (day.IsOff) return (L.T("Off for today"), false);
        var quiet = App.Prefs.QuietHours;
        if (App.KeepsReport && day.Came(Now, quiet) is > 0 and var came) return (L.T("%lld of %lld so far", day.Done(Now), Math.Max(came, day.Done(Now))), true);
        if (day.Next(App.Awake, quiet) is { } next) return (L.T("Next at %@", Fmt.Time(next.DueDate)), true);
        return (day.Today.Count == 0 ? L.T("Nothing today") : day.Came(Now, quiet) == 0 ? L.T("In quiet hours") : L.T("Done for today"), false);
    }

    // The day from morning to night

    Control TheDay(List<Occurrence> visits)
    {
        var quiet = App.Prefs.QuietHours;
        visits = [.. visits.Where(o => !(o.IsSkipped && o.Date > Now)).OrderBy(o => o.DueDate)];
        int earlier = visits.Count(o => o.DueDate <= Now && !o.IsSilenced(quiet)), ahead = visits.Count(o => o.DueDate > App.Awake && !o.IsSilenced(quiet));
        var head = Ui.Bar(null, Ui.Row(8, Ui.Text(L.T("The day"), 15, FontWeight.SemiBold), Ui.Text(L.T("%lld earlier, %lld to come", earlier, ahead), 13, color: Ui.Secondary)),
            App.IsPaused ? Ui.Button(L.T("Resume"), App.Resume, height: 28) : Ui.Button(L.T("Quiet for an hour"), () => App.PauseFor(PauseOption.Hour), height: 28));

        double Hour(DateTimeOffset moment) => (moment - Cal.Start(Today)).TotalHours;
        var (first, last) = (visits.Count == 0 ? 7 : Math.Min(7, Math.Floor(Hour(visits[0].DueDate))), visits.Count == 0 ? 23 : Math.Clamp(Math.Ceiling(Hour(visits[^1].DueDate) + 0.5), 23, 24.5));
        const double height = 122, floor = height - 23;
        var ribbon = new Placed { Height = height };
        double X(double hour, double width) => 14 + (hour - first) / (last - first) * (width - 28);
        void Band(double from, double to)
        {
            if (Math.Max(from, first) is var a && Math.Min(to, last) is var b && b > a) ribbon.Add(new Border { Background = Ui.Subtle, CornerRadius = new(6) }, size => new(X(a, size.Width), 2, X(b, size.Width) - X(a, size.Width), floor - 2));
        }
        if (App.IsPaused) Band(Hour(Now), Hour(App.PausedUntil!.Value));
        if (quiet.IsEnabled && quiet.Start < quiet.End) Band(quiet.Start / 60.0, quiet.End / 60.0);
        else if (quiet.IsEnabled && quiet.Start > quiet.End) { Band(0, quiet.End / 60.0); Band(quiet.Start / 60.0, 25); }
        ribbon.Add(new Border { Background = Ui.CardLine }, size => new(0, floor, size.Width, 2));
        for (var hour = (int)Math.Ceiling(first / 2) * 2; hour < last; hour += 2)
        {
            var (at, label) = (hour, Ui.Text(Fmt.HourName(hour), 11.5, color: Ui.Secondary));
            ribbon.Add(label, size => new(X(at, size.Width) - label.DesiredSize.Width / 2, floor + 6, label.DesiredSize.Width, 16));
        }

        // Friends who come at about the same time stand on each other's shoulders.
        (double Width, List<int> Levels) stacked = (0, []);
        List<int> Levels(double width)
        {
            if (stacked.Width == width) return stacked.Levels;
            var ends = new double[3];
            Array.Fill(ends, double.MinValue);
            var levels = visits.Select(o => { var x = X(Hour(o.DueDate), width); var level = Array.FindIndex(ends, end => x - end >= 25); if (level < 0) level = Array.IndexOf(ends, ends.Min()); ends[level] = x; return level; }).ToList();
            stacked = (width, levels);
            return levels;
        }
        for (var i = 0; i < visits.Count; i++)
        {
            var (o, index) = (visits[i], i);
            var (past, silenced) = (o.DueDate <= App.Awake, o.IsSilenced(quiet));
            var answered = App.KeepsReport && o.IsDone;
            var figure = new Panel { Width = 26, Height = 30, Background = Brushes.Transparent, Children = { Pictures.Icon(o.Reminder.Who(), 2, answered ? 1 : past || silenced ? 0.3 : 1) } };
            ((Control)figure.Children[0]).VerticalAlignment = VerticalAlignment.Bottom;
            if (answered) figure.Children.Add(new Border { Width = 9, Height = 9, CornerRadius = new(4.5), Background = Ui.On, BorderBrush = Ui.CardFill, BorderThickness = new(1), HorizontalAlignment = HorizontalAlignment.Right, VerticalAlignment = VerticalAlignment.Bottom });
            Button tap = null!;
            tap = Ui.Tap(figure, () => Ui.Menu(Parts.Entries(App, o)).ShowAt(tap), $"{o.Reminder.Title}\n{Fmt.Time(o.DueDate)}{(silenced ? "\n" + L.T("In quiet hours, so it won't pop up") : "")}", $"{o.Reminder.Title}, {Fmt.Time(o.DueDate)}");
            ribbon.Add(tap, size => new(X(Hour(o.DueDate), size.Width) - 13, floor - 30 * (Levels(size.Width)[index] + 1), 26, 30));
        }
        if (Hour(Now) is var now && now >= first && now <= last)
        {
            ribbon.Add(new Border { Background = Ui.Fill(0xFF5A3D), IsHitTestVisible = false }, size => new(X(now, size.Width) - 1, 0, 2, floor));
            ribbon.Add(new Border { Background = Ui.Fill(0xFF5A3D), IsHitTestVisible = false }, size => new(X(now, size.Width) - 5, 0, 10, 10));
        }
        return Ui.Card(Ui.Col(6, head, ribbon), 16);
    }

    // What DailyOS knows by itself

    Control Facts(List<Occurrence> all)
    {
        static Control Fact(string value, string caption) => Ui.Card(Ui.Col(2, Parts.Fitting(Ui.Text(value, 22, FontWeight.SemiBold)), Ui.Text(caption, 12.5, color: Ui.Secondary, wrap: true)), 15);
        var minutes = Math.Max(0, (int)(Now - (App.ActiveSince ?? Now)).TotalMinutes);
        var quiet = App.Prefs.QuietHours;
        var facts = new List<Control>
        {
            Fact(minutes < 1 ? L.T("Just started") : Fmt.Duration(minutes), L.T("at your PC without a break")), Fact(L.N(App.BreaksToday), L.T("breaks today, noticed on their own")),
            App.IsPaused ? Fact(App.PausedUntil == Cal.End(Today) ? L.T("Tomorrow") : Fmt.Time(App.PausedUntil!.Value), L.T("quiet until then")) : !quiet.IsEnabled ? Fact(L.T("Off"), L.T("Quiet hours"))
                : quiet.EndAfter(Now) is { } end ? Fact(Fmt.Time(end), L.T("quiet hours end")) : Fact(Fmt.Time(quiet.Start), L.T("quiet hours begin")),
        };
        var came = all.Where(o => o.Date <= Now && !o.IsSilenced(quiet)).ToList();
        if (App.KeepsReport) facts.Add(Fact(L.T("%lld of %lld", came.Count(o => o.IsResolved), came.Count), L.T("answered, the rest left blank")));
        return Ui.Tiled(facts.Count == 4 ? 150 : 190, 12, facts);
    }

    Control Onboarding() => Ui.Card(Ui.Col(16, Ui.Text(L.T("Welcome to DailyOS"), 20, FontWeight.SemiBold), Ui.Text(L.T("Gentle reminders for water, movement, meals, rest and focus. Start with a recommended set or build your own."), 14, color: Ui.Secondary, wrap: true),
        Ui.Row(8, Ui.Button(L.T("Add Recommended Reminders"), App.AddRecommended, Ui.Kind.Primary, Symbol.Sparkle, 34), Ui.Button(L.T("Create Your Own"), () => Window.EditReminder(null, App.NewDraft()), height: 34)), Ui.Line(), Ui.Caption(L.T("Or look at ideas for one thing")),
        Ui.Tiled(190, 10, Friends.All.Select(f => { var tap = Ui.Tap(Ui.Bar(Pictures.Scene(f, 40), Ui.Col(1, Ui.Head(f.Title()), Ui.Caption(L.T("%lld ideas", f.Ideas().Count()))), null), () => Window.Go(f.Raw()), name: f.Title()); tap.Padding = new(8); return (Control)tap; }))), 24);
}

/// <summary>What a friend's card opens: their reminders, and what can be done with the next one.</summary>
public static class FriendMenu
{
    /// <summary>The one opened last, for tests to look into.</summary>
    public static Flyout? Last { get; private set; }

    public static void Open(AppState app, FriendDay day, Control at)
    {
        var flyout = Last = new Flyout { Placement = PlacementMode.BottomEdgeAlignedLeft };
        flyout.Content = Content(app, day, flyout.Hide);
        flyout.ShowAt(at);
    }

    static Control Content(AppState app, FriendDay day, Action close)
    {
        var now = app.Now;
        void Run(Action action) { close(); action(); }
        var next = day.Next(app.Awake, app.Prefs.QuietHours);
        var column = Ui.Col(0, Ui.Bar(Pictures.Scene(day.Friend, 44, 10), Ui.Col(1, Ui.Text(day.Friend.Title(), 15.5, FontWeight.SemiBold), Ui.Caption(day.IsOff ? L.T("Off for today") : L.T("%lld today", day.Today.Count))), null));
        void Line() => column.Children.Add(new Border { Padding = new(0, 9), Child = Ui.Line() });
        Line();
        var list = Ui.Col(10, [.. day.Reminders.OrderBy(r => r.Schedule.FirstMinute).Select(r =>
        {
            var edit = Ui.Button(L.T("Edit"), () => Run(() => app.Window!.EditReminder(r, new(r))), Ui.Kind.Quiet, height: 28);
            ((TextBlock)edit.Content!).Foreground = Ui.AccentFill;
            Avalonia.Automation.AutomationProperties.SetName(edit, $"{L.T("Edit")}: {r.Title}");
            var words = Ui.Col(1, Ui.Text(r.Title, 13.5, FontWeight.Medium), Ui.Caption(r.IsEnabled ? r.Schedule.Summary() : L.T("Switched off")));
            words.Opacity = r.IsEnabled ? 1 : 0.6;
            return (Control)Ui.Bar(null, words, edit);
        })]);
        column.Children.Add(new ScrollViewer { MaxHeight = 220, Content = list });
        Line();
        void Entry(Symbol icon, string text, string? right, Action action)
        {
            var tap = Ui.Tap(Ui.Bar(Ui.Icon(icon, 16), Ui.Text(text, 13.5), right is null ? null : Ui.Caption(right), 11), () => Run(action), name: text);
            (tap.Padding, tap.CornerRadius) = (new(4, 7), new(7));
            tap.PointerEntered += (_, _) => tap.Background = Ui.Subtle;
            tap.PointerExited += (_, _) => tap.Background = Brushes.Transparent;
            column.Children.Add(tap);
        }
        if ((next?.Reminder ?? day.Reminders.FirstOrDefault(r => r.IsEnabled) ?? day.Reminders.FirstOrDefault()) is { } example) Entry(Symbol.Play, L.T("Show the card now"), null, () => app.ShowNow(example));
        if (next is not null)
        {
            var choices = Ui.Row(5, [.. new[] { 10, 30, 60 }.Select(minutes =>
            {
                var chip = Ui.Button(Fmt.Duration(minutes), () => Run(() => app.Postpone(next, minutes)), height: 26);
                (chip.Padding, ((TextBlock)chip.Content!).FontSize) = (new(9, 0), 12);
                Avalonia.Automation.AutomationProperties.SetName(chip, L.T("%@ later", Fmt.Duration(minutes)));
                return (Control)chip;
            })]);
            column.Children.Add(new Border { Padding = new(4, 5), Child = Ui.Bar(Ui.Icon(Symbol.Clock, 16), Ui.Text(L.T("Later"), 13.5), choices, 11) });
            Entry(Symbol.ArrowRight, L.T("Skip the next one"), Fmt.Time(next.DueDate), () => app.SkipNext(next));
        }
        if (day.SkippedAhead(now) is { } skipped) Entry(Symbol.ArrowUndo, L.T("Bring back the skipped one"), Fmt.Time(skipped.Date), () => app.Undo(skipped.Reminder, skipped.Date));
        Entry(Symbol.Add, L.T("Add another"), null, () => app.Window!.EditReminder(null, app.NewDraft(day.Friend.Category())));
        return column.Sized(310);
    }
}

/// <summary>Controls placed by a rule, from the space there is.</summary>
public sealed class Placed : Panel
{
    readonly List<Func<Size, Rect>> rules = [];
    public void Add(Control control, Func<Size, Rect> rule) { Children.Add(control); rules.Add(rule); }
    protected override Size MeasureOverride(Size available)
    {
        foreach (var child in Children) child.Measure(Size.Infinity);
        return new(double.IsInfinity(available.Width) ? 0 : available.Width, double.IsInfinity(available.Height) ? 0 : available.Height);
    }
    protected override Size ArrangeOverride(Size size) { for (var i = 0; i < Children.Count; i++) Children[i].Arrange(rules[i](size)); return size; }
}
