using Avalonia;
using Avalonia.Animation;
using Avalonia.Animation.Easings;
using Avalonia.Automation;
using Avalonia.Controls;
using Avalonia.Controls.Presenters;
using Avalonia.Controls.Primitives;
using Avalonia.Controls.Templates;
using Avalonia.Input;
using Avalonia.Layout;
using Avalonia.Media;
using Avalonia.Styling;
using DailyOS.Core;
using FluentIcons.Avalonia;
using FluentIcons.Common;

namespace DailyOS;

/// <summary>DailyOS's look: colours for light and dark, and small builders for the pieces every screen uses.</summary>
public static class Ui
{
    /// <summary>Set before views are built; they're built again when the theme changes.</summary>
    public static bool Dark { get; set; }

    public static Color Hex(uint rgb, double alpha = 1) => Color.FromArgb((byte)(alpha * 255), (byte)(rgb >> 16), (byte)(rgb >> 8), (byte)rgb);
    public static IBrush Fill(uint rgb, double alpha = 1) => new SolidColorBrush(Hex(rgb, alpha));
    public static IBrush Fill(Color color, double alpha = 1) => new SolidColorBrush(Color.FromArgb((byte)(color.A * alpha), color.R, color.G, color.B));

    public static Color Accent => Dark ? Hex(0x3DB8CC) : Hex(0x1D7D8F);
    public static IBrush AccentFill => Fill(Accent);
    public static IBrush OnAccent => Dark ? Fill(0x0D0D0D) : Brushes.White;
    public static IBrush Primary => Dark ? Fill(0xFFFFFF, 0.92) : Fill(0x000000, 0.88);
    public static IBrush Secondary => Dark ? Fill(0xFFFFFF, 0.6) : Fill(0x000000, 0.56);
    public static IBrush Tertiary => Dark ? Fill(0xFFFFFF, 0.36) : Fill(0x000000, 0.36);
    public static IBrush Page => Dark ? Fill(0x1E1E20) : Fill(0xF9F9FA);
    public static IBrush Sidebar => Dark ? Fill(0x161618) : Fill(0xF0F1F3);
    public static IBrush CardFill => Dark ? Fill(0x29292B) : Brushes.White;
    public static IBrush CardLine => Dark ? Fill(0xFFFFFF, 0.08) : Fill(0x000000, 0.08);
    public static IBrush Subtle => Dark ? Fill(0xFFFFFF, 0.07) : Fill(0x000000, 0.045);
    public static IBrush Orange => Dark ? Fill(0xFF9F0A) : Fill(0xC25E00);
    public static IBrush Green => Dark ? Fill(0x30D158) : Fill(0x1E8E3E);
    public static IBrush Red => Dark ? Fill(0xFF6961) : Fill(0xC4281C);

    /// <summary>The same in light and dark, as icon tiles are.</summary>
    public static Color Of(ReminderCategory category) => category switch
    {
        ReminderCategory.Hydration => Hex(0x007AFF), ReminderCategory.EyeCare => Hex(0x1FA8DC), ReminderCategory.PhysicalHealth => Hex(0xFF9500),
        ReminderCategory.Nutrition => Hex(0x2FBF55), ReminderCategory.Sleep => Hex(0x5856D6), ReminderCategory.PersonalCare => Hex(0xFF2D55),
        ReminderCategory.Productivity => Hex(0xAF52DE), _ => Hex(0x00B8B0),
    };

    public static Color Of(HabitColor color) => color switch
    {
        HabitColor.Blue => Hex(0x007AFF), HabitColor.Teal => Hex(0x30A5BC), HabitColor.Green => Hex(0x2FBF55), HabitColor.Mint => Hex(0x00B8B0), HabitColor.Orange => Hex(0xFF9500),
        HabitColor.Red => Hex(0xFF3B30), HabitColor.Pink => Hex(0xFF2D55), HabitColor.Purple => Hex(0xAF52DE), HabitColor.Indigo => Hex(0x5856D6), _ => Hex(0xDDA800),
    };

