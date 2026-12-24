# Runs the real app on this PC, checks when it snows, and saves screenshots.
# Made for throwaway test machines: it replaces the app's saved settings.
param([Parameter(Mandatory)] [string] $App, [Parameter(Mandatory)] [string] $Pictures)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing, System.Windows.Forms
Add-Type -Namespace Win -Name Api -MemberDefinition @'
[DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern IntPtr FindWindow(string cls, string title);
[DllImport("user32.dll")] public static extern bool MoveWindow(IntPtr h, int x, int y, int w, int t, bool repaint);
[DllImport("user32.dll")] public static extern void mouse_event(uint flags, int x, int y, uint data, UIntPtr extra);
[DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
[DllImport("kernel32.dll")] public static extern uint SetThreadExecutionState(uint flags);
[DllImport("user32.dll")] public static extern IntPtr WindowFromPoint(System.Drawing.Point p);
[StructLayout(LayoutKind.Sequential)] public struct Rect { public int Left, Top, Right, Bottom; }
[DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out Rect r);
'@ -ReferencedAssemblies System.Drawing.Primitives
[void][Win.Api]::SetProcessDPIAware()
$App = (Resolve-Path $App).Path
New-Item -ItemType Directory -Force $Pictures | Out-Null
$failed = $false

function Save-Screen($name) {
    $b = [Windows.Forms.Screen]::PrimaryScreen.Bounds
    $image = New-Object Drawing.Bitmap $b.Width, $b.Height
    $g = [Drawing.Graphics]::FromImage($image)
    $g.CopyFromScreen($b.Location, [Drawing.Point]::Empty, $b.Size)
    $image.Save((Join-Path $Pictures "$name.png"))
    $g.Dispose(); $image.Dispose()
}
function Overlay { [Win.Api]::FindWindow([NullString]::Value, 'Christmas Snow Overlay') }
function Check($what, $ok) {
    Write-Host ("{0}  {1}" -f $(if ($ok) { 'ok    ' } else { 'FAILED' }), $what)
    if (-not $ok) { $script:failed = $true }
}
function Start-App($settings, [string[]] $options) {
    New-Item -ItemType Directory -Force "$env:APPDATA\ChristmasSnow" | Out-Null
    $settings | ConvertTo-Json | Set-Content "$env:APPDATA\ChristmasSnow\settings.json"
    if ($options) { Start-Process $App -ArgumentList $options -PassThru } else { Start-Process $App -PassThru }
}
function Touch-Mouse { [Win.Api]::mouse_event(1, 1, 0, 0, [UIntPtr]::Zero) }

# Two windows for the snow to settle on.
$windows = @()
foreach ($r in @(@(80, 120, 520, 320), @(380, 260, 560, 330))) {
    $p = Start-Process notepad -PassThru
    Start-Sleep 2; $p.Refresh()
    [void][Win.Api]::MoveWindow($p.MainWindowHandle, $r[0], $r[1], $r[2], $r[3], $true)
    $windows += $p
}

# 1. Snow Now, with everything on. Three times the flakes also makes the drifts grow three times as fast.
$p = Start-App @{ ThemeId = 'builtin:Christmas Mix'; Density = 3.0; Speed = 1.5 } '--snow-now'
Start-Sleep 5
Check 'Snow Now shows the overlay' ((Overlay) -ne 0)
Check 'Clicks go to what is underneath' ([Win.Api]::WindowFromPoint((New-Object Drawing.Point 200, 300)) -ne (Overlay))
$cpu = $p.TotalProcessorTime.TotalSeconds
Start-Sleep 35
$p.Refresh()
Write-Host ("CPU while snowing: {0:N1}% of one core (no graphics card here)" -f (($p.TotalProcessorTime.TotalSeconds - $cpu) / 35 * 100))
Write-Host ("Memory: {0:N0} MB" -f ($p.WorkingSet64 / 1MB))
Save-Screen 'snow'
Start-Process $App; Start-Sleep 4
Check 'Opening it again shows Settings' ([Win.Api]::FindWindow([NullString]::Value, 'Christmas Snow') -ne 0)
$r = New-Object Win.Api+Rect
[void][Win.Api]::GetWindowRect([Win.Api]::FindWindow([NullString]::Value, 'Christmas Snow'), [ref]$r)
$area = [Windows.Forms.Screen]::PrimaryScreen.WorkingArea
Check 'Settings fits on the screen' ($r.Top -ge $area.Top -and $r.Bottom -le $area.Bottom)
Save-Screen 'settings'
Check 'Still running' (-not $p.HasExited)
Stop-Process $p; Start-Sleep 1

# 2. Snow starts when idle and drains after input.
$p = Start-App @{ IdleSeconds = 6.0; Speed = 2.0; SkipDuringVideo = $false } $null
Touch-Mouse; Start-Sleep 3
Check 'No snow while in use' ((Overlay) -eq 0)
Start-Sleep 8
Check 'Snow starts when idle' ((Overlay) -ne 0)
Touch-Mouse; Start-Sleep 3
Save-Screen 'draining'
for ($i = 0; $i -lt 12 -and (Overlay) -ne 0; $i++) { Touch-Mouse; Start-Sleep 3 }
Check 'Overlay closes after the last flake' ((Overlay) -eq 0)
Stop-Process $p; Start-Sleep 1

# 3. A program that keeps the display on, as video players do, prevents snow.
[void][Win.Api]::SetThreadExecutionState([uint32]2147483650)
$p = Start-App @{ IdleSeconds = 4.0 } $null
Start-Sleep 9
Check 'No snow while the display is kept on' ((Overlay) -eq 0)
[void][Win.Api]::SetThreadExecutionState([uint32]2147483648)
Start-Sleep 4
Check 'Snow starts once the display is released' ((Overlay) -ne 0)
Stop-Process $p

$windows | Stop-Process
if ($failed) { exit 1 }
