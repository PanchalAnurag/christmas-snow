using System.Diagnostics;
using System.Runtime.InteropServices;
using Microsoft.Win32;
using SharpGen.Runtime;
using SnowCore;

namespace ChristmasSnow;

/// <summary>The tray icon, and everything that decides when to snow.</summary>
internal sealed class AppController : ApplicationContext
{
    private readonly SnowStateMachine machine = new();
    private readonly NotifyIcon tray;
    /// <summary>Checks once a second while waiting, and four times a second during snow so it reacts promptly.</summary>
    private readonly System.Windows.Forms.Timer checkTimer = new();
    private readonly System.Windows.Forms.Timer frameTimer = new() { Interval = 10 };
    /// <summary>Restarts the snow shortly after a slider stops moving, rather than at every step.</summary>
    private readonly System.Windows.Forms.Timer restartTimer = new() { Interval = 250 };
    private readonly DisplayWatcher displayWatcher;
    private readonly List<Overlay> overlays = [];
    /// <summary>Reasons nobody can see the desktop.</summary>
    private readonly HashSet<string> hiddenReasons = [];
    private GraphicsDevice? device;
    private SettingsForm? settings;
    private double lastFrame;

    public Preferences Preferences { get; } = Preferences.Load();
    public List<Theme> Themes { get; private set; } = ThemeStore.LoadAll();
    public Theme? CurrentTheme => Themes.Find(t => t.Id == Preferences.ThemeId) ?? Themes.FirstOrDefault();

    private static double Now => Stopwatch.GetTimestamp() / (double)Stopwatch.Frequency;

    public AppController(bool snowNow)
    {
        displayWatcher = new DisplayWatcher(on => SetHidden("display off", !on));
        var menu = new ContextMenuStrip();
        menu.Opening += (_, e) => { FillMenu(menu); e.Cancel = false; };
        tray = new NotifyIcon
        {
            Icon = new Icon(typeof(AppController).Assembly.GetManifestResourceStream("snow.ico")!, SystemInformation.SmallIconSize),
            Text = "Christmas Snow",
            ContextMenuStrip = menu,
            Visible = true,
        };
        tray.MouseClick += (_, e) => { if (e.Button == MouseButtons.Left) OpenSettings(); };

        checkTimer.Tick += (_, _) => Check();
        frameTimer.Tick += (_, _) => DrawFrame();
        restartTimer.Tick += (_, _) => { restartTimer.Stop(); RestartIfSnowing(); };
        SystemEvents.DisplaySettingsChanged += OnDisplaySettingsChanged;
        SystemEvents.SessionSwitch += OnSessionSwitch;
        checkTimer.Interval = 1000;
        checkTimer.Start();
        if (snowNow) ToggleSnow();
    }

    private void OnDisplaySettingsChanged(object? sender, EventArgs e) => RestartSoon();

    private void OnSessionSwitch(object? sender, SessionSwitchEventArgs e)
    {
        switch (e.Reason)
        {
            case SessionSwitchReason.SessionLock: SetHidden("locked", true); break;
            case SessionSwitchReason.SessionUnlock: SetHidden("locked", false); break;
            case SessionSwitchReason.ConsoleDisconnect: SetHidden("switched", true); break;
            case SessionSwitchReason.ConsoleConnect: SetHidden("switched", false); break;
        }
    }

    private void SetHidden(string reason, bool hidden)
    {
        if (!hidden) { hiddenReasons.Remove(reason); return; }
        hiddenReasons.Add(reason);
        Change(machine.Reset);
    }

    // ---- Snow ----

    private double DrainSeconds => overlays.Count == 0 ? 0 : overlays.Max(o => o.DrainSeconds);

    private void Check()
    {
        if (hiddenReasons.Count > 0) return;
        if (Native.IsScreenSaverRunning()) { Change(machine.Reset); return; }

        var idle = Native.IdleSeconds();
        var blocked = Preferences.SkipDuringVideo && idle >= Preferences.IdleSeconds && Native.IsDisplayInUse();
        Change(() => machine.Update(Now, idle, Preferences.IdleSeconds, !Preferences.Paused, blocked, DrainSeconds));

        if (machine.IsSnowing)
        {
            var decor = CurrentDecor;
            var windows = decor.WindowSnow || decor.TaskbarSnow ? Native.Windows() : [];
            var taskbars = decor.TaskbarSnow ? Native.Taskbars() : [];
            foreach (var overlay in overlays) overlay.UpdateWindows(windows, taskbars, decor, Now);
        }
    }