    public static Symbol IconOf(ReminderCategory category) => category switch
    {
        ReminderCategory.Hydration => Symbol.Drop, ReminderCategory.EyeCare => Symbol.Eye, ReminderCategory.PhysicalHealth => Symbol.PersonWalking,
        ReminderCategory.Nutrition => Symbol.Food, ReminderCategory.Sleep => Symbol.WeatherMoon, ReminderCategory.PersonalCare => Symbol.Sparkle,
        ReminderCategory.Productivity => Symbol.Briefcase, _ => Symbol.Brain,
    };

    /// <summary>A habit's icon is stored by the Mac app's name for it.</summary>
    public static Symbol IconOf(string macName) => macName switch
    {
        "drop.fill" => Symbol.Drop, "figure.walk" => Symbol.PersonWalking, "figure.run" => Symbol.PersonRunning, "dumbbell.fill" => Symbol.Dumbbell,
        "bicycle" => Symbol.VehicleBicycle, "figure.mind.and.body" => Symbol.PersonHeart, "heart.fill" => Symbol.Heart, "bed.double.fill" => Symbol.Bed,
        "moon.stars.fill" => Symbol.WeatherMoon, "sun.max.fill" => Symbol.WeatherSunny, "leaf.fill" => Symbol.LeafOne, "carrot.fill" => Symbol.FoodCarrot,
        "fork.knife" => Symbol.Food, "cup.and.saucer.fill" => Symbol.DrinkCoffee, "pills.fill" => Symbol.Pill, "book.fill" => Symbol.BookOpen, "pencil" => Symbol.Edit,
        "music.note" => Symbol.MusicNote2, "brain.head.profile" => Symbol.Brain, "eye.fill" => Symbol.Eye, "sparkles" => Symbol.Sparkle, "timer" => Symbol.Timer,
        "hand.raised.fill" => Symbol.HandRight, _ => Symbol.Checkmark,
    };

    // Text and layout

    public static TextBlock Text(string text, double size = 14, FontWeight weight = FontWeight.Normal, IBrush? color = null, bool wrap = false, int lines = 0) => new()
    {
        Text = text, FontSize = size, FontWeight = weight, Foreground = color ?? Primary, VerticalAlignment = VerticalAlignment.Center,
        TextWrapping = wrap ? TextWrapping.Wrap : TextWrapping.NoWrap, TextTrimming = TextTrimming.CharacterEllipsis, MaxLines = lines,
    };
    public static TextBlock Caption(string text, IBrush? color = null, bool wrap = false) => Text(text, 12, color: color ?? Secondary, wrap: wrap);
    public static TextBlock Head(string text, double size = 14, bool wrap = false) => Text(text, size, FontWeight.SemiBold, wrap: wrap);

    /// <summary>A control can be in one place only. A piece that outlives what was around it leaves its old place first.</summary>
    public static T Free<T>(this T control) where T : Control
    {
        switch (control.Parent)
        {
            case Panel panel: panel.Children.Remove(control); break;
            case Decorator box: box.Child = null; break;
            case ContentControl box: box.Content = null; break;
        }
        return control;
    }

    static T With<T>(this T panel, IEnumerable<Control?> children) where T : Panel { foreach (var child in children) if (child is not null) panel.Children.Add(child.Free()); return panel; }
    public static StackPanel Row(double gap, params Control?[] children) => new StackPanel { Orientation = Orientation.Horizontal, Spacing = gap, VerticalAlignment = VerticalAlignment.Center }.With(children);
    public static StackPanel Col(double gap, params Control?[] children) => new StackPanel { Spacing = gap }.With(children);

