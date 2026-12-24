using System.Drawing.Drawing2D;
using System.Numerics;
using Vortice.Direct2D1;
using Color = System.Drawing.Color;

namespace ChristmasSnow;

/// <summary>A string of twinkling bulbs along the top of a screen.</summary>
internal sealed class LightString : IDisposable
{
    private static readonly Color[] Colors =
    [
        Color.FromArgb(255, 46, 51),   // red
        Color.FromArgb(255, 194, 51),  // gold
        Color.FromArgb(51, 217, 102),  // green
        Color.FromArgb(77, 89, 255),   // purple
        Color.FromArgb(255, 115, 191), // pink
    ];
    private static readonly Color WireColor = Color.FromArgb(18, 64, 36);
    /// <summary>Large enough to read as closer than the nearest flakes.</summary>
    private const float BulbScale = 1.4f;
    private const float BulbWidth = 64, BulbHeight = 72, SocketTop = 14;
    private const int BulbsPerSwag = 5;

    private readonly record struct Bulb(Vector2 Position, float Tilt, int Color, double Period, double Phase);

    private readonly List<Bulb> bulbs = [];
    private readonly ID2D1Bitmap1[] off, on;
    private readonly ID2D1PathGeometry1 wire;
    private readonly ID2D1SolidColorBrush wireBrush;
    private readonly float scale;
    private double clock;

    public LightString(ID2D1Factory1 factory, ID2D1DeviceContext context, float width, float scale)
    {
        this.scale = scale;
        off = Colors.Select(c => MakeBulb(context, c, false)).ToArray();
        on = Colors.Select(c => MakeBulb(context, c, true)).ToArray();
        wireBrush = context.CreateSolidColorBrush(new Vortice.Mathematics.Color4(WireColor.R / 255f, WireColor.G / 255f, WireColor.B / 255f));

        var swags = Math.Max(1, (int)MathF.Round(width / scale / 260));
        var swagWidth = width / swags;
        float WireY(float x)
        {
            var t = x / swagWidth % 1;
            return (2 + 26 * 4 * t * (1 - t)) * scale;
        }

        wire = factory.CreatePathGeometry();
        using (var sink = wire.Open())
        {
            sink.BeginFigure(new Vector2(0, WireY(0)), FigureBegin.Hollow);
            for (var x = 4f; x <= width + 4; x += 4) sink.AddLine(new Vector2(x, WireY(x)));
            sink.EndFigure(FigureEnd.Open);
            sink.Close();
        }
        for (var i = 0; i < swags * BulbsPerSwag; i++)
        {
            var x = (i + 0.5f) * swagWidth / BulbsPerSwag;
            bulbs.Add(new Bulb(new Vector2(x, WireY(x) - scale), Random.Shared.NextSingle() * 0.3f - 0.15f, i % Colors.Length,
                               2.5 + Random.Shared.NextDouble() * 2.5, Random.Shared.NextDouble() * 5));
        }
    }

    /// <param name="twinkle">Twinkle speed; 1 is normal.</param>
    public void Draw(ID2D1DeviceContext context, float opacity, double seconds, double twinkle)
    {
        clock += seconds * twinkle;
        if (opacity <= 0) return;
        wireBrush.Opacity = opacity;
        context.Transform = Matrix3x2.Identity;
        context.DrawGeometry(wire, wireBrush, 3.5f * scale);
        var size = scale * BulbScale;
        foreach (var bulb in bulbs)
        {
            // Hung from the socket, where the bulb meets the wire.
            context.Transform = Matrix3x2.CreateTranslation(-BulbWidth * size / 2, -SocketTop * size)
                                * Matrix3x2.CreateRotation(bulb.Tilt) * Matrix3x2.CreateTranslation(bulb.Position);
            context.DrawBitmap(off[bulb.Color], opacity, BitmapInterpolationMode.Linear);
            context.DrawBitmap(on[bulb.Color], opacity * Brightness((clock + bulb.Phase) / bulb.Period % 1), BitmapInterpolationMode.Linear);
        }
        context.Transform = Matrix3x2.Identity;
    }

    /// <summary>Mostly on, with one slow fade down and back; never a hard flash.</summary>
    private static float Brightness(double t) => (float)(t switch
    {
        < 0.45 => 1,
        < 0.72 => 1 - 0.85 * (t - 0.45) / 0.27,
        _ => 0.15 + 0.85 * (t - 0.72) / 0.28,
    });

    private ID2D1Bitmap1 MakeBulb(ID2D1DeviceContext context, Color color, bool lit)
    {
        var size = scale * BulbScale;
        using var bitmap = new Bitmap((int)MathF.Ceiling(BulbWidth * size), (int)MathF.Ceiling(BulbHeight * size),
                                      System.Drawing.Imaging.PixelFormat.Format32bppPArgb);
        using (var g = Graphics.FromImage(bitmap))
        {
            g.SmoothingMode = SmoothingMode.AntiAlias;
            g.ScaleTransform(size, size);
            if (lit)
                Glow(g, 32, 34, 32, [(0, Color.FromArgb(217, color)), (0.5f, Color.FromArgb(102, color)), (1, Color.FromArgb(0, color))]);

            using var glass = new GraphicsPath();
            glass.AddBezier(27, 21, 19, 30, 24, 44, 32, 49);
            glass.AddBezier(32, 49, 40, 44, 45, 30, 37, 21);
            glass.CloseFigure();
            using var body = new SolidBrush(lit ? color : Color.FromArgb(color.R * 45 / 100, color.G * 45 / 100, color.B * 45 / 100));
            g.FillPath(body, glass);
            if (lit)
            {
                g.SetClip(glass);
                Glow(g, 32, 32, 12, [(0, Color.FromArgb(242, 255, 255, 255)), (1, Color.FromArgb(0, 255, 255, 255))]);
                g.ResetClip();
            }
            using var cap = new SolidBrush(WireColor);
            g.FillRectangle(cap, 27, SocketTop, 10, 9);
        }
        return GraphicsDevice.Upload(context, bitmap);
    }

    private static void Glow(Graphics g, float x, float y, float radius, (float At, Color Color)[] stops)
    {
        using var circle = new GraphicsPath();
        circle.AddEllipse(x - radius, y - radius, radius * 2, radius * 2);
        using var brush = new PathGradientBrush(circle);
        // GDI+ measures from the edge inwards.
        brush.InterpolationColors = new ColorBlend
        {
            Positions = stops.Reverse().Select(s => 1 - s.At).ToArray(),
            Colors = stops.Reverse().Select(s => s.Color).ToArray(),
        };
        g.FillPath(brush, circle);
    }

    public void Dispose()
    {
        foreach (var b in off.Concat(on)) b.Dispose();
        wire.Dispose();
        wireBrush.Dispose();
    }
}
