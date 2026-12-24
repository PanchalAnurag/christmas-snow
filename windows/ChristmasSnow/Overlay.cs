using System.Numerics;
using SnowCore;
using Vortice.Direct2D1;
using Vortice.DirectComposition;
using Vortice.DXGI;
using BitmapInterpolationMode = Vortice.Direct2D1.BitmapInterpolationMode;
using Color4 = Vortice.Mathematics.Color4;

namespace ChristmasSnow;

/// <summary>A theme with the user's multipliers applied.</summary>
internal sealed record SnowStyle(Theme Theme, double Density, double Size, double Speed, double Wind);

/// <summary>The optional extras around the falling snow.</summary>
/// <param name="Dim">0 is off; 1 would be fully black.</param>
internal sealed record Decor(double Dim, bool Lights, bool WindowSnow, bool TaskbarSnow, double Twinkle);

/// <summary>See-through window covering one screen. It never takes clicks or focus.</summary>
internal sealed class Overlay : NativeWindow, IDisposable
{
    private readonly Rectangle bounds;
    private readonly Box screen;
    private readonly float scale;
    private readonly IDXGISwapChain1 swapChain;
    private readonly IDCompositionDevice composition;
    private readonly IDCompositionTarget target;
    private readonly IDCompositionVisual visual;
    private readonly ID2D1DeviceContext context;
    private readonly ID2D1Bitmap1 surface;
    private readonly Snowfall snowfall;
    /// <summary>Flake pictures by depth, then image, already near their final size so they stay smooth.</summary>
    private readonly ID2D1Bitmap1[][] sprites;
    private readonly LightString lights;
    private readonly SnowPiles piles;
    private bool active;
    private float dimLevel, lightLevel;

    public Overlay(GraphicsDevice device, Screen display, SnowStyle style)
    {
        bounds = display.Bounds;
        screen = new Box(bounds.Left, bounds.Top, bounds.Right, bounds.Bottom);
        scale = (float)Native.ScaleOf(display);
        CreateHandle(new CreateParams
        {
            Caption = "Christmas Snow Overlay",
            X = bounds.X, Y = bounds.Y, Width = bounds.Width, Height = bounds.Height,
            Style = Native.WS_POPUP,
            ExStyle = Native.WS_EX_TOPMOST | Native.WS_EX_TRANSPARENT | Native.WS_EX_LAYERED | Native.WS_EX_TOOLWINDOW
                      | Native.WS_EX_NOACTIVATE | Native.WS_EX_NOREDIRECTIONBITMAP,
        });

        swapChain = device.Dxgi.CreateSwapChainForComposition(device.D3D, new SwapChainDescription1
        {
            Width = (uint)bounds.Width,
            Height = (uint)bounds.Height,
            Format = Format.B8G8R8A8_UNorm,
            SampleDescription = new SampleDescription(1, 0),
            BufferUsage = Usage.RenderTargetOutput,
            BufferCount = 2,
            Scaling = Scaling.Stretch,
            SwapEffect = SwapEffect.FlipSequential,
            AlphaMode = AlphaMode.Premultiplied,
        });
        context = device.D2D.CreateDeviceContext(DeviceContextOptions.None);
        using (var buffer = swapChain.GetBuffer<IDXGISurface>(0))
            surface = context.CreateBitmapFromDxgiSurface(buffer, new BitmapProperties1(
                new Vortice.DCommon.PixelFormat(Format.B8G8R8A8_UNorm, Vortice.DCommon.AlphaMode.Premultiplied),
                96, 96, BitmapOptions.Target | BitmapOptions.CannotDraw));
        context.Target = surface;

        composition = device.Composition;
        composition.CreateTargetForHwnd(Handle, true, out target).CheckError();
        visual = composition.CreateVisual();
        visual.SetContent(swapChain);
        target.SetRoot(visual);
        composition.Commit();

        snowfall = new Snowfall(bounds.Width, bounds.Height, scale, style.Theme.Manifest, style.Theme.Images.Count,
                                style.Density, style.Size, style.Speed, style.Wind);
        sprites = Snowfall.Depths.Select(d => style.Theme.Images.Select(i => MakeSprite(i, d.Scale)).ToArray()).ToArray();
        lights = new LightString(device.D2DFactory, context, bounds.Width, scale);
        piles = new SnowPiles(device.D2DFactory, context, screen, scale, 120 / style.Density);
    }

