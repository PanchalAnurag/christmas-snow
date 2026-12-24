namespace ChristmasSnow;

internal static class Program
{
    /// <summary>Command line: --snow-now starts snowing straight away.</summary>
    [STAThread]
    private static void Main(string[] args)
    {
        // Opening the app again shows the settings of the copy already running.
        using var showSettings = new EventWaitHandle(false, EventResetMode.AutoReset, @"Local\ChristmasSnow.ShowSettings", out var first);
        if (!first)
        {
            showSettings.Set();
            return;
        }
        ApplicationConfiguration.Initialize();
        using var app = new AppController(args.Contains("--snow-now"));
        var wait = ThreadPool.RegisterWaitForSingleObject(showSettings, (_, _) => app.OpenSettingsFromAnyThread(), null, -1, false);
        Application.Run(app);
        wait.Unregister(null);
    }
}
