using Avalonia;
using Avalonia.Controls;
using Avalonia.Layout;
using Avalonia.Media;
using DailyOS.Core;
using FluentIcons.Common;

namespace DailyOS;

/// <summary>Where reminders are changed: all of them, or one friend's.</summary>
public sealed class RemindersPage(AppState app, Friend? friend) : Page(app)
{
    string search = "";
    readonly TextBox box = new() { PlaceholderText = L.T("Search reminders"), Width = 200, Height = 34, MinHeight = 34, CornerRadius = new(9), VerticalAlignment = VerticalAlignment.Center, VerticalContentAlignment = VerticalAlignment.Center };
    StackPanel? list;

    List<Reminder> Mine => [.. App.Store.Reminders.Where(r => friend is null || r.Who() == friend)];

    protected override Control Build()
    {
        var all = Mine;
        if (box.IsFocused) Avalonia.Threading.Dispatcher.UIThread.Post(() => box.Focus()); // Still typing when the page is rebuilt.
        Avalonia.Automation.AutomationProperties.SetName(box, L.T("Search reminders"));
        box.TextChanged -= Search;
        box.TextChanged += Search;
        var add = Ui.Button(L.T("Add Reminder"), () => Window.EditReminder(null, App.NewDraft(friend?.Category())), Ui.Kind.Primary, Symbol.Add, 34);
        var column = Ui.Col(16, Ui.Header(L.T("Reminders"), friend is null ? $"{L.T("%lld reminders", all.Count)}, {L.T("%lld switched on", all.Count(r => r.IsEnabled))}" : L.T("%lld reminders", all.Count), Ui.Row(10, box, add)), Tabs());
        if (friend is { } one) column.Children.Add(Banner(one));
        list = Ui.Col(0);
        Fill();
        var card = Ui.Card(list, 0);
        card.Padding = new(16, 4);
        column.Children.Add(card);
        if (friend is { } f && Ideas(f) is { } ideas) column.Children.Add(ideas);
        return column;
    }

    Control Tabs()
    {
        var tabs = new WrapPanel { ItemSpacing = 8, LineSpacing = 8 };
        void Tab(Friend? who, string title)
        {
            var on = who == friend;
            var label = Ui.Text(title, 13, FontWeight.SemiBold, on ? Ui.Dark ? Ui.Fill(0x0D0D0D) : Brushes.White : null);
            var tab = Ui.Tap(who is { } w ? Ui.Row(8, Pictures.Scene(w, 30, 7), label) : label, () => Window.Go(who?.Raw() ?? "reminders"), name: title);
            (tab.Height, tab.CornerRadius, tab.Padding, tab.BorderThickness, tab.BorderBrush, tab.Background) = (42, new(12), who is null ? new(16, 0) : new(6, 0, 14, 0), new(1), Ui.CardLine, on ? Ui.Dark ? Brushes.White : Ui.Fill(0x131316) : Ui.CardFill);
            tabs.Children.Add(tab);
        }
        Tab(null, L.T("All"));
        foreach (var f in Friends.All) Tab(f, f.Title());
        return tabs;
    }

    /// <summary>The friend in their own landscape, with when they come next and a switch for today.</summary>
    Control Banner(Friend who)
    {
        var day = FriendDay.Of(App.Store.Reminders, App.Store.Occurrences(Today), App.OffToday).FirstOrDefault(d => d.Friend == who);
        var ink = FriendScene.IsDark(who) ? Brushes.White : Ui.Fill(0x10203A);
        var next = App.Upcoming(400).FirstOrDefault(o => o.Reminder.Who() == who);
        var text = day is null || day.Reminders.Count == 0 ? L.T("No reminders yet") : day.IsOff ? L.T("Off for today") : next is null ? L.T("Nothing coming up")
            : Cal.Day(next.DueDate) == Today ? L.T("Next at %@", Fmt.Time(next.DueDate)) : L.T("Next: %@", $"{Fmt.ShortDate(Cal.Day(next.DueDate))}, {Fmt.Time(next.DueDate)}");
        var words = Ui.Col(3, Ui.Text(who.Title(), 21, FontWeight.Bold, ink), Ui.Text(text, 13.5, FontWeight.Medium, ink));
        (words.HorizontalAlignment, words.VerticalAlignment, words.Margin) = (HorizontalAlignment.Left, VerticalAlignment.Top, new(142, 13, 80, 0));
        var panel = new Panel { Height = 132, Children = { Pictures.Banner(who), words } };
        if (day is { HasReminders: true })
        {
            var toggle = Ui.Switch(!day.IsOff, on => App.SetOff(who, !on), $"{who.Title()}: {L.T("Today")}");
            ToolTip.SetTip(toggle, L.T("Give them the day off"));
            (toggle.VerticalAlignment, toggle.Margin) = (VerticalAlignment.Top, new(0, 14, 6, 0));
            panel.Children.Add(toggle);
        }
        return new Border { CornerRadius = new(14), ClipToBounds = true, Child = panel };
    }

