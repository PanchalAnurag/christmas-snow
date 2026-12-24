namespace SnowCore;

public struct Flake
{
    public double X, Y, VelocityX, VelocityY, AccelerationX, Angle, Spin, Scale;
    public int Image, Depth;
}

/// <summary>Moves the flakes on one screen. Positions are in pixels from its top-left corner.</summary>
public sealed class Snowfall
{
    /// <summary>Far to near: distant flakes are smaller, slower, fainter and more numerous.</summary>
    public static readonly (double Scale, double Speed, double Opacity, double Share)[] Depths =
    [
        (0.4, 0.5, 0.7, 0.45), (0.65, 0.72, 0.85, 0.33), (1, 1, 1, 0.22),
    ];

    private const double HalfAngle = 0.12;
    private const double SpeedRange = 0.2;

    private readonly List<Flake> flakes = [];
    private readonly Random random;
    private readonly double width, height, fallSpeed, spin, windAngle, lineCentre, lineWidth, flakesPerSecond;
    private readonly int imageCount;
    private double pending;

    /// <param name="wind">-1 to 1; positive blows to the right.</param>
    /// <param name="scale">Display scaling: 1 at 100%.</param>
    public Snowfall(double width, double height, double scale, ThemeManifest theme, int imageCount,
                    double density, double size, double speed, double wind, Random? random = null)
    {
        this.width = width;
        this.height = height;
        this.imageCount = imageCount;
        this.random = random ?? new Random();
        spin = theme.Spin;
        FlakeSize = theme.Size * size * scale;
        fallSpeed = theme.Speed * speed * scale;
        windAngle = Math.Atan(wind * 0.85);

        // Start flakes upwind, over a wider line, so slanted snow still fills the whole screen.
        var drift = Math.Tan(windAngle) * height;
        lineCentre = width / 2 - drift / 2;
        lineWidth = width * 1.2 + Math.Abs(drift);
        flakesPerSecond = lineWidth / 1.2 / scale / 1440 * 22 * theme.Density * density;
        MaxLifetime = Lifetime(Depths[0].Speed);
    }

    /// <summary>Size of the nearest flakes, in pixels.</summary>
    public double FlakeSize { get; }
    /// <summary>Seconds the slowest flake needs to leave the screen.</summary>
    public double MaxLifetime { get; }
    public IReadOnlyList<Flake> Flakes => flakes;

    // Wind adds sideways speed without slowing the fall.
    private double SpeedAt(double depthSpeed) => fallSpeed * depthSpeed / Math.Cos(windAngle);

    private double Lifetime(double depthSpeed) =>
        (height + FlakeSize * 2.5) / (SpeedAt(depthSpeed) * (1 - SpeedRange) * Math.Cos(Math.Abs(windAngle) + HalfAngle));

    public void Step(double seconds, bool emitting)
    {
        for (var i = flakes.Count - 1; i >= 0; i--)
        {
            var f = flakes[i];
            f.VelocityX += f.AccelerationX * seconds;
            f.X += f.VelocityX * seconds;
            f.Y += f.VelocityY * seconds;
            f.Angle += f.Spin * seconds;
            if (f.Y > height + FlakeSize)
            {
                flakes[i] = flakes[^1];
                flakes.RemoveAt(flakes.Count - 1);
            }
            else
            {
                flakes[i] = f;
            }
        }
        if (!emitting) return;
        for (pending += flakesPerSecond * seconds; pending >= 1; pending--) flakes.Add(NewFlake());
    }

    private Flake NewFlake()
    {
        var pick = random.NextDouble();
        var depth = pick < Depths[0].Share ? 0 : pick < Depths[0].Share + Depths[1].Share ? 1 : 2;
        var speed = SpeedAt(Depths[depth].Speed) * (1 + Between(-SpeedRange, SpeedRange));
        var angle = windAngle + Between(-HalfAngle, HalfAngle);
        var lifetime = Lifetime(Depths[depth].Speed);
        return new Flake
        {
            X = lineCentre + Between(-0.5, 0.5) * lineWidth,
            Y = -FlakeSize,
            VelocityX = speed * Math.Sin(angle),
            VelocityY = speed * Math.Cos(angle),
            // A gentle curve either way.
            AccelerationX = (random.Next(2) == 0 ? 1 : -1) * width * 0.1 / (lifetime * lifetime),
            Angle = Between(0, 2 * Math.PI),
            Spin = Between(-spin, spin),
            Scale = Between(0.75, 1.25),
            Image = random.Next(imageCount),
            Depth = depth,
        };
    }

    private double Between(double low, double high) => low + random.NextDouble() * (high - low);
}
