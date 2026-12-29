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
using Dayglim.Core;
using FluentIcons.Avalonia;
using FluentIcons.Common;

namespace Dayglim;

/// <summary>Dayglim's look: colours for light and dark, and small builders for the pieces every screen uses.</summary>
public static class Ui
{
    /// <summary>Set before views are built; they're built again when the theme changes.</summary>
    public static bool Dark { get; set; }

    public static Color Hex(uint rgb, double alpha = 1) => Color.FromArgb((byte)(alpha * 255), (byte)(rgb >> 16), (byte)(rgb >> 8), (byte)rgb);
    public static IBrush Fill(uint rgb, double alpha = 1) => new SolidColorBrush(Hex(rgb, alpha));
    public static IBrush Fill(Color color, double alpha = 1) => new SolidColorBrush(Color.FromArgb((byte)(color.A * alpha), color.R, color.G, color.B));

    /// <summary>The words on buttons, and what's chosen among a few: the logo's Ink, white in dark mode.</summary>
    public static IBrush Ink => Dark ? Brushes.White : Fill(0x14203D);
    public static IBrush OnInk => Dark ? Fill(0x14203D) : Brushes.White;
    /// <summary>Links, and small signs that tell you something.</summary>
    public static IBrush Link => Dark ? Fill(0x7DB8FF) : Fill(0x1766DB);
    /// <summary>Rings, bars and lines that show how much.</summary>
    public static Color Chart => Dark ? Hex(0x4F9BFF) : Hex(0x2F86FF);
    public static IBrush ChartFill => Fill(Chart);
    /// <summary>Behind what's soft: a button beside the main one, a chosen tile.</summary>
    public static IBrush Soft => Back(Kind.Secondary, 0, Dark);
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
    /// <summary>A tick on a solid circle: alone it looks thin beside the other icons, which are solid.</summary>
    public static Border TickTile(Color tint, double size = 28)
    {
        var tile = Tile(Symbol.Checkmark, tint, size);
        tile.Child = new Panel
        {
            Width = size * 0.625, Height = size * 0.625, HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Center,
            Children = { new Border { Background = Brushes.White, CornerRadius = new(size) }, Icon(Symbol.Checkmark, size * 0.42, Fill(tint), filled: true) },
        };
        return tile;
    }
    public static Border Tile(ReminderCategory category, double size = 28) => Tile(IconOf(category), Of(category), size);
    public static Border Tile(Habit habit, double size = 28) => Tile(IconOf(habit.SymbolName), Of(habit.Tint), size);

    // Buttons

    /// <summary>The main one is yellow with dark words, in light and dark mode, and the same size everywhere; only cards
    /// made smaller or larger in Settings have it smaller or larger too. The ones beside it are soft, small and
    /// frequent ones are quiet, and what can't be taken back is red. The same as in the Mac app.</summary>
    public enum Kind { Primary, Secondary, Quiet, Danger }

    /// <summary>`step`: 0 at rest, 1 pointed at, 2 pressed.</summary>
    static IBrush Back(Kind kind, int step, bool dark) => kind switch
    {
        Kind.Primary => Fill(step switch { 0 => 0xFFC21Fu, 1 => 0xFFCF4Du, _ => 0xF2B200u }),
        Kind.Danger => dark ? Fill(0xFF6B5E, step switch { 0 => 0.18, 1 => 0.26, _ => 0.34 }) : Fill(step switch { 0 => 0xFDE8E6u, 1 => 0xFAD7D3u, _ => 0xF5C2BDu }),
        Kind.Quiet => Fill(dark ? 0xFFFFFFu : 0x14203Du, step switch { 0 => 0, 1 => 0.07, _ => 0.13 }),
        _ => dark ? Fill(0xFFFFFF, step switch { 0 => 0.13, 1 => 0.19, _ => 0.26 }) : Fill(0x14203D, step switch { 0 => 0.08, 1 => 0.13, _ => 0.19 }),
    };
    static IBrush Words(Kind kind, bool dark) => kind switch
    { Kind.Primary => Fill(0x14203D), Kind.Danger => dark ? Fill(0xFF9A91) : Fill(0xB3261E), _ => dark ? Brushes.White : Fill(0x14203D) };

