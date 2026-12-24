using System.Diagnostics;
using Microsoft.Win32;

namespace ChristmasSnow;

internal sealed class SettingsForm : Form
{
    private const string RunKey = @"Software\Microsoft\Windows\CurrentVersion\Run", RunName = "ChristmasSnow";
    private static readonly (string Text, double Seconds)[] Delays =
    [
        ("10 seconds", 10), ("30 seconds", 30), ("1 minute", 60), ("2 minutes", 120),
        ("5 minutes", 300), ("10 minutes", 600), ("15 minutes", 900), ("30 minutes", 1800),
    ];

    private readonly AppController app;
    private readonly TableLayoutPanel table = new()
    {
        ColumnCount = 2, AutoSize = true, AutoSizeMode = AutoSizeMode.GrowAndShrink, Padding = new Padding(16), Dock = DockStyle.Top,
    };
    private readonly ComboBox delay = new() { DropDownStyle = ComboBoxStyle.DropDownList, Width = 230 };
    private readonly ComboBox theme = new() { DropDownStyle = ComboBoxStyle.DropDownList, Width = 230 };
    /// <summary>Copies each preference into its control.</summary>
    private readonly List<Action> refresh = [];
    private bool refreshing;

    private Preferences P => app.Preferences;

    public SettingsForm(AppController app)
    {
        this.app = app;
        SuspendLayout();
        AutoScaleDimensions = new SizeF(96, 96);
        AutoScaleMode = AutoScaleMode.Dpi;
        Text = "Christmas Snow";
        Icon = new Icon(typeof(SettingsForm).Assembly.GetManifestResourceStream("snow.ico")!);
        Font = SystemFonts.MessageBoxFont!;
        FormBorderStyle = FormBorderStyle.FixedSingle;
        MaximizeBox = MinimizeBox = false;
        StartPosition = FormStartPosition.Manual;
        AutoScroll = true;
        Controls.Add(table);

        Heading("When");
        Row("Start after", delay);
        delay.Items.AddRange(Delays.Select(d => (object)d.Text).ToArray());
        delay.SelectedIndexChanged += (_, _) => Changed(false, () => P.IdleSeconds = Delays[delay.SelectedIndex].Seconds);
        refresh.Add(() => delay.SelectedIndex = Array.FindIndex(Delays, d => d.Seconds == P.IdleSeconds));
        Check("Don’t start during videos and calls", () => P.SkipDuringVideo, v => P.SkipDuringVideo = v);
        Check("Open when I sign in", OpensAtSignIn, SetOpensAtSignIn);

        Heading("What falls");
        Row("Theme", theme);
        theme.SelectedIndexChanged += (_, _) => Changed(true, () => P.ThemeId = app.Themes[theme.SelectedIndex].Id);
        refresh.Add(() =>
        {
            theme.Items.Clear();
            theme.Items.AddRange(app.Themes.Select(t => (object)t.Manifest.Name).ToArray());
            theme.SelectedIndex = app.CurrentTheme is { } t ? app.Themes.IndexOf(t) : -1;
        });
        var buttons = new FlowLayoutPanel { AutoSize = true, Margin = Padding.Empty };
        buttons.Controls.Add(MakeButton("Add images…", () => { app.AddImages(this); ShowPreferences(); }));
        buttons.Controls.Add(MakeButton("Show theme folder", () =>
        {
            Directory.CreateDirectory(ThemeStore.UserFolder);
            Process.Start(new ProcessStartInfo(ThemeStore.UserFolder) { UseShellExecute = true })?.Dispose();
        }));
        Row("", buttons);

        Heading("Decorations");
        Check("Christmas lights", () => P.Lights, v => P.Lights = v);
        Slider("Twinkle speed", 0.25, 3, () => P.Twinkle, v => P.Twinkle = v, restart: false);
        Check("Snow settles on windows", () => P.WindowSnow, v => P.WindowSnow = v);
        Check("Snow settles on the taskbar", () => P.TaskbarSnow, v => P.TaskbarSnow = v);
        Check("Dim the screen", () => P.Dim, v => P.Dim = v);
        Slider("Darkness", 0.1, 0.8, () => P.DimAmount, v => P.DimAmount = v, restart: false);

        Heading("Look");
        Slider("Amount", 0.25, 3, () => P.Density, v => P.Density = v);
        Slider("Size", 0.5, 2, () => P.Size, v => P.Size = v);
        Slider("Speed", 0.5, 2, () => P.Speed, v => P.Speed = v);
        Slider("Wind (left to right)", -1, 1, () => P.Wind, v => P.Wind = v);
        Row("", MakeButton("No wind", () => { P.Wind = 0; app.PreferencesChanged(restart: true); ShowPreferences(); }));

        ShowPreferences();
        ResumeLayout(true);
        FitToContent();
    }