    /// <summary>One piece that takes the space left over, with others at its sides.</summary>
    public static Grid Bar(Control? left, Control middle, Control? right, double gap = 12)
    {
        var grid = new Grid { ColumnDefinitions = new("Auto,*,Auto"), VerticalAlignment = VerticalAlignment.Center };
        if (left is not null) { left.Margin = new(0, 0, gap, 0); grid.Children.Add(left.Free()); }
        if (middle is StackPanel) middle.VerticalAlignment = VerticalAlignment.Center;
        Grid.SetColumn(middle, 1);
        grid.Children.Add(middle.Free());
        if (right is not null) { right.Margin = new(gap + right.Margin.Left, 0, right.Margin.Right, 0); Grid.SetColumn(right, 2); grid.Children.Add(right.Free()); }
        return grid;
    }

    /// <summary>Equal columns.</summary>
    public static Grid Columns(double gap, IReadOnlyList<Control> children)
    {
        var grid = new Grid { ColumnSpacing = gap };
        for (var i = 0; i < children.Count; i++) { grid.ColumnDefinitions.Add(new(GridLength.Star)); Grid.SetColumn(children[i], i); grid.Children.Add(children[i].Free()); }
        return grid;
    }

    /// <summary>As many equal columns as fit, each at least `minimum` wide.</summary>
    public static Tiles Tiled(double minimum, double gap, IEnumerable<Control> children)
    { var tiles = new Tiles { Minimum = minimum, Gap = gap }; tiles.Children.AddRange(children.Select(Free)); return tiles; }

    public static Border Card(Control child, double padding = 18) => new() { Background = CardFill, BorderBrush = CardLine, BorderThickness = new(1), CornerRadius = new(12), Padding = new(padding), Child = child.Free() };
    public static Border Line() => new() { Height = 1, Background = CardLine };
    public static Control Gap(double size) => new Border { Width = size, Height = size };

    public static Control Section(string title, string? subtitle = null, Control? right = null) =>
        Bar(null, Col(2, Head(title, 15), subtitle is null ? null : Caption(subtitle)), right);

    public static Control Header(string title, string subtitle, Control? right = null, string? eyebrow = null) =>
        Bar(null, Col(4, eyebrow is null ? null : Text(eyebrow.ToUpper(L.Culture), 12, FontWeight.SemiBold, Secondary), Text(title, 28, FontWeight.Bold), Text(subtitle, 14, color: Secondary, wrap: true)), right);

    public static Control Empty(Symbol symbol, string title, string? message = null, Control? action = null)
    {
        var column = Col(8, Icon(symbol, 28, Tertiary), Head(title), message is null ? null : Caption(message, wrap: true), action);
        foreach (var child in column.Children) child.HorizontalAlignment = HorizontalAlignment.Center;
        if (message is not null) ((TextBlock)column.Children[2]).TextAlignment = TextAlignment.Center;
        column.Margin = new(12, 24);
        return column;
    }

    // Icons

    public static SymbolIcon Icon(Symbol symbol, double size = 16, IBrush? color = null, bool filled = false) => new()
    { Symbol = symbol, FontSize = size, Foreground = color ?? Primary, IconVariant = filled || symbol is Symbol.Add or Symbol.Subtract or Symbol.Dismiss or Symbol.Checkmark or Symbol.ChevronDown or Symbol.ChevronLeft or Symbol.ChevronRight ? IconVariant.Filled : IconVariant.Regular, VerticalAlignment = VerticalAlignment.Center, HorizontalAlignment = HorizontalAlignment.Center };

    /// <summary>A white icon on a solid rounded square, lit from above.</summary>
    public static Border Tile(Symbol symbol, Color tint, double size = 28)
    {
        static Color Mix(Color a, Color b, double t) => Color.FromRgb((byte)(a.R + (b.R - a.R) * t), (byte)(a.G + (b.G - a.G) * t), (byte)(a.B + (b.B - a.B) * t));
        return new()
        {
            Width = size, Height = size, CornerRadius = new(size * 0.25), VerticalAlignment = VerticalAlignment.Center, HorizontalAlignment = HorizontalAlignment.Left,
            Background = new LinearGradientBrush
            {
                StartPoint = new(0, 0, RelativeUnit.Relative), EndPoint = new(0, 1, RelativeUnit.Relative),
                GradientStops = { new(Mix(tint, Colors.White, 0.18), 0), new(tint, 0.5), new(Mix(tint, Colors.Black, 0.1), 1) },
            },
            Child = Icon(symbol, size * 0.6, Brushes.White, filled: true),
        };
    }
    public static Border Tile(ReminderCategory category, double size = 28) => Tile(IconOf(category), Of(category), size);
    public static Border Tile(Habit habit, double size = 28) => Tile(IconOf(habit.SymbolName), Of(habit.Tint), size);