    Control? Ideas(Friend who)
    {
        var ideas = who.Ideas().Where(t => !App.Store.Reminders.Any(r => t.Matches(r.Title))).ToList();
        if (ideas.Count == 0) return null;
        return Ui.Col(10, Ui.Head(L.T("Ideas"), 15), Ui.Tiled(240, 10, ideas.Select(idea =>
        {
            var tap = Ui.Tap(Ui.Bar(null, Ui.Col(3, Ui.Head(idea.Title), Ui.Caption(idea.Schedule.Summary())), new Border { Width = 30, Height = 30, CornerRadius = new(9), Background = Ui.Fill(Ui.Accent, 0.13), Child = Ui.Icon(Symbol.Add, 15, Ui.AccentFill) }),
                () => { var draft = App.NewDraft(idea.Category); draft.Apply(idea); Window.EditReminder(null, draft); }, idea.Notes, idea.Title);
            (tap.Padding, tap.CornerRadius, tap.Background, tap.BorderBrush, tap.BorderThickness) = (new(16, 14), new(14), Ui.CardFill, Ui.CardLine, new(1));
            return (Control)tap;
        })), Ui.Caption(L.T("Press an idea to change it before you add it.")));
    }

    void Search(object? sender, TextChangedEventArgs e) { search = box.Text ?? ""; Fill(); }

    void Fill()
    {
        var shown = Mine.Where(r => r.Title.Contains(search, StringComparison.CurrentCultureIgnoreCase) || r.Notes.Contains(search, StringComparison.CurrentCultureIgnoreCase)).OrderBy(r => r.Who()).ThenBy(r => r.Schedule.FirstMinute).ToList();
        list!.Children.Clear();
        if (shown.Count == 0) { list.Children.Add(search == "" ? Ui.Empty(Symbol.Alert, L.T("No reminders yet"), L.T("Add one, or start from an idea.")) : Ui.Empty(Symbol.Search, L.T("No matches"), L.T("Try a different search."))); return; }
        list.Children.Add(Columns(new(), new(), Ui.Caption(L.T("When in the day")), new(), 30));
        foreach (var reminder in shown) list.Children.AddRange([Ui.Line(), Row(reminder)]);
    }

    /// <summary>The same columns for every row, with the times left out where there's no room.</summary>
    Grid Columns(Control icon, Control words, Control times, Control right, double height)
    {
        var grid = new Grid { ColumnDefinitions = new(IsWide ? "38,*,230,112" : "38,*,150,112"), Height = height };
        foreach (var (control, i) in new[] { icon, words, times, right }.Select((c, i) => (c, i))) { Grid.SetColumn(control, i); grid.Children.Add(control); }
        return grid;
    }

    Control Row(Reminder reminder)
    {
        void Edit() => Window.EditReminder(reminder, new(reminder));
        IEnumerable<Ui.MenuEntry> Entries() =>
        [
            new(L.T("Edit…"), Edit, Symbol.Edit), new(L.T("Duplicate"), () => App.Duplicate(reminder), Symbol.Copy), new(L.T("Show the card now"), () => App.ShowNow(reminder), Symbol.Play), Ui.MenuEntry.Divider,
            new(L.T("Delete…"), () => Window.Confirm(L.T("Delete “%@”?", reminder.Title), L.T("It won't remind you again."), L.T("Delete Reminder"), () => App.Delete(reminder)), Symbol.Delete, true),
        ];
        var dim = reminder.IsEnabled ? 1 : 0.45;
        var icon = Pictures.Icon(reminder.Who(), 2, dim);
        icon.HorizontalAlignment = HorizontalAlignment.Left;
        var words = Ui.Tap(Ui.Col(1, Ui.Head(reminder.Title), Ui.Row(6, Ui.Caption(reminder.Schedule.Summary()), reminder.WaitsForAnswer ? Tip(Ui.Icon(Symbol.Pin, 13, Ui.Secondary), L.T("Waits until you answer")) : null)), Edit, name: $"{L.T("Edit")}: {reminder.Title}");
        (words.Opacity, words.Margin) = (dim, new(0, 0, 12, 0));
        var times = new DayLine(reminder.Schedule.MinutesOfDay, Ui.Fill((uint)Sprites.Color(reminder.Who()))) { Opacity = dim, Margin = new(0, 0, 26, 0) };
        var right = Ui.Row(18, Ui.Switch(reminder.IsEnabled, on => App.Store.SetEnabled(reminder, on), reminder.Title), Ui.MenuButton(Symbol.MoreHorizontal, L.T("More actions for %@", reminder.Title), Entries));
        right.HorizontalAlignment = HorizontalAlignment.Right;
        var row = Columns(icon, words, times, right, 56);
        row.Background = Brushes.Transparent;
        return row.OnRightClick(Entries);
    }
    static Control Tip(Control control, string text) { ToolTip.SetTip(control, text); return control; }

    /// <summary>A day from 6 AM to midnight, with a square for each time.</summary>
    sealed class DayLine(IEnumerable<int> minutes, IBrush color) : Control
    {
        readonly List<int> times = [.. minutes];
        public override void Render(DrawingContext context)
        {
            var (width, middle) = (Bounds.Width, Math.Round(Bounds.Height / 2));
            context.FillRectangle(Ui.CardLine, new(0, middle - 1, width, 2));
            var step = times.Count > 1 ? (times[1] - times[0]) / 1080.0 * (width - 8) : 100;
            var size = step < 9 ? 4 : 7;
            foreach (var time in times) context.FillRectangle(color, new(Math.Round(Math.Clamp((time - 360) / 1080.0, 0, 1) * (width - size)), middle - size / 2.0, size, size));
        }
    }
}
