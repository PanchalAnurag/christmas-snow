using System.Text.Json;

namespace ChristmasSnow;

/// <summary>User settings, kept in %APPDATA%\ChristmasSnow\settings.json.</summary>
internal sealed class Preferences
{
    public static readonly string Folder =
        Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData), "ChristmasSnow");
    private static readonly string FilePath = Path.Combine(Folder, "settings.json");
    private static readonly JsonSerializerOptions Options = new() { WriteIndented = true };

    public double IdleSeconds { get; set; } = 120;
    public bool SkipDuringVideo { get; set; } = true;
    public bool Paused { get; set; }
    public string ThemeId { get; set; } = "builtin:Snowflakes";
    public double Density { get; set; } = 1;
    public double Size { get; set; } = 1;
    public double Speed { get; set; } = 1;
    /// <summary>-1 blows hard to the left, 1 hard to the right.</summary>
    public double Wind { get; set; }
    public bool Lights { get; set; } = true;
    public double Twinkle { get; set; } = 1;
    public bool WindowSnow { get; set; } = true;
    public bool TaskbarSnow { get; set; } = true;
    public bool Dim { get; set; } = true;
    public double DimAmount { get; set; } = 0.4;

    public static Preferences Load()
    {
        Preferences p;
        try { p = JsonSerializer.Deserialize<Preferences>(File.ReadAllText(FilePath)) ?? new(); }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException or JsonException) { p = new(); }
        p.ThemeId ??= "";
        p.IdleSeconds = Math.Clamp(p.IdleSeconds, 1, 86400);
        p.Density = Math.Clamp(p.Density, 0.25, 3);
        p.Size = Math.Clamp(p.Size, 0.5, 2);
        p.Speed = Math.Clamp(p.Speed, 0.5, 2);
        p.Wind = Math.Clamp(p.Wind, -1, 1);
        p.Twinkle = Math.Clamp(p.Twinkle, 0.25, 3);
        p.DimAmount = Math.Clamp(p.DimAmount, 0.1, 0.8);
        return p;
    }

    public void Save()
    {
        try
        {
            Directory.CreateDirectory(Folder);
            File.WriteAllText(FilePath, JsonSerializer.Serialize(this, Options));
        }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException) { /* Settings still apply until exit. */ }
    }
}