    // Buttons

    public enum Kind { Primary, Secondary, Quiet, Danger }

    /// <summary>A button without the theme's look: a rounded box that dims when pointed at or pressed.</summary>
    static readonly ControlTheme plain = MakePlain();
    static ControlTheme MakePlain()
    {
        Style State(string name, double opacity) => new(x => x.Nesting().Class(name)) { Setters = { new Setter(Visual.OpacityProperty, opacity) } };
        return new(typeof(Button))
        {
            Setters =
            {
                new Setter(InputElement.CursorProperty, new Cursor(StandardCursorType.Hand)),
                new Setter(TemplatedControl.TemplateProperty, new FuncControlTemplate<Button>((button, scope) => new Border
                {
                    [!Border.BackgroundProperty] = button[!TemplatedControl.BackgroundProperty], [!Border.CornerRadiusProperty] = button[!TemplatedControl.CornerRadiusProperty],
                    [!Border.BorderBrushProperty] = button[!TemplatedControl.BorderBrushProperty], [!Border.BorderThicknessProperty] = button[!TemplatedControl.BorderThicknessProperty],
                    Child = new ContentPresenter
                    {
                        Name = "PART_ContentPresenter", [!ContentPresenter.ContentProperty] = button[!ContentControl.ContentProperty], [!ContentPresenter.PaddingProperty] = button[!TemplatedControl.PaddingProperty],
                        [!ContentPresenter.HorizontalContentAlignmentProperty] = button[!ContentControl.HorizontalContentAlignmentProperty], [!ContentPresenter.VerticalContentAlignmentProperty] = button[!ContentControl.VerticalContentAlignmentProperty],
                    }.RegisterInNameScope(scope),
                })),
            },
            Children = { State(":pointerover", 0.86), State(":pressed", 0.65), State(":disabled", 0.4) },
        };
    }

    /// <summary>Anything can be a button; `name` is what a screen reader says.</summary>
    public static Button Tap(Control content, Action action, string? tip = null, string? name = null)
    {
        var button = new Button { Theme = plain, Content = content, Background = Brushes.Transparent, HorizontalContentAlignment = HorizontalAlignment.Stretch, VerticalContentAlignment = VerticalAlignment.Center };
        button.Click += (_, e) => { e.Handled = true; action(); };
        if (tip is not null) ToolTip.SetTip(button, tip);
        if ((name ?? tip) is { } label) AutomationProperties.SetName(button, label);
        return button;
    }

    public static Button Button(string text, Action action, Kind kind = Kind.Secondary, Symbol? icon = null, double height = 32, bool fill = false)
    {
        var color = kind switch { Kind.Primary => OnAccent, Kind.Danger => Red, _ => Primary };
        var label = Text(text, height >= 40 ? 15 : 13, kind == Kind.Primary ? FontWeight.SemiBold : FontWeight.Medium, color);
        var button = Tap(icon is { } symbol ? Row(7, Icon(symbol, 15, color, kind == Kind.Primary), label) : label, action, name: text);
        (button.Height, button.CornerRadius, button.Padding) = (height, new(height / 2), new(kind == Kind.Quiet ? 10 : 16, 0));
        button.Background = kind switch { Kind.Primary => AccentFill, Kind.Quiet => Brushes.Transparent, _ => Subtle };
        button.HorizontalContentAlignment = HorizontalAlignment.Center;
        button.HorizontalAlignment = fill ? HorizontalAlignment.Stretch : HorizontalAlignment.Left;
        button.VerticalAlignment = VerticalAlignment.Center;
        return button;
    }