    private void Change(Action change)
    {
        var before = machine.State;
        change();
        if (machine.State == before) return;
        checkTimer.Interval = machine.State == SnowState.Waiting ? 1000 : 250;
        Apply();
    }

    private void Apply()
    {
        if (machine.State == SnowState.Waiting)
        {
            Hide();
            return;
        }
        if (machine.IsSnowing && overlays.Count == 0 && !Show()) return;
        foreach (var overlay in overlays) overlay.SetActive(machine.IsSnowing);
    }

    private bool Show()
    {
        if (CurrentTheme is not { } theme) return false;
        var style = new SnowStyle(theme, Preferences.Density, Preferences.Size, Preferences.Speed, Preferences.Wind);
        try
        {
            device = new GraphicsDevice();
            foreach (var screen in Screen.AllScreens) overlays.Add(new Overlay(device, screen, style));
        }
        catch (Exception e) when (e is SharpGenException or DllNotFoundException)
        {
            Hide();
            machine.Reset();
            checkTimer.Interval = 1000;
            tray.ShowBalloonTip(5000, "Christmas Snow", $"Could not start the snow: {e.Message}", ToolTipIcon.Warning);
            // Do not try again every second.
            Preferences.Paused = true;
            return false;
        }
        lastFrame = Now;
        foreach (var overlay in overlays) overlay.Show();
        frameTimer.Start();
        return true;
    }

    private void Hide()
    {
        frameTimer.Stop();
        foreach (var overlay in overlays) overlay.Dispose();
        overlays.Clear();
        device?.Dispose();
        device = null;
    }

    private void DrawFrame()
    {
        var now = Now;
        var seconds = Math.Min(now - lastFrame, 0.1);
        lastFrame = now;
        try
        {
            for (var i = 0; i < overlays.Count; i++) overlays[i].Draw(CurrentDecor, now, seconds, waitForDisplay: i == 0);
        }
        catch (SharpGenException)
        {
            // The graphics driver restarted or was updated: begin again with a new device.
            frameTimer.Stop();
            RestartSoon();
        }
    }

    private Decor CurrentDecor => new(Preferences.Dim ? Preferences.DimAmount : 0, Preferences.Lights,
                                      Preferences.WindowSnow, Preferences.TaskbarSnow, Preferences.Twinkle);

    private void RestartSoon()
    {
        restartTimer.Stop();
        restartTimer.Start();
    }

    private void RestartIfSnowing()
    {
        if (machine.State == SnowState.Draining) { Change(machine.Reset); return; }
        if (!machine.IsSnowing) return;
        Hide();
        Apply();
    }

    private void ToggleSnow() => Change(() =>
    {
        if (machine.IsSnowing) machine.Stop(Now, DrainSeconds);
        else machine.StartManually();
    });

    // ---- Settings ----

    /// <param name="restart">True for settings that need new flakes; decorations change live.</param>
    public void PreferencesChanged(bool restart)
    {
        Preferences.Save();
        if (restart) RestartSoon();
    }

    public void ReloadThemes()
    {
        var old = Themes;
        Themes = ThemeStore.LoadAll();
        foreach (var image in old.SelectMany(t => t.Images)) image.Dispose();
    }

    public void AddImages(IWin32Window owner)
    {
        using var dialog = new OpenFileDialog
        {
            Title = "Choose images to fall as snow. Transparent PNGs look best.",
            Filter = "Images|*.png;*.jpg;*.jpeg;*.gif;*.bmp;*.tif;*.tiff",
            Multiselect = true,
        };
        if (dialog.ShowDialog(owner) != DialogResult.OK) return;
        try
        {
            ThemeStore.Import(dialog.FileNames);
            ReloadThemes();
            Preferences.ThemeId = ThemeStore.ImportedThemeId;
            PreferencesChanged(restart: true);
        }
        catch (Exception e) when (e is InvalidDataException or IOException or UnauthorizedAccessException
                                    or System.Text.Json.JsonException or ExternalException)
        {
            MessageBox.Show(owner, e.Message, "Could not add the images", MessageBoxButtons.OK, MessageBoxIcon.Warning);
        }
    }

