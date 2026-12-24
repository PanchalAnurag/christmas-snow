namespace SnowCore;

/// <summary>A rectangle in screen pixels, with y pointing down.</summary>
public readonly record struct Box(double Left, double Top, double Right, double Bottom)
{
    public double Width => Right - Left;
    public double Height => Bottom - Top;
}

/// <param name="CornerInset">How far in from each side the top edge is flat enough to hold snow.</param>
public readonly record struct WindowInfo(nint Id, Box Frame, double CornerInset = 0);

/// <summary>A visible stretch of a window's top edge, where snow can settle.</summary>
public readonly record struct Ledge(nint WindowId, double Left, double Right, double Y)
{
    public double Width => Right - Left;
}

public static class WindowLedges
{
    private const double MinWidth = 40;
    /// <summary>Room a pile needs above the edge; a nearer window ending inside it hides the edge.</summary>
    private const double Clearance = 12;

    /// <param name="windows">Ordered front to back.</param>
    /// <param name="scale">Display scaling: 1 at 100%, 1.5 at 150%.</param>
    public static List<Ledge> Find(IReadOnlyList<WindowInfo> windows, Box screen, double scale = 1)
    {
        var ledges = new List<Ledge>();
        for (var i = 0; i < windows.Count; i++)
        {
            var (id, frame, inset) = windows[i];
            // Skip maximized and full-screen windows, and edges off this screen.
            if (frame.Top <= screen.Top + 4 * scale || frame.Top >= screen.Bottom) continue;

            var open = new List<(double Lo, double Hi)>
            {
                (Math.Max(frame.Left + inset, screen.Left), Math.Min(frame.Right - inset, screen.Right)),
            };
            for (var j = 0; j < i; j++)
            {
                var front = windows[j].Frame;
                if (front.Top > frame.Top || front.Bottom <= frame.Top - Clearance * scale) continue;
                open = open.SelectMany(s => new[]
                {
                    (s.Lo, Hi: Math.Min(s.Hi, front.Left)),
                    (Lo: Math.Max(s.Lo, front.Right), s.Hi),
                }).Where(s => s.Item1 < s.Item2).ToList();
            }
            ledges.AddRange(open.Where(s => s.Hi - s.Lo >= MinWidth * scale)
                                .Select(s => new Ledge(id, s.Lo, s.Hi, frame.Top)));
        }
        return ledges;
    }
}