    public static Button IconButton(Symbol symbol, string tip, Action action, double size = 28, IBrush? color = null, bool filled = false)
    {
        var button = Tap(Icon(symbol, size * 0.57, color ?? Secondary, filled), action, tip);
        (button.Width, button.Height, button.CornerRadius, button.HorizontalContentAlignment, button.VerticalAlignment) = (size, size, new(size / 2), HorizontalAlignment.Center, VerticalAlignment.Center);
        button.PointerEntered += (_, _) => button.Background = Subtle;
        button.PointerExited += (_, _) => button.Background = Brushes.Transparent;
        return button;
    }

    /// <summary>The circle that marks something done.</summary>
    public static Button Check(bool done, Color tint, Action action) =>
        IconButton(done ? Symbol.CheckmarkCircle : Symbol.Circle, done ? L.T("Mark as not done") : L.T("Mark as done"), action, 32, done ? Fill(tint) : Tertiary, done);

    public sealed record MenuEntry(string Text, Action? Action = null, Symbol? Icon = null, bool Danger = false) { public static readonly MenuEntry Divider = new("-"); }

    /// <summary>The menu made last, for tests to choose from.</summary>
    public static MenuFlyout? LastMenu { get; private set; }

    public static MenuFlyout Menu(IEnumerable<MenuEntry> entries)
    {
        var menu = LastMenu = new MenuFlyout { Placement = PlacementMode.BottomEdgeAlignedRight };
        foreach (var entry in entries)
        {
            if (entry == MenuEntry.Divider) { if (menu.Items.Count > 0) menu.Items.Add(new Separator()); continue; }
            var item = new MenuItem { Header = entry.Text, IsEnabled = entry.Action is not null, Icon = entry.Icon is { } icon ? Icon(icon, 15, entry.Danger ? Red : Primary) : null };
            if (entry.Danger) item.Foreground = Red;
            item.Click += (_, _) => entry.Action?.Invoke();
            menu.Items.Add(item);
        }
        return menu;
    }

    public static Button MenuButton(Symbol symbol, string tip, Func<IEnumerable<MenuEntry>> entries, double size = 28)
    {
        Button button = null!;
        button = IconButton(symbol, tip, () => Menu(entries()).ShowAt(button), size);
        return button;
    }

    public static T OnRightClick<T>(this T control, Func<IEnumerable<MenuEntry>> entries) where T : Control
    { control.PointerReleased += (_, e) => { if (e.InitialPressMouseButton == MouseButton.Right) { e.Handled = true; Menu(entries()).ShowAt(control, showAtPointer: true); } }; return control; }