    public void OpenSettingsFromAnyThread() => displayWatcher.Post(OpenSettings);

    private void OpenSettings()
    {
        if (settings is null || settings.IsDisposed)
        {
            ReloadThemes();
            settings = new SettingsForm(this);
        }
        settings.Show();
        settings.Activate();
    }

    private void FillMenu(ContextMenuStrip menu)
    {
        menu.Items.Clear();
        void Toggle(string text, bool on, Action<bool> set) =>
            menu.Items.Add(new ToolStripMenuItem(text, null, (_, _) =>
            {
                set(!on);
                PreferencesChanged(restart: false);
                settings?.ShowPreferences();
            }) { Checked = on });

        menu.Items.Add(machine.IsSnowing ? "Stop Snow" : "Snow Now", null, (_, _) => ToggleSnow());
        Toggle("Pause Automatic Snow", Preferences.Paused, v => Preferences.Paused = v);
        menu.Items.Add(new ToolStripSeparator());
        var themes = new ToolStripMenuItem("Theme");
        foreach (var theme in Themes)
            themes.DropDownItems.Add(new ToolStripMenuItem(theme.Manifest.Name.Replace("&", "&&"), null, (_, _) =>
            {
                Preferences.ThemeId = theme.Id;
                PreferencesChanged(restart: true);
                settings?.ShowPreferences();
            }) { Checked = theme == CurrentTheme });
        menu.Items.Add(themes);
        Toggle("Christmas Lights", Preferences.Lights, v => Preferences.Lights = v);
        Toggle("Snow on Windows", Preferences.WindowSnow, v => Preferences.WindowSnow = v);
        Toggle("Snow on Taskbar", Preferences.TaskbarSnow, v => Preferences.TaskbarSnow = v);
        Toggle("Dim Screen", Preferences.Dim, v => Preferences.Dim = v);
        menu.Items.Add(new ToolStripSeparator());
        menu.Items.Add("Settings…", null, (_, _) => OpenSettings());
        menu.Items.Add("Exit", null, (_, _) => ExitThread());
    }

    protected override void Dispose(bool disposing)
    {
        if (disposing)
        {
            SystemEvents.DisplaySettingsChanged -= OnDisplaySettingsChanged;
            SystemEvents.SessionSwitch -= OnSessionSwitch;
            checkTimer.Dispose();
            restartTimer.Dispose();
            Hide();
            frameTimer.Dispose();
            settings?.Dispose();
            tray.Dispose();
            displayWatcher.DestroyHandle();
        }
        base.Dispose(disposing);
    }
}

/// <summary>Hidden window that hears when the display turns off, and runs work on the main thread.</summary>
internal sealed class DisplayWatcher : NativeWindow
{
    private const int WM_POWERBROADCAST = 0x218, PBT_POWERSETTINGCHANGE = 0x8013;
    private readonly Action<bool> displayChanged;
    private readonly SynchronizationContext context;

    public DisplayWatcher(Action<bool> displayChanged)
    {
        this.displayChanged = displayChanged;
        CreateHandle(new CreateParams());
        context = SynchronizationContext.Current is WindowsFormsSynchronizationContext current ? current : new WindowsFormsSynchronizationContext();
        var consoleDisplayState = new Guid("6fe69556-704a-47a0-8f24-c28d936fda47");
        Native.RegisterPowerSettingNotification(Handle, ref consoleDisplayState, 0);
    }

    public void Post(Action action) => context.Post(_ => action(), null);

    protected override void WndProc(ref Message m)
    {
        // The only setting registered is the display state: a GUID, a length, then 0 for off, 1 on, 2 dimmed.
        if (m.Msg == WM_POWERBROADCAST && m.WParam == PBT_POWERSETTINGCHANGE && m.LParam != 0)
        {
            var state = Marshal.ReadInt32(m.LParam, 20);
            Post(() => displayChanged(state != 0));
        }
        base.WndProc(ref m);
    }
}