    protected override void OnDpiChanged(DpiChangedEventArgs e)
    {
        base.OnDpiChanged(e);
        FitToContent();
    }

    private void FitToContent()
    {
        var size = table.GetPreferredSize(Size.Empty);
        var area = Screen.FromControl(this).WorkingArea;
        var room = area.Height - 80;
        ClientSize = new Size(size.Width + (size.Height > room ? SystemInformation.VerticalScrollBarWidth : 0), Math.Min(size.Height, room));
        // Centre before it first appears; afterwards leave it where the user put it.
        if (!Visible) Location = new Point(area.Left + (area.Width - Width) / 2, area.Top + (area.Height - Height) / 2);
    }

    public void ShowPreferences()
    {
        if (IsDisposed) return;
        refreshing = true;
        foreach (var action in refresh) action();
        refreshing = false;
    }

    private void Changed(bool restart, Action change)
    {
        if (refreshing) return;
        change();
        app.PreferencesChanged(restart);
    }

    private void Heading(string text)
    {
        var label = new Label { Text = text, AutoSize = true, Font = new Font(Font, FontStyle.Bold), Margin = new Padding(3, 12, 3, 4) };
        table.Controls.Add(label);
        table.SetColumnSpan(label, 2);
    }

    private void Row(string text, Control control)
    {
        table.Controls.Add(new Label { Text = text, AutoSize = true, Anchor = AnchorStyles.Left });
        control.AccessibleName = text.Length > 0 ? text : control.Text;
        table.Controls.Add(control);
    }

    private void Check(string text, Func<bool> get, Action<bool> set)
    {
        var box = new CheckBox { Text = text, AutoSize = true };
        box.CheckedChanged += (_, _) => Changed(false, () => set(box.Checked));
        refresh.Add(() => box.Checked = get());
        table.Controls.Add(box);
        table.SetColumnSpan(box, 2);
    }

    private void Slider(string text, double low, double high, Func<double> get, Action<double> set, bool restart = true)
    {
        var bar = new TrackBar { Minimum = 0, Maximum = 100, TickStyle = TickStyle.None, AutoSize = false, Width = 230, Height = 28 };
        bar.ValueChanged += (_, _) => Changed(restart, () => set(low + (high - low) * bar.Value / 100));
        refresh.Add(() => bar.Value = Math.Clamp((int)Math.Round((get() - low) / (high - low) * 100), 0, 100));
        Row(text, bar);
    }

    private static Button MakeButton(string text, Action click)
    {
        var button = new Button { Text = text, AutoSize = true };
        button.Click += (_, _) => click();
        return button;
    }

    private static bool OpensAtSignIn()
    {
        using var key = Registry.CurrentUser.OpenSubKey(RunKey);
        return key?.GetValue(RunName) is not null;
    }

    private static void SetOpensAtSignIn(bool on)
    {
        using var key = Registry.CurrentUser.CreateSubKey(RunKey);
        if (on) key.SetValue(RunName, $"\"{Environment.ProcessPath}\"");
        else key.DeleteValue(RunName, false);
    }
}