    /// <summary>A choice between a few options, side by side.</summary>
    public static Control Segments<T>(IEnumerable<(T Value, string Title)> options, T selected, Action<T> choose) where T : notnull
    {
        var row = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 2 };
        foreach (var (value, title) in options)
        {
            var isOn = value.Equals(selected);
            var button = Tap(Text(title, 13, isOn ? FontWeight.SemiBold : FontWeight.Normal), () => choose(value), name: title);
            (button.Height, button.CornerRadius, button.Padding, button.Background) = (28, new(7), new(14, 0), isOn ? (Dark ? Fill(0xFFFFFF, 0.16) : Brushes.White) : Brushes.Transparent);
            if (isOn && !Dark) (button.BorderBrush, button.BorderThickness) = (CardLine, new(1));
            row.Children.Add(button);
        }
        return new Border { Background = Subtle, CornerRadius = new(9), Padding = new(2), Child = row, HorizontalAlignment = HorizontalAlignment.Left, VerticalAlignment = VerticalAlignment.Center };
    }

    public static Control Chip(string title, int count, bool selected, Action action, Color? tint = null, Symbol? icon = null)
    {
        var color = selected ? OnAccent : Primary;
        var button = Tap(Row(6, icon is { } symbol ? Icon(symbol, 13, selected ? color : Fill(tint ?? Accent), true) : null, Text(title, 13, FontWeight.Medium, color), Text(L.N(count), 13, color: selected ? color : Secondary)), action, name: title);
        (button.Height, button.CornerRadius, button.Padding, button.Background) = (30, new(15), new(12, 0), selected ? AccentFill : Subtle);
        return button;
    }

    public static ToggleSwitch Switch(bool on, Action<bool> changed, string? name = null)
    {
        var toggle = new ToggleSwitch { IsChecked = on, OnContent = null, OffContent = null, MinWidth = 0, Margin = new(0, 0, -12, 0), VerticalAlignment = VerticalAlignment.Center, HorizontalAlignment = HorizontalAlignment.Right };
        toggle.IsCheckedChanged += (_, _) => changed(toggle.IsChecked == true);
        if (name is not null) AutomationProperties.SetName(toggle, name);
        return toggle;
    }

    public static ComboBox Pick<T>(IReadOnlyList<(T Value, string Title)> options, T selected, Action<T> changed, string? name = null) where T : notnull
    {
        var box = new ComboBox { ItemsSource = options.Select(o => o.Title).ToList(), SelectedIndex = options.ToList().FindIndex(o => o.Value.Equals(selected)), MinWidth = 150, HorizontalAlignment = HorizontalAlignment.Right, VerticalAlignment = VerticalAlignment.Center, CornerRadius = new(7) };
        box.SelectionChanged += (_, _) => { if (box.SelectedIndex >= 0) changed(options[box.SelectedIndex].Value); };
        if (name is not null) AutomationProperties.SetName(box, name);
        return box;
    }

    public static TimePicker Clock(int minute, Action<int> changed, string? name = null)
    {
        var is24 = L.Culture.DateTimeFormat.ShortTimePattern.Contains('H');
        var picker = new TimePicker { SelectedTime = TimeSpan.FromMinutes(minute), ClockIdentifier = is24 ? "24HourClock" : "12HourClock", HorizontalAlignment = HorizontalAlignment.Right, VerticalAlignment = VerticalAlignment.Center, MinWidth = 0, Width = is24 ? 150 : 200 };
        picker.SelectedTimeChanged += (_, e) => { if (e.NewTime is { } time) changed((int)time.TotalMinutes); };
        if (name is not null) AutomationProperties.SetName(picker, name);
        return picker;
    }

    public static Control Weekdays(IReadOnlySet<int> selected, Action<HashSet<int>> changed)
    {
        var days = selected.ToHashSet();
        var row = Row(5);
        void Fill()
        {
            row.Children.Clear();
            foreach (var day in Cal.OrderedWeekdays(Fmt.FirstWeekday))
            {
                var on = days.Contains(day);
                var button = Tap(Text(Fmt.WeekdayLetter(day), 12, FontWeight.SemiBold, on ? OnAccent : Primary), () => { if (!days.Remove(day)) days.Add(day); Fill(); changed(days); }, Fmt.WeekdayName(day, brief: false));
                (button.Width, button.Height, button.CornerRadius, button.Background, button.HorizontalContentAlignment) = (30, 30, new(15), on ? AccentFill : Subtle, HorizontalAlignment.Center);
                row.Children.Add(button);
            }
        }
        Fill();
        return row;
    }

    /// <summary>Fades and slides a control into place.</summary>
    public static void Enter(Control control, Vector from, double seconds = 0.35)
    {
        control.Opacity = 0;
        var move = new TranslateTransform(from.X, from.Y);
        control.RenderTransform = move;
        var animation = new Animation
        {
            Duration = TimeSpan.FromSeconds(seconds), Easing = new CubicEaseOut(), FillMode = FillMode.Forward,
            Children =
            {
                new KeyFrame { Cue = new(0), Setters = { new Setter(Visual.OpacityProperty, 0.0), new Setter(TranslateTransform.XProperty, from.X), new Setter(TranslateTransform.YProperty, from.Y) } },
                new KeyFrame { Cue = new(1), Setters = { new Setter(Visual.OpacityProperty, 1.0), new Setter(TranslateTransform.XProperty, 0.0), new Setter(TranslateTransform.YProperty, 0.0) } },
            },
        };
        _ = Finish();
        async Task Finish() { await animation.RunAsync(control); control.Opacity = 1; control.RenderTransform = null; }
    }
}

