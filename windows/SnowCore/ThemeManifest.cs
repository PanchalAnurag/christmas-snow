using System.Text.Json;
using System.Text.Json.Serialization;

namespace SnowCore;

/// <summary>Contents of a theme folder's theme.json, the same format as on the Mac.</summary>
public sealed class ThemeManifest
{
    private static readonly JsonSerializerOptions Options = new()
    {
        PropertyNamingPolicy = JsonNamingPolicy.CamelCase,
        WriteIndented = true,
    };

    [JsonRequired] public string Name { get; set; } = "";
    /// <summary>File names inside the theme folder.</summary>
    [JsonRequired] public List<string> Images { get; set; } = [];
    /// <summary>Size of the nearest flakes, at 100% display scaling.</summary>
    public double Size { get; set; } = 40;
    /// <summary>Fall speed of the nearest flakes, per second.</summary>
    public double Speed { get; set; } = 110;
    /// <summary>Maximum rotation speed, in radians per second.</summary>
    public double Spin { get; set; } = 0.8;
    /// <summary>Relative number of flakes; 1 is normal snowfall.</summary>
    public double Density { get; set; } = 0.4;

    public static ThemeManifest Parse(string json)
    {
        var m = JsonSerializer.Deserialize<ThemeManifest>(json, Options);
        if (m?.Name is null || m.Images is null) throw new JsonException("name and images are required");
        m.Size = Math.Clamp(m.Size, 4, 256);
        m.Speed = Math.Clamp(m.Speed, 20, 1000);
        m.Spin = Math.Clamp(m.Spin, 0, 10);
        m.Density = Math.Clamp(m.Density, 0.05, 3);
        return m;
    }

    public string ToJson() => JsonSerializer.Serialize(this, Options);

    /// <summary>Only plain file names: a theme must not reach outside its own folder.</summary>
    public static bool IsPlainFileName(string? name) =>
        !string.IsNullOrWhiteSpace(name) && name is not ("." or "..") && name.IndexOfAny(['/', '\\', ':']) < 0;
}
