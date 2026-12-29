using System.Runtime.InteropServices;
using Avalonia;
using Avalonia.Controls;
using Avalonia.Layout;
using Avalonia.Media;
using Avalonia.Media.Imaging;
using Avalonia.Platform;
using Avalonia.Threading;
using Dayglim.Core;

namespace Dayglim;

/// <summary>A picture made of square pixels. It fills its space, keeping its bottom edge, and moves
/// about twelve times a second while it plays and can be seen.</summary>
public sealed class PixelView : Control
{
    readonly Func<double, PixelArt> draw;
    readonly DispatcherTimer timer = new() { Interval = TimeSpan.FromMilliseconds(83) };
    WriteableBitmap? bitmap;
    bool plays;

    /// <summary>What to draw, `clock` seconds in.</summary>
    public PixelView(Func<double, PixelArt> draw, Func<double> clock)
    {
        (this.draw, Clock) = (draw, clock);
        timer.Tick += (_, _) => { if (CanBeSeen) Draw(); };
        Draw();
    }

    public Func<double> Clock { get; }
    /// <summary>Rests while its window is behind others, to spare the battery.</summary>
    public bool RestsInBackground { get; init; }
    public bool Plays { get => plays; set { plays = value; if (value && VisualRoot is not null) timer.Start(); else timer.Stop(); } }

    bool CanBeSeen => IsEffectivelyVisible && TopLevel.GetTopLevel(this) is not Window { WindowState: WindowState.Minimized } && (!RestsInBackground || TopLevel.GetTopLevel(this) is not Window { IsActive: false });

    protected override void OnAttachedToVisualTree(VisualTreeAttachmentEventArgs e) { base.OnAttachedToVisualTree(e); if (plays) timer.Start(); }
    protected override void OnDetachedFromVisualTree(VisualTreeAttachmentEventArgs e) { base.OnDetachedFromVisualTree(e); timer.Stop(); }

    public void Draw()
    {
        var art = draw(Clock());
        if (bitmap is null || bitmap.PixelSize != new PixelSize(art.Width, art.Height)) bitmap = Pictures.Bitmap(art); else Pictures.Copy(art, bitmap);
        InvalidateVisual();
    }

    public override void Render(DrawingContext context) { if (bitmap is not null) Pictures.Fill(context, this, bitmap); }
}

/// <summary>The friends and their landscapes, ready to put on a page.</summary>
public static class Pictures
{
    static readonly System.Diagnostics.Stopwatch since = System.Diagnostics.Stopwatch.StartNew();
    /// <summary>Seconds since Dayglim opened, so a view goes on where it was when its page is built again.</summary>
    public static double Clock() => 4 + since.Elapsed.TotalSeconds;

    public static WriteableBitmap Bitmap(PixelArt art)
    {
        var bitmap = new WriteableBitmap(new(art.Width, art.Height), new(96, 96), PixelFormat.Rgba8888, AlphaFormat.Unpremul);
        Copy(art, bitmap);
        return bitmap;
    }

    public static void Copy(PixelArt art, WriteableBitmap bitmap)
    {
        using var frame = bitmap.Lock();
        for (var y = 0; y < art.Height; y++) Marshal.Copy(art.Data, y * art.Width * 4, frame.Address + y * frame.RowBytes, art.Width * 4);
    }

    /// <summary>Covers a control with a picture. What doesn't fit is cut off at the top, and evenly at the sides or only at the right.</summary>
    public static void Fill(DrawingContext context, Control control, Bitmap bitmap, bool fromLeft = false)
    {
        var (size, space) = (bitmap.PixelSize, control.Bounds.Size);
        if (space.Width <= 0 || space.Height <= 0) return;
        var scale = Math.Max(space.Width / size.Width, space.Height / size.Height);
        double width = space.Width / scale, height = space.Height / scale;
        // Square pixels stay sharp, unless there are fewer on screen than in the picture.
        var sharp = scale * (TopLevel.GetTopLevel(control)?.RenderScaling ?? 1) >= 0.99;
        using (context.PushRenderOptions(new RenderOptions { BitmapInterpolationMode = sharp ? BitmapInterpolationMode.None : BitmapInterpolationMode.HighQuality }))
            context.DrawImage(bitmap, new(fromLeft ? 0 : (size.Width - width) / 2, size.Height - height, width, height), new(space));
    }

    sealed class Still(Bitmap bitmap, bool fromLeft = false) : Control { public override void Render(DrawingContext context) => Fill(context, this, bitmap, fromLeft); }