/// <summary>Equal columns that wrap to as many rows as needed.</summary>
public sealed class Tiles : Panel
{
    public double Minimum { get; init; } = 200;
    public double Gap { get; init; } = 12;
    int ColumnsIn(double width) => double.IsInfinity(width) ? Children.Count : Math.Clamp((int)((width + Gap) / (Minimum + Gap)), 1, Math.Max(Children.Count, 1));

    IEnumerable<Rect> Layout(double width, Func<Control, double, double> height)
    {
        var columns = ColumnsIn(width);
        var cell = (width - Gap * (columns - 1)) / columns;
        double top = 0;
        for (var row = 0; row * columns < Children.Count; row++)
        {
            var controls = Children.Skip(row * columns).Take(columns).ToList();
            var tallest = controls.Max(c => height(c, cell));
            for (var i = 0; i < controls.Count; i++) yield return new(i * (cell + Gap), top, cell, tallest);
            top += tallest + Gap;
        }
    }

    protected override Size MeasureOverride(Size available)
    {
        var width = double.IsInfinity(available.Width) ? Minimum * Children.Count : available.Width;
        var cells = Layout(width, (child, cell) => { child.Measure(new(cell, double.PositiveInfinity)); return child.DesiredSize.Height; }).ToList();
        return new(width, cells.Count == 0 ? 0 : cells.Max(c => c.Bottom));
    }

    protected override Size ArrangeOverride(Size size)
    {
        foreach (var (child, cell) in Children.Zip(Layout(size.Width, (child, _) => child.DesiredSize.Height).ToList())) child.Arrange(cell);
        return size;
    }
}

/// <summary>A ring that fills clockwise from the top.</summary>
public sealed class Ring : Control
{
    public double Progress { get; init; }
    public double Thickness { get; init; } = 6;
    public Color Tint { get; init; } = Ui.Accent;

    public static void Draw(DrawingContext context, Rect bounds, double progress, double thickness, IBrush track, IBrush fill)
    {
        var radius = Math.Min(bounds.Width, bounds.Height) / 2 - thickness / 2;
        var center = bounds.Center;
        context.DrawEllipse(null, new Pen(track, thickness), center, radius, radius);
        if (progress <= 0) return;
        var pen = new Pen(fill, thickness, lineCap: PenLineCap.Round);
        if (progress >= 0.999) { context.DrawEllipse(null, pen, center, radius, radius); return; }
        var angle = progress * 2 * Math.PI;
        var arc = new StreamGeometry();
        using (var path = arc.Open())
        {
            path.BeginFigure(new(center.X, center.Y - radius), false);
            path.ArcTo(new(center.X + radius * Math.Sin(angle), center.Y - radius * Math.Cos(angle)), new(radius, radius), 0, progress > 0.5, SweepDirection.Clockwise);
            path.EndFigure(false);
        }
        context.DrawGeometry(null, pen, arc);
    }

    public override void Render(DrawingContext context) => Draw(context, new(Bounds.Size), Progress, Thickness, Ui.Fill(Tint, 0.16), Ui.Fill(Tint));

    public static Panel With(double progress, double size, double thickness, Color tint, Control? label) => new()
    {
        Width = size, Height = size, VerticalAlignment = VerticalAlignment.Center,
        Children = { new Ring { Progress = progress, Thickness = thickness, Tint = tint }, label is null ? new Panel() : Centered(label) },
    };
    static Control Centered(Control control) { control.HorizontalAlignment = HorizontalAlignment.Center; control.VerticalAlignment = VerticalAlignment.Center; return control; }
}

