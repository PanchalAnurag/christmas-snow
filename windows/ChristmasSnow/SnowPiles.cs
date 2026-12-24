using System.Numerics;
using SnowCore;
using Vortice.Direct2D1;
using Color4 = Vortice.Mathematics.Color4;

namespace ChristmasSnow;

/// <summary>Snow that slowly builds up along the top edges of windows and the taskbar.</summary>
internal sealed class SnowPiles(ID2D1Factory1 factory, ID2D1DeviceContext context, Box screen, float scale, double growSeconds) : IDisposable
{
    private sealed class Pile
    {
        public required ID2D1PathGeometry1 Shape;
        public required Ledge Ledge;
        public double Since;
        public float Opacity = 1;
        /// <summary>Seconds to fade out, or 0 while the pile stays.</summary>
        public double Fade;
    }

    private readonly Dictionary<Ledge, Pile> piles = [];
    private readonly List<Pile> fading = [];
    /// <summary>Where each window was and when snow began settling on it. Moving a window shakes its snow off.</summary>
    private Dictionary<nint, (Box Frame, double Since)> settled = [];
    private readonly ID2D1SolidColorBrush snow = context.CreateSolidColorBrush(new Color4(0.97f, 0.985f, 1f));
    // A cool rim keeps the snow visible against white windows.
    private readonly ID2D1SolidColorBrush rim = context.CreateSolidColorBrush(new Color4(0.62f, 0.74f, 0.88f));

    public void Update(IReadOnlyList<WindowInfo> windows, double now)
    {
        var next = new Dictionary<nint, (Box, double)>();
        var moved = new HashSet<nint>();
        foreach (var w in windows)
        {
            if (settled.TryGetValue(w.Id, out var old) && old.Frame == w.Frame)
            {
                next[w.Id] = old;
            }
            else
            {
                next[w.Id] = (w.Frame, now);
                moved.Add(w.Id);
            }
        }
        settled = next;

        var ledges = WindowLedges.Find(windows, screen, scale).ToHashSet();
        foreach (var ledge in piles.Keys.Where(l => !ledges.Contains(l) || moved.Contains(l.WindowId)).ToList()) Remove(ledge, 0.3);
        foreach (var ledge in ledges.Where(l => !piles.ContainsKey(l)))
            piles[ledge] = new Pile { Shape = MakeShape(ledge), Ledge = ledge, Since = settled[ledge.WindowId].Since };
    }

    public void Melt()
    {
        foreach (var ledge in piles.Keys.ToList()) Remove(ledge, 2);
        settled = [];
    }

    private void Remove(Ledge ledge, double seconds)
    {
        piles.Remove(ledge, out var pile);
        pile!.Fade = seconds;
        fading.Add(pile);
    }

    public void Draw(double now, double seconds)
    {
        foreach (var pile in piles.Values.Concat(fading))
        {
            if (pile.Fade > 0) pile.Opacity -= (float)(seconds / pile.Fade);
            if (pile.Opacity <= 0) continue;
            var grown = (float)Math.Clamp((now - pile.Since) / growSeconds, 0.05, 1);
            // Sits slightly over the edge so no gap shows.
            context.Transform = Matrix3x2.CreateScale(1, grown) * Matrix3x2.CreateTranslation(
                (float)(pile.Ledge.Left - screen.Left), (float)(pile.Ledge.Y - screen.Top) + 2 * scale);
            snow.Opacity = pile.Opacity;
            rim.Opacity = pile.Opacity * 0.8f;
            context.FillGeometry(pile.Shape, snow);
            context.DrawGeometry(pile.Shape, rim, scale);
        }
        context.Transform = Matrix3x2.Identity;
        foreach (var gone in fading.Where(p => p.Opacity <= 0)) gone.Shape.Dispose();
        fading.RemoveAll(p => p.Opacity <= 0);
    }

    /// <summary>A lumpy drift that tapers to nothing at both ends, sitting on y = 0.</summary>
    private ID2D1PathGeometry1 MakeShape(Ledge ledge)
    {
        // Stay low where there is no room above the window.
        var height = (ledge.Y - screen.Top < 24 * scale ? 8 : 24) * scale;
        var width = (float)ledge.Width;
        var taper = Math.Min(36 * scale, width / 2);
        var phase = (float)(ledge.WindowId % 97);
        float Top(float x)
        {
            var end = Math.Min(1, Math.Min(x, width - x) / taper);
            var u = x / scale;
            var lumps = 0.72f + 0.16f * MathF.Sin(u / 47 + phase) + 0.08f * MathF.Sin(u / 19 + phase * 2) + 0.04f * MathF.Sin(u / 9 + phase);
            return -height * lumps * MathF.Sqrt(Math.Max(0, end * (2 - end)));
        }
        var shape = factory.CreatePathGeometry();
        using var sink = shape.Open();
        sink.BeginFigure(Vector2.Zero, FigureBegin.Filled);
        for (var x = 0f; x < width; x += 4 * scale) sink.AddLine(new Vector2(x, Top(x)));
        sink.AddLine(new Vector2(width, 0));
        sink.EndFigure(FigureEnd.Closed);
        sink.Close();
        return shape;
    }

    public void Dispose()
    {
        foreach (var pile in piles.Values.Concat(fading)) pile.Shape.Dispose();
        snow.Dispose();
        rim.Dispose();
    }
}