    static readonly Dictionary<(Friend, bool), Bitmap> kept = [];
    static Bitmap Keep(Friend friend, bool scene) => kept.TryGetValue((friend, scene), out var bitmap) ? bitmap : kept[(friend, scene)] = Bitmap(scene ? FriendScene.Draw(friend, null) : Sprites.Icon(friend));

    /// <summary>A friend alone, two dots of the screen for each of their pixels. They all stand on one line.</summary>
    public static Control Icon(Friend friend, double cell = 2, double opacity = 1) => new Still(Keep(friend, false))
    { Width = 12 * cell, Height = Sprites.Height(friend) * cell, Opacity = opacity, VerticalAlignment = VerticalAlignment.Center, HorizontalAlignment = HorizontalAlignment.Center };

    /// <summary>A friend standing still in their landscape, with rounded corners.</summary>
    public static Border Scene(Friend friend, double size, double radius = 8) => new()
    { Width = size, Height = size, CornerRadius = new(radius), ClipToBounds = true, VerticalAlignment = VerticalAlignment.Center, HorizontalAlignment = HorizontalAlignment.Left, Child = new Still(Keep(friend, true)) };

    public static Control Banner(Friend friend) => new Still(Bitmap(FriendScene.Banner(friend)), fromLeft: true);

    /// <summary>The view for this part of the day. While it's quiet, it rains. `sky` adds rows of open sky.</summary>
    public static PixelView View(AppState app, DayView view, Func<int>? sky = null) => new(t => Views.Draw(view, t, sky?.Invoke() ?? 0), Clock) { Plays = app.CanAnimate, RestsInBackground = true };

    static readonly string[] digits = ["01110 10001 10001 10001 10001 10001 01110", "00100 01100 00100 00100 00100 00100 01110", "01110 10001 00001 00110 01000 10000 11111", "11110 00001 00001 01110 00001 00001 11110", "00010 00110 01010 10010 11111 00010 00010",
        "11111 10000 11110 00001 00001 10001 01110", "00110 01000 10000 11110 10001 10001 01110", "11111 00001 00010 00100 01000 01000 01000", "01110 10001 10001 01110 10001 10001 01110", "01110 10001 10001 01111 00001 00010 01100"];

    /// <summary>A countdown such as 0:14, in square pixels.</summary>
    public static Control Digits(string text, double cell, IBrush color)
    {
        var canvas = new Canvas { Height = 7 * cell };
        double x = 0;
        foreach (var letter in text)
        {
            var rows = (letter == ':' ? "0 0 1 0 1 0 0" : digits[letter - '0']).Split(' ');
            for (var y = 0; y < 7; y++)
                for (var i = 0; i < rows[y].Length; i++)
                {
                    if (rows[y][i] == '0') continue;
                    var square = new Border { Width = cell, Height = cell, Background = color };
                    (square[Canvas.LeftProperty], square[Canvas.TopProperty]) = (x + i * cell, y * cell);
                    canvas.Children.Add(square);
                }
            x += (rows[0].Length + 1) * cell;
        }
        canvas.Width = x - cell;
        return canvas;
    }

    /// <summary>What the tray icon shows: whoever comes next, or Sleep on their own while nothing pops up.</summary>
    public static MemoryStream TrayImage(Friend friend, bool held, int size = 32)
    {
        const int cell = 8, side = 14 * cell;
        var icon = Sprites.Icon(friend);
        var big = new PixelArt(side, side);
        int left = cell, top = (14 - icon.Height) * cell / 2;
        for (var y = 0; y < icon.Height * cell; y++)
            for (var x = 0; x < 12 * cell; x++)
            {
                int from = (y / cell * 12 + x / cell) * 4, to = ((y + top) * side + x + left) * 4;
                Array.Copy(icon.Data, from, big.Data, to, 4);
                if (held) big.Data[to + 3] = (byte)(big.Data[to + 3] * 0.6);
            }
        using var source = Bitmap(big);
        using var target = new RenderTargetBitmap(new(size, size));
        using (var context = target.CreateDrawingContext())
        using (context.PushRenderOptions(new RenderOptions { BitmapInterpolationMode = BitmapInterpolationMode.HighQuality }))
            context.DrawImage(source, new(0, 0, side, side), new(0, 0, size, size));
        var file = new MemoryStream();
        target.Save(file, PngBitmapEncoderOptions.Default);
        file.Position = 0;
        return file;
    }
}
