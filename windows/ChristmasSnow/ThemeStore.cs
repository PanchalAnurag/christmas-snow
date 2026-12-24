using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.Text.Json;
using SnowCore;

namespace ChristmasSnow;

/// <param name="Id">"builtin:Folder" or "user:Folder"; stable across launches.</param>
internal sealed record Theme(string Id, ThemeManifest Manifest, IReadOnlyList<Bitmap> Images);

/// <summary>Loads themes from the app's folder and the user's theme folder, and imports images.</summary>
internal static class ThemeStore
{
    private const int MaxPixels = 256;
    private const string ImportFolder = "My Images";
    public const string ImportedThemeId = "user:" + ImportFolder;

    private static readonly string BuiltInFolder = Path.Combine(AppContext.BaseDirectory, "Themes");
    public static readonly string UserFolder = Path.Combine(Preferences.Folder, "Themes");

    /// <summary>All valid themes. Broken theme folders are skipped so they cannot hide the good ones.</summary>
    public static List<Theme> LoadAll() => [.. Load(BuiltInFolder, "builtin"), .. Load(UserFolder, "user")];

    private static IEnumerable<Theme> Load(string root, string prefix)
    {
        if (!Directory.Exists(root)) yield break;
        foreach (var folder in Directory.GetDirectories(root).Order())
        {
            ThemeManifest manifest;
            try { manifest = ReadManifest(folder); }
            catch (Exception e) when (e is IOException or UnauthorizedAccessException or JsonException) { continue; }

            var images = new List<Bitmap>();
            foreach (var name in manifest.Images.Where(ThemeManifest.IsPlainFileName))
            {
                try { images.Add(LoadImage(Path.Combine(folder, name))); }
                catch (InvalidDataException) { /* Use the images that do work. */ }
            }
            if (images.Count > 0) yield return new Theme($"{prefix}:{Path.GetFileName(folder)}", manifest, images);
        }
    }

    /// <summary>Copies images into the "My Images" theme. If any file is unreadable, nothing is added.</summary>
    public static void Import(IEnumerable<string> files)
    {
        var images = files.Select(LoadImage).ToList();
        var folder = Path.Combine(UserFolder, ImportFolder);
        var manifest = File.Exists(Path.Combine(folder, "theme.json"))
            ? ReadManifest(folder) : new ThemeManifest { Name = ImportFolder };

        Directory.CreateDirectory(folder);
        foreach (var image in images)
        {
            var name = $"{Guid.NewGuid()}.png";
            image.Save(Path.Combine(folder, name), ImageFormat.Png);
            manifest.Images.Add(name);
            image.Dispose();
        }
        File.WriteAllText(Path.Combine(folder, "theme.json"), manifest.ToJson());
    }

    private static ThemeManifest ReadManifest(string folder) =>
        ThemeManifest.Parse(File.ReadAllText(Path.Combine(folder, "theme.json")));

    /// <summary>Reads an image, scaling it down so neither side is over MaxPixels.</summary>
    private static Bitmap LoadImage(string path)
    {
        try
        {
            using var stream = new MemoryStream(File.ReadAllBytes(path));
            using var source = new Bitmap(stream);
            // Photos may store their rotation separately.
            const int orientation = 0x112;
            if (source.PropertyIdList.Contains(orientation))
                source.RotateFlip(source.GetPropertyItem(orientation)!.Value![0] switch
                {
                    3 => RotateFlipType.Rotate180FlipNone,
                    6 => RotateFlipType.Rotate90FlipNone,
                    8 => RotateFlipType.Rotate270FlipNone,
                    _ => RotateFlipType.RotateNoneFlipNone,
                });
            var scale = Math.Min(1.0, (double)MaxPixels / Math.Max(source.Width, source.Height));
            return Resize(source, Math.Max(1, (int)Math.Round(source.Width * scale)),
                          Math.Max(1, (int)Math.Round(source.Height * scale)));
        }
        // GDI+ reports bad images as ArgumentException, ExternalException or even OutOfMemoryException.
        catch (Exception e) when (e is ArgumentException or OutOfMemoryException or IOException
                                    or UnauthorizedAccessException or System.Runtime.InteropServices.ExternalException)
        {
            throw new InvalidDataException($"“{Path.GetFileName(path)}” is not an image that can be read.", e);
        }
    }

    public static Bitmap Resize(Image source, int width, int height)
    {
        var result = new Bitmap(width, height, PixelFormat.Format32bppPArgb);
        using var g = Graphics.FromImage(result);
        g.InterpolationMode = InterpolationMode.HighQualityBicubic;
        g.PixelOffsetMode = PixelOffsetMode.HighQuality;
        using var attributes = new ImageAttributes();
        attributes.SetWrapMode(WrapMode.TileFlipXY); // Avoids faint lines at the edges.
        g.DrawImage(source, new Rectangle(0, 0, width, height), 0, 0, source.Width, source.Height, GraphicsUnit.Pixel, attributes);
        return result;
    }
}