/// <summary>White at the top (near black in dark mode), with colour rising from the bottom edge
/// and a fine dot texture over both: DailyOS's popup look.</summary>
public sealed class Glow : Control
{
    public required Color Main { get; init; }
    public required Color Edge { get; init; }
    public static readonly StyledProperty<double> IntensityProperty = AvaloniaProperty.Register<Glow, double>(nameof(Intensity), 1);
    public double Intensity { get => GetValue(IntensityProperty); set => SetValue(IntensityProperty, value); }
    static Glow() => AffectsRender<Glow>(IntensityProperty);

    public static Glow For(ReminderCategory category, double intensity = 1) => new()
    {
        Main = Ui.Of(category), Intensity = intensity,
        Edge = category switch
        {
            ReminderCategory.Hydration => Ui.Hex(0x32ADE6), ReminderCategory.EyeCare => Ui.Hex(0x00C7BE), ReminderCategory.PhysicalHealth => Ui.Hex(0xFFCC00), ReminderCategory.Nutrition => Ui.Hex(0xFFCC00),
            ReminderCategory.Sleep => Ui.Hex(0xAF52DE), ReminderCategory.PersonalCare => Ui.Hex(0xFF9500), ReminderCategory.Productivity => Ui.Hex(0xFF2D55), _ => Ui.Hex(0x32ADE6),
        },
    };
    public static Glow Brand(double intensity = 1) => new() { Main = Ui.Hex(0x1D9DB0), Edge = Ui.Hex(0x00C7BE), Intensity = intensity };

    public override void Render(DrawingContext context)
    {
        var area = new Rect(Bounds.Size);
        var dark = Ui.Dark;
        context.FillRectangle(dark ? Ui.Fill(0x161616) : Brushes.White, area);
        Color A(Color color, double alpha) => Color.FromArgb((byte)(Math.Clamp(alpha * Intensity, 0, 1) * 255), color.R, color.G, color.B);
        context.FillRectangle(new LinearGradientBrush
        {
            StartPoint = new(0, 0, RelativeUnit.Relative), EndPoint = new(0, 1, RelativeUnit.Relative),
            GradientStops = { new(A(Main, 0), 0.2), new(A(Main, dark ? 0.22 : 0.12), 0.5), new(A(Main, dark ? 0.72 : 0.42), 0.82), new(A(Main, dark ? 0.92 : 0.62), 1) },
        }, area);
        context.FillRectangle(new RadialGradientBrush
        {
            Center = new(0.5, 1, RelativeUnit.Relative), GradientOrigin = new(0.5, 1, RelativeUnit.Relative),
            RadiusX = new(0.58, RelativeUnit.Relative), RadiusY = new(0.3 + 0.35 * Intensity, RelativeUnit.Relative), GradientStops = { new(A(Edge, dark ? 0.92 : 0.78), 0), new(A(Edge, 0), 1) },
        }, area);
        // Dots in patches of varying strength. The pattern is fixed, so it doesn't shimmer.
        var step = area.Width > 900 ? 9.0 : 5;
        double[] strengths = dark ? [0.05, 0.10, 0.16, 0.24] : [0.04, 0.07, 0.11, 0.16];
        var brushes = strengths.Select(s => Ui.Fill(dark ? 0xFFFFFFu : 0u, s)).ToArray();
        for (var row = 0; row * step < area.Height; row++)
            for (var column = 0; column * step < area.Width; column++)
            {
                var hash = unchecked((uint)(column / 5) * 73856093u ^ (uint)(row / 5) * 19349663u);
                context.FillRectangle(brushes[(hash >> 5) % 4], new(column * step + step / 2 - 0.6, row * step + step / 2 - 0.6, 1.2, 1.2));
            }
    }

    /// <summary>A rounded card with content over the glow.</summary>
    public static Border Card(Glow glow, Control content, double radius, double padding) => new()
    {
        CornerRadius = new(radius), ClipToBounds = true, BorderBrush = Ui.CardLine, BorderThickness = new(1),
        Child = new Panel { Children = { glow, new Border { Padding = new(padding), Child = content } } },
    };
}
