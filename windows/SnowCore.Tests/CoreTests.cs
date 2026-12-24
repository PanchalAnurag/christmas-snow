using System.Runtime.CompilerServices;
using System.Text.Json;
using SnowCore;
using Xunit;

public class StateMachineTests
{
    private readonly SnowStateMachine m = new();
    private void Tick(double now, double idle, bool enabled = true, bool blocked = false) =>
        m.Update(now, idle, 10, enabled, blocked, 20);

    [Fact]
    public void StartsAtThresholdDrainsOnActivityThenWaits()
    {
        Tick(0, 9.9); Assert.Equal(SnowState.Waiting, m.State);
        Tick(1, 10); Assert.Equal(SnowState.Snowing, m.State);
        Tick(2, 11); Assert.Equal(SnowState.Snowing, m.State);
        Tick(3, 0.1); Assert.Equal(SnowState.Draining, m.State);
        Tick(22, 0); Assert.Equal(SnowState.Draining, m.State);
        Tick(23, 1); Assert.Equal(SnowState.Waiting, m.State);
    }

    [Fact]
    public void IdleAgainWhileDrainingResumes()
    {
        Tick(0, 10); Tick(1, 0); Tick(11, 10);
        Assert.Equal(SnowState.Snowing, m.State);
    }

    [Fact]
    public void BlockingPreventsStartButOnlyPausingStops()
    {
        Tick(0, 50, blocked: true); Assert.Equal(SnowState.Waiting, m.State);
        Tick(1, 51); Tick(2, 52, blocked: true); Assert.Equal(SnowState.Snowing, m.State);
        Tick(3, 53, enabled: false); Assert.Equal(SnowState.Draining, m.State);
    }

    [Fact]
    public void ManualSnowIgnoresActivityUntilStopped()
    {
        m.StartManually(); Tick(0, 5); Tick(1, 0, enabled: false);
        Assert.Equal(SnowState.SnowingManually, m.State);
        m.Stop(2, 20); Assert.Equal(SnowState.Draining, m.State);
        m.Reset(); Assert.Equal(SnowState.Waiting, m.State);
    }
}

public class LedgeTests
{
    private static readonly Box Screen = new(0, 0, 1000, 800);
    private static readonly WindowInfo Back = new(2, new(100, 100, 500, 400), 6);
    private static readonly WindowInfo Front = new(1, new(200, 50, 300, 350), 6);

    [Fact]
    public void NearerWindowSplitsTheEdgeBehindIt() =>
        Assert.Equal([new Ledge(1, 206, 294, 50), new Ledge(2, 106, 200, 100), new Ledge(2, 300, 494, 100)],
                     WindowLedges.Find([Front, Back], Screen));

    [Fact]
    public void WindowBehindDoesNotHideTheEdge() =>
        Assert.Contains(new Ledge(2, 106, 494, 100), WindowLedges.Find([Back, Front], Screen));

    [Fact]
    public void MaximizedCoveredAndOffScreenEdgesAreSkipped()
    {
        Assert.Empty(WindowLedges.Find([new(1, Screen), Back], Screen));
        Assert.Empty(WindowLedges.Find([new(1, new(1200, 100, 1600, 400))], Screen));
    }
}

public class ManifestTests
{
    [Fact]
    public void DefaultsLimitsAndRoundTrip()
    {
        var m = ThemeManifest.Parse("""{"name":"Café 🎄","images":["a.png"],"size":99999,"extra":[1]}""");
        Assert.Equal((256, 110, "Café 🎄"), (m.Size, m.Speed, m.Name));
        Assert.Equal(["a.png"], ThemeManifest.Parse(m.ToJson()).Images);
    }

    [Theory]
    [InlineData("{ not json")]
    [InlineData("null")]
    [InlineData("""{"name":"x"}""")]
    [InlineData("""{"name":null,"images":[]}""")]
    public void BadManifestsAreRejected(string json) => Assert.Throws<JsonException>(() => ThemeManifest.Parse(json));

    private static string ThisFile([CallerFilePath] string path = "") => path;

    [Fact]
    public void BundledThemesParse()
    {
        var themes = Path.Combine(Path.GetDirectoryName(ThisFile())!, "..", "..", "Resources", "Themes");
        var files = Directory.GetFiles(themes, "theme.json", SearchOption.AllDirectories);
        Assert.Equal(4, files.Length);
        Assert.All(files, f => Assert.NotEmpty(ThemeManifest.Parse(File.ReadAllText(f)).Images));
    }

    [Theory]
    [InlineData("a.png", true)]
    [InlineData("../a.png", false)]
    [InlineData("..", false)]
    [InlineData("C:a.png", false)]
    [InlineData("a\\b.png", false)]
    [InlineData(null, false)]
    public void OnlyPlainFileNamesAreAllowed(string? name, bool ok) => Assert.Equal(ok, ThemeManifest.IsPlainFileName(name));
}

public class SnowfallTests
{
    [Theory]
    [InlineData(0)]
    [InlineData(1)]
    [InlineData(-1)]
    public void FillsTheScreenThenEmptiesWithinMaxLifetime(double wind)
    {
        var snow = new Snowfall(1920, 1080, 1, new ThemeManifest { Density = 3 }, 2, 3, 1, 1, wind, new Random(1));
        for (var t = 0.0; t < snow.MaxLifetime * 1.5; t += 0.02) snow.Step(0.02, true);

        // Snow is spread evenly over a 4 x 4 grid, including the downwind corners.
        var cells = new int[16];
        foreach (var f in snow.Flakes)
            if (f.X is >= 0 and < 1920 && f.Y is >= 0 and < 1080) cells[(int)(f.Y / 270) * 4 + (int)(f.X / 480)]++;
        Assert.All(cells, n => Assert.InRange(n, cells.Average() * 0.6, cells.Average() * 1.4));

        for (var t = 0.0; t < snow.MaxLifetime + 0.1; t += 0.02) snow.Step(0.02, false);
        Assert.Empty(snow.Flakes);
    }
}
