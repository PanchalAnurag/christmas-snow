using System.Drawing.Imaging;
using SharpGen.Runtime;
using Vortice.Direct2D1;
using Vortice.Direct3D;
using Vortice.Direct3D11;
using Vortice.DirectComposition;
using Vortice.DXGI;

namespace ChristmasSnow;

/// <summary>The graphics card, shared by the overlays on all displays.</summary>
internal sealed class GraphicsDevice : IDisposable
{
    public ID3D11Device D3D { get; }
    public IDXGIFactory2 Dxgi { get; }
    public ID2D1Factory1 D2DFactory { get; }
    public ID2D1Device D2D { get; }
    public IDCompositionDevice Composition { get; }

    public GraphicsDevice()
    {
        // Falls back to drawing in software, such as in virtual machines.
        if (D3D11.D3D11CreateDevice(null, DriverType.Hardware, DeviceCreationFlags.BgraSupport, [], out ID3D11Device? device).Failure)
            D3D11.D3D11CreateDevice(null, DriverType.Warp, DeviceCreationFlags.BgraSupport, [], out device).CheckError();
        D3D = device!;
        using var dxgiDevice = D3D.QueryInterface<IDXGIDevice>();
        Dxgi = DXGI.CreateDXGIFactory2<IDXGIFactory2>(false);
        D2DFactory = D2D1.D2D1CreateFactory<ID2D1Factory1>();
        D2D = D2DFactory.CreateDevice(dxgiDevice);
        Composition = DComp.DCompositionCreateDevice<IDCompositionDevice>(dxgiDevice);
    }

    public static ID2D1Bitmap1 Upload(ID2D1DeviceContext context, Bitmap bitmap)
    {
        var data = bitmap.LockBits(new Rectangle(Point.Empty, bitmap.Size), ImageLockMode.ReadOnly, PixelFormat.Format32bppPArgb);
        try
        {
            var format = new Vortice.DCommon.PixelFormat(Format.B8G8R8A8_UNorm, Vortice.DCommon.AlphaMode.Premultiplied);
            return context.CreateBitmap(new Vortice.Mathematics.SizeI(bitmap.Width, bitmap.Height), data.Scan0,
                                        (uint)data.Stride, new BitmapProperties1(format));
        }
        finally { bitmap.UnlockBits(data); }
    }

    public void Dispose()
    {
        Composition.Dispose();
        D2D.Dispose();
        D2DFactory.Dispose();
        Dxgi.Dispose();
        D3D.Dispose();
    }
}