    /// <summary>Seconds until everything on screen is gone once snow stops.</summary>
    public double DrainSeconds => Math.Max(snowfall.MaxLifetime, 2);

    public void Show() => Native.ShowOnTop(Handle, bounds);

    /// <summary>When inactive, existing flakes finish falling and the decorations fade away.</summary>
    public void SetActive(bool on)
    {
        active = on;
        if (!on) piles.Melt();
    }

    public void UpdateWindows(IReadOnlyList<WindowInfo> windows, IReadOnlyList<WindowInfo> taskbars, Decor decor, double now)
    {
        if (!active) return;
        var all = new List<WindowInfo>();
        // A full-screen app covers the taskbar. Taskbars at the side or hidden hold no snow.
        if (decor.TaskbarSnow && !windows.Any(w => w.Frame == screen))
            all.AddRange(taskbars.Where(t => t.Frame.Width > t.Frame.Height && t.Frame.Bottom >= screen.Bottom - 2
                                             && t.Frame.Bottom <= screen.Bottom + 2 && screen.Bottom - t.Frame.Top > 20 * scale));
        if (decor.WindowSnow) all.AddRange(windows.Select(w => w with { CornerInset = w.CornerInset * scale }));
        piles.Update(all, now);
    }

    /// <param name="waitForDisplay">Waits for the next screen refresh, which sets the pace.</param>
    public void Draw(Decor decor, double now, double seconds, bool waitForDisplay)
    {
        snowfall.Step(seconds, active);
        // Ease in gently, but get out of the way quickly once the user is back.
        var step = (float)(seconds / (active ? 2 : 0.8));
        dimLevel = Approach(dimLevel, active ? (float)decor.Dim : 0, step);
        lightLevel = Approach(lightLevel, active && decor.Lights ? 1 : 0, step);

        context.BeginDraw();
        context.Transform = Matrix3x2.Identity;
        context.Clear(new Color4(0.01f, 0.02f, 0.07f, dimLevel));
        piles.Draw(now, seconds);
        foreach (var f in snowfall.Flakes)
        {
            var sprite = sprites[f.Depth][f.Image];
            var size = sprite.PixelSize;
            context.Transform = Matrix3x2.CreateTranslation(-size.Width / 2f, -size.Height / 2f)
                                * Matrix3x2.CreateScale((float)(f.Scale / SpriteMargin)) * Matrix3x2.CreateRotation((float)f.Angle)
                                * Matrix3x2.CreateTranslation((float)f.X, (float)f.Y);
            context.DrawBitmap(sprite, (float)Snowfall.Depths[f.Depth].Opacity, BitmapInterpolationMode.Linear);
        }
        lights.Draw(context, lightLevel, seconds, decor.Twinkle);
        context.EndDraw().CheckError();
        swapChain.Present(waitForDisplay ? 1u : 0u, PresentFlags.None).CheckError();
    }

    /// <summary>Sprites are made as large as the largest flake, so they are only ever scaled down.</summary>
    private const double SpriteMargin = 1.25;

    private ID2D1Bitmap1 MakeSprite(Bitmap image, double depthScale)
    {
        var factor = snowfall.FlakeSize * depthScale * SpriteMargin / Math.Max(image.Width, image.Height);
        using var small = ThemeStore.Resize(image, Math.Max(1, (int)Math.Round(image.Width * factor)),
                                            Math.Max(1, (int)Math.Round(image.Height * factor)));
        return GraphicsDevice.Upload(context, small);
    }

    private static float Approach(float value, float goal, float step) =>
        value < goal ? Math.Min(goal, value + step) : Math.Max(goal, value - step);

    protected override void WndProc(ref Message m)
    {
        if (m.Msg == Native.WM_NCHITTEST) m.Result = Native.HTTRANSPARENT;
        else base.WndProc(ref m);
    }

    public void Dispose()
    {
        lights.Dispose();
        piles.Dispose();
        foreach (var sprite in sprites.SelectMany(s => s)) sprite.Dispose();
        context.Target = null;
        surface.Dispose();
        context.Dispose();
        visual.Dispose();
        target.Dispose();
        swapChain.Dispose();
        DestroyHandle();
    }
}
