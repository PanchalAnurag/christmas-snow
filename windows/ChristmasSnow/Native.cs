using System.Runtime.InteropServices;
using System.Text;
using SnowCore;

namespace ChristmasSnow;

/// <summary>Calls into Windows that .NET does not wrap.</summary>
internal static class Native
{
    public const int WS_POPUP = unchecked((int)0x80000000);
    public const int WS_EX_TOPMOST = 0x8, WS_EX_TRANSPARENT = 0x20, WS_EX_TOOLWINDOW = 0x80, WS_EX_LAYERED = 0x80000,
                     WS_EX_NOREDIRECTIONBITMAP = 0x200000, WS_EX_NOACTIVATE = 0x8000000;
    public const int WM_NCHITTEST = 0x84, HTTRANSPARENT = -1;

    /// <summary>Seconds since the last keyboard or mouse input.</summary>
    public static double IdleSeconds()
    {
        var info = new LASTINPUTINFO { cbSize = (uint)Marshal.SizeOf<LASTINPUTINFO>() };
        // Unsigned subtraction stays right when the tick count wraps after 49 days.
        return GetLastInputInfo(ref info) ? unchecked((uint)Environment.TickCount - info.dwTime) / 1000.0 : 0;
    }

    /// <summary>True while an app keeps the display on, or a full-screen app or presentation is running.</summary>
    public static bool IsDisplayInUse()
    {
        const int SystemExecutionState = 16;
        const uint ES_DISPLAY_REQUIRED = 2;
        if (CallNtPowerInformation(SystemExecutionState, 0, 0, out var state, sizeof(uint)) == 0
            && (state & ES_DISPLAY_REQUIRED) != 0) return true;
        // 2: busy with a full-screen app, 3: full-screen Direct3D, 4: presentation mode.
        return SHQueryUserNotificationState(out var activity) == 0 && activity is 2 or 3 or 4;
    }

    public static bool IsScreenSaverRunning()
    {
        const uint SPI_GETSCREENSAVERRUNNING = 0x72;
        return SystemParametersInfo(SPI_GETSCREENSAVERRUNNING, 0, out var running, 0) && running != 0;
    }

    /// <summary>Ordinary visible windows, front to back.</summary>
    public static List<WindowInfo> Windows()
    {
        var windows = new List<WindowInfo>();
        EnumWindows((hwnd, _) =>
        {
            if (!IsWindowVisible(hwnd) || IsIconic(hwnd)) return true;
            if ((GetWindowLong(hwnd, -20) & (WS_EX_TRANSPARENT | WS_EX_TOOLWINDOW)) != 0) return true;
            // Cloaked windows, such as those on other virtual desktops, count as visible but are not drawn.
            if (DwmGetWindowAttribute(hwnd, 14, out int cloaked, sizeof(int)) == 0 && cloaked != 0) return true;
            if (ClassName(hwnd) is "Progman" or "WorkerW" or "Shell_TrayWnd" or "Shell_SecondaryTrayWnd") return true;
            // The frame as drawn, without the invisible resize border.
            if (DwmGetWindowAttribute(hwnd, 9, out RECT r, Marshal.SizeOf<RECT>()) != 0) return true;
            if (r.Right - r.Left >= 100 && r.Bottom - r.Top >= 50) windows.Add(new WindowInfo(hwnd, r.ToBox(), 8));
            return true;
        }, 0);
        return windows;
    }

    /// <summary>Taskbars on every display.</summary>
    public static List<WindowInfo> Taskbars()
    {
        var bars = new List<WindowInfo>();
        foreach (var name in new[] { "Shell_TrayWnd", "Shell_SecondaryTrayWnd" })
            for (nint hwnd = 0; (hwnd = FindWindowEx(0, hwnd, name, null)) != 0;)
                if (IsWindowVisible(hwnd) && GetWindowRect(hwnd, out var r)) bars.Add(new WindowInfo(hwnd, r.ToBox()));
        return bars;
    }

