# Christmas Snow

An app for Mac, and now Windows (beta), that lets snow, Santa hats, candy or your own images fall over the
desktop when the computer has been idle for a while. Clicks and typing pass through to the apps underneath.

![Snow, hats and candy falling over a dimmed Mac desktop, with twinkling Christmas lights along the top and snow settled on the windows and Dock](docs/demo.gif)

## Download for Mac

1. Download **ChristmasSnow.zip** from the
   [latest release](https://github.com/PanchalAnurag/christmas-snow/releases/latest) and unzip it.
2. Move **ChristmasSnow** to your Applications folder and open it.
3. macOS will say it can't verify the app, because it isn't notarized by Apple. Click **Done**, open
   **System Settings > Privacy & Security**, scroll down and click **Open Anyway**. You only do this once.

Look for the snowflake in the menu bar and choose **Snow Now**. If the icon is hidden, open the app again
to show Settings. Works on Apple and Intel Macs with macOS 14 or later.

## Download for Windows (beta)

1. Download **ChristmasSnow-windows-x64.zip** from the
   [beta release](https://github.com/PanchalAnurag/christmas-snow/releases/tag/v1.1.0-beta.1), right-click it
   and choose **Extract All**.
2. Open **ChristmasSnow.exe**. Keep the `Themes` folder next to it.
3. Windows may say it protected your PC, because the app isn't signed. Click **More info**, then
   **Run anyway**.

Click the snowflake near the clock for Settings, or right-click it and choose **Snow Now**. It may be behind
the **^** arrow. Works on 64-bit Windows 10 and 11, with nothing else to install.

This is a beta: it passes automated tests on Windows but has not been tried on many PCs. Please
[report any problems](https://github.com/PanchalAnurag/christmas-snow/issues).

## Build it yourself

### Mac

Needs the Xcode command line tools (`xcode-select --install`).

    scripts/build-app.sh
    open dist/ChristmasSnow.app

`scripts/build-app.sh --release` builds for both Apple and Intel Macs and makes the zip for a release.

### Windows

Needs the [.NET 10 SDK](https://dotnet.microsoft.com/download).

    dotnet run --project windows/ChristmasSnow
    dotnet test windows/SnowCore.Tests

## Behaviour

On Windows, read "taskbar" for "Dock" and "tray icon" for "menu bar".

- Snow starts after the idle delay (2 minutes by default). On input, no new flakes appear and the rest
  finish falling.
- **Snow Now** keeps snowing while you work, until you choose **Stop Snow**.
- **Christmas Lights**, **Snow on Windows**, **Snow on Dock** and **Dim Screen** can each be turned on or off from the menu
  bar or in Settings. They all fade away as soon as you are back.
- Snow builds up on windows over about two minutes, faster with a higher Amount. Moving a window shakes
  its snow off. Falling flakes pass in front of windows rather than landing on them.
- Snow settles on a Dock at the bottom of the screen. Its width is worked out from the icon size and count,
  because macOS only shares the exact position with apps that have the Accessibility permission. Minimized
  windows are not counted, so the drift is a little narrow when there are some.
- **Wind** slants the snow left or right, and **Twinkle speed** sets the pace of the lights.
- Snow does not start while an app keeps the display awake, such as a video or call. Tools like
  `caffeinate -d` count too. This can be turned off in Settings.
- Snow does not stop the display from sleeping, so pick a delay shorter than your display sleep time.

## Themes

**Add Images…** in Settings adds your images to a "My Images" theme. For more control, make a folder in
`~/Library/Application Support/ChristmasSnow/Themes` (on Windows, `%APPDATA%\ChristmasSnow\Themes`) with some images and a `theme.json`:

    { "name": "Stars", "images": ["star.png"], "size": 40, "speed": 110, "spin": 0.8, "density": 0.4 }

Only `name` and `images` are required. `size` is in points, `speed` in points per second, `spin` in
radians per second, and a `density` of 1 is normal snowfall. Images are scaled down to 256 pixels.

Redraw the built-in artwork with `swift scripts/make-art.swift Resources/Themes`.


## License

MIT. See [LICENSE](LICENSE).