    /// <summary>Of a main button, and of the ones beside it.</summary>
    public const double Tall = 36;
    public static double RadiusOf(double height) => Math.Min(height * 0.29, 14);

    /// <summary>A button without the theme's look: a rounded box that dims when pointed at or pressed, or has its own colours for that.</summary>
    static readonly ControlTheme plain = MakePlain(true), colored = MakePlain(false);
    static ControlTheme MakePlain(bool dims)
    {
        Style State(string name, double opacity) => new(x => x.Nesting().Class(name)) { Setters = { new Setter(Visual.OpacityProperty, opacity) } };
        return new(typeof(Button))
        {
            Setters =
            {
                new Setter(InputElement.CursorProperty, new Cursor(StandardCursorType.Hand)),
                new Setter(Control.FocusAdornerProperty, new FuncTemplate<Control>(() => new Border { Margin = new(-3), CornerRadius = new(12), BorderThickness = new(3), BorderBrush = Link })),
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
            Children = { State(":pointerover", dims ? 0.86 : 1), State(":pressed", dims ? 0.65 : 1), State(":disabled", 0.4) },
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

    /// <summary>Without a height, a main button is as tall as all of them and another one fits a row of Settings.
    /// `dark` is for a button on a dark picture, whatever the app's own mode.</summary>
    public static Button Button(string text, Action action, Kind kind = Kind.Secondary, Symbol? icon = null, double? tall = null, bool fill = false, bool? dark = null)
    {
        var height = tall ?? (kind == Kind.Primary ? Tall : 32);
        var isDark = dark ?? Dark;
        var color = Words(kind, isDark);
        var label = Text(text, height >= 40 ? 15 : 13, kind == Kind.Primary ? FontWeight.SemiBold : FontWeight.Medium, color);
        var button = Tap(icon is { } symbol ? Row(7, Icon(symbol, 15, color, kind == Kind.Primary), label) : label, action, name: text);
        (button.Height, button.CornerRadius, button.Padding) = (height, new(RadiusOf(height)), new(kind == Kind.Quiet ? 10 : height <= 30 ? 11 : 16, 0));
        Shade(button, step => Back(kind, step, isDark));
        button.HorizontalContentAlignment = HorizontalAlignment.Center;
        button.HorizontalAlignment = fill ? HorizontalAlignment.Stretch : HorizontalAlignment.Left;
        button.VerticalAlignment = VerticalAlignment.Center;
        return button;
    }

    // The same main button in square pixels, for the card that is all made of them

    static readonly FontFamily pixels = new("avares://Dayglim/Assets#Jersey 10");
    public static double PixelOf(double height) => Math.Round(height / 11);
    public static double PixelLabel(double height) => height * 0.62;
    /// <summary>Sets a text in the pixel font, if it has all of its letters.</summary>
    public static void InPixels(TextBlock text, double size)
    { if (PixelFont.CanWrite(text.Text ?? "")) (text.FontFamily, text.FontSize, text.FontWeight, text.LineHeight) = (pixels, size, FontWeight.Normal, size); }

    public static Button PixelButton(string text, Action action, double height)
    {
        var label = Text(text, height >= 40 ? 15 : 13, FontWeight.SemiBold, Words(Kind.Primary, Dark));
        InPixels(label, PixelLabel(height));
        label.HorizontalAlignment = HorizontalAlignment.Center;
        var box = new PixelBox { Pixel = PixelOf(height) };
        var button = Tap(new Panel { Children = { box, label } }, action, name: text);
        (button.Height, button.VerticalContentAlignment, button.HorizontalAlignment) = (height, VerticalAlignment.Stretch, HorizontalAlignment.Stretch);
        Shade(button, _ => Brushes.Transparent, step => box.Fill = Back(Kind.Primary, step, Dark));
        return button;
    }

    /// <summary>Gives a button its colours: at rest, pointed at and pressed. `also` is for what the button's own box doesn't paint.</summary>
    public static void Shade(Button button, Func<int, IBrush> back, Action<int>? also = null)
    {
        void Set(int step) { button.Background = back(step); also?.Invoke(step); }
        button.Theme = colored;
        Set(0);
        button.PropertyChanged += (_, e) =>
        { if (e.Property == InputElement.IsPointerOverProperty || e.Property == Avalonia.Controls.Button.IsPressedProperty) Set(button.IsPressed ? 2 : button.IsPointerOver ? 1 : 0); };
    }

    public static Button IconButton(Symbol symbol, string tip, Action action, double size = 28, IBrush? color = null, bool filled = false)
    {
        var button = Tap(Icon(symbol, size * 0.57, color ?? Secondary, filled), action, tip);
        (button.Width, button.Height, button.CornerRadius, button.HorizontalContentAlignment, button.VerticalAlignment) = (size, size, new(RadiusOf(size)), HorizontalAlignment.Center, VerticalAlignment.Center);
        var isDark = Dark;
        Shade(button, step => Back(Kind.Quiet, step, isDark));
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

    public static Border Radio(bool on) => new() { Width = 18, Height = 18, CornerRadius = new(9), BorderThickness = new(on ? 5.5 : 1.5), BorderBrush = on ? Ink : Tertiary };

    /// <summary>Makes a button one of a few large boxes to choose from.</summary>
    public static void Choice(Button box, bool on)
    {
        (box.Padding, box.CornerRadius, box.VerticalContentAlignment, box.VerticalAlignment, box.Background, box.BorderBrush, box.BorderThickness) = (new(16, 14), new(12), VerticalAlignment.Top, VerticalAlignment.Stretch, on ? Soft : CardFill, on ? Ink : CardLine, new(on ? 2 : 1));
        AutomationProperties.SetItemStatus(box, on ? L.T("Chosen") : "");
    }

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

    public static readonly IBrush On = Fill(0x2F9E57);
    public static ToggleSwitch Switch(bool on, Action<bool> changed, string? name = null)
    {
        var toggle = new ToggleSwitch { IsChecked = on, OnContent = null, OffContent = null, MinWidth = 0, Margin = new(0, 0, -12, 0), VerticalAlignment = VerticalAlignment.Center, HorizontalAlignment = HorizontalAlignment.Right };
        foreach (var state in new[] { "", "PointerOver", "Pressed" }) toggle.Resources["ToggleSwitchFillOn" + state] = toggle.Resources["ToggleSwitchStrokeOn" + state] = On;
        foreach (var state in new[] { "", "PointerOver", "Pressed" })
        {
            toggle.Resources["ToggleSwitchFillOff" + state] = toggle.Resources["ToggleSwitchStrokeOff" + state] = Dark ? Fill(0x5A5A62) : Fill(0xC4C4CC);
            toggle.Resources["ToggleSwitchKnobFillOff" + state] = Brushes.White;
        }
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
                var button = Tap(Text(Fmt.WeekdayLetter(day), 12, FontWeight.SemiBold, on ? OnInk : Ink), () => { if (!days.Remove(day)) days.Add(day); Fill(); changed(days); }, Fmt.WeekdayName(day, brief: false));
                (button.Width, button.Height, button.CornerRadius, button.Background, button.HorizontalContentAlignment) = (30, 30, new(15), on ? Ink : Soft, HorizontalAlignment.Center);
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

    /// <summary>Fades and slides a control away, and then does what comes after.</summary>
    public static async void Leave(Control control, Vector to, double seconds, Action then)
    {
        control.RenderTransform = new TranslateTransform();
        await new Animation
        {
            Duration = TimeSpan.FromSeconds(seconds), Easing = new CubicEaseIn(), FillMode = FillMode.Forward,
            Children = { new KeyFrame { Cue = new(1), Setters = { new Setter(Visual.OpacityProperty, 0.0), new Setter(TranslateTransform.XProperty, to.X), new Setter(TranslateTransform.YProperty, to.Y) } } },
        }.RunAsync(control);
        then();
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
    public Color Tint { get; init; } = Ui.Chart;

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