    private static string ClassName(nint hwnd)
    {
        var text = new StringBuilder(64);
        GetClassName(hwnd, text, text.Capacity);
        return text.ToString();
    }

    public static double ScaleOf(Screen screen)
    {
        var centre = new POINT { X = screen.Bounds.X + screen.Bounds.Width / 2, Y = screen.Bounds.Y + screen.Bounds.Height / 2 };
        return GetDpiForMonitor(MonitorFromPoint(centre, 2), 0, out var dpi, out _) == 0 ? dpi / 96.0 : 1;
    }

    /// <summary>Shows a window above all others without giving it focus.</summary>
    public static void ShowOnTop(nint hwnd, Rectangle bounds)
    {
        // Stops Windows from treating the overlay as a full-screen app, which would hide the taskbar.
        SetProp(hwnd, "NonRudeHWND", 1);
        SetLayeredWindowAttributes(hwnd, 0, 255, 2);
        const uint SWP_NOACTIVATE = 0x10, SWP_SHOWWINDOW = 0x40;
        SetWindowPos(hwnd, -1, bounds.X, bounds.Y, bounds.Width, bounds.Height, SWP_NOACTIVATE | SWP_SHOWWINDOW);
    }

    [StructLayout(LayoutKind.Sequential)]
    private struct LASTINPUTINFO { public uint cbSize, dwTime; }

    [StructLayout(LayoutKind.Sequential)]
    private struct POINT { public int X, Y; }

    [StructLayout(LayoutKind.Sequential)]
    private struct RECT
    {
        public int Left, Top, Right, Bottom;
        public readonly Box ToBox() => new(Left, Top, Right, Bottom);
    }

    private delegate bool EnumWindowsProc(nint hwnd, nint lParam);

    [DllImport("user32")] private static extern bool GetLastInputInfo(ref LASTINPUTINFO info);
    [DllImport("user32")] private static extern bool EnumWindows(EnumWindowsProc callback, nint lParam);
    [DllImport("user32")] private static extern bool IsWindowVisible(nint hwnd);
    [DllImport("user32")] private static extern bool IsIconic(nint hwnd);
    [DllImport("user32")] private static extern int GetWindowLong(nint hwnd, int index);
    [DllImport("user32")] private static extern bool GetWindowRect(nint hwnd, out RECT rect);
    [DllImport("user32", CharSet = CharSet.Unicode)] private static extern int GetClassName(nint hwnd, StringBuilder text, int count);
    [DllImport("user32", CharSet = CharSet.Unicode)] private static extern nint FindWindowEx(nint parent, nint after, string? className, string? title);
    [DllImport("user32", CharSet = CharSet.Unicode, EntryPoint = "SystemParametersInfoW")] private static extern bool SystemParametersInfo(uint action, uint param, out int value, uint flags);
    [DllImport("user32", CharSet = CharSet.Unicode)] private static extern bool SetProp(nint hwnd, string name, nint value);
    [DllImport("user32")] private static extern bool SetLayeredWindowAttributes(nint hwnd, uint key, byte alpha, uint flags);
    [DllImport("user32")] private static extern bool SetWindowPos(nint hwnd, nint after, int x, int y, int width, int height, uint flags);
    [DllImport("user32")] private static extern nint MonitorFromPoint(POINT point, uint flags);
    [DllImport("user32")] public static extern nint RegisterPowerSettingNotification(nint recipient, ref Guid setting, uint flags);
    [DllImport("shcore")] private static extern int GetDpiForMonitor(nint monitor, int type, out uint x, out uint y);
    [DllImport("shell32")] private static extern int SHQueryUserNotificationState(out int state);
    [DllImport("powrprof")] private static extern int CallNtPowerInformation(int level, nint input, uint inputSize, out uint output, uint outputSize);
    [DllImport("dwmapi")] private static extern int DwmGetWindowAttribute(nint hwnd, int attribute, out int value, int size);
    [DllImport("dwmapi")] private static extern int DwmGetWindowAttribute(nint hwnd, int attribute, out RECT value, int size);
}
