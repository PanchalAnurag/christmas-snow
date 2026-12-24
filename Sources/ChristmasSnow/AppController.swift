import AppKit
import Combine
import SnowCore
import SwiftUI

@MainActor
final class AppController: NSObject, NSApplicationDelegate, NSMenuDelegate, ObservableObject {
    let preferences = Preferences()
    @Published private(set) var themes: [Theme] = []

    private let store = AppController.makeStore()
    private let overlays = OverlayController()
    private var machine = SnowStateMachine()
    private var timer: Timer?
    private var statusItem: NSStatusItem?
    private var settingsWindow: NSWindow?
    private var subscriptions: Set<AnyCancellable> = []
    /// Reasons nobody can see the desktop: display asleep, locked, or screen saver running.
    private var hiddenReasons: Set<String> = []

    private static func makeStore() -> ThemeStore {
        let bundled = Bundle.main.resourceURL?.appendingPathComponent("Themes")
        // `swift run` has no app bundle, so fall back to the source folder.
        let builtIn = bundled.flatMap { FileManager.default.fileExists(atPath: $0.path) ? $0 : nil }
            ?? URL(fileURLWithPath: "Resources/Themes")
        let user = URL.applicationSupportDirectory.appendingPathComponent("ChristmasSnow/Themes")
        return ThemeStore(builtInDirectory: builtIn, userDirectory: user)
    }

    var currentTheme: Theme? {
        themes.first { $0.id == preferences.themeID } ?? themes.first
    }

    // MARK: Lifecycle

    func applicationDidFinishLaunching(_ notification: Notification) {
        reloadThemes()

        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "snowflake", accessibilityDescription: "Christmas Snow")
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        statusItem = item

        observeSystem()
        // Published values arrive before they are stored, so hop to the next run-loop pass.
        let p = preferences
        Publishers.Merge5(p.$themeID.map { _ in () }, p.$density.map { _ in () }, p.$size.map { _ in () },
                          p.$speed.map { _ in () }, p.$wind.map { _ in () })
            .dropFirst(5)
            .debounce(for: .milliseconds(250), scheduler: RunLoop.main)
            .sink { [weak self] in self?.restartIfSnowing() }
            .store(in: &subscriptions)

        // Decorations update live. The main queue, unlike the run loop, also runs while a slider is dragged.
        p.objectWillChange.receive(on: DispatchQueue.main)
            .sink { [weak self] in
                guard let self else { return }
                overlays.setDecor(decor)
            }
            .store(in: &subscriptions)

        scheduleTimer()
        if UserDefaults.standard.bool(forKey: "snowNow") { toggleSnow() }
    }

    /// Opening the app again shows settings, in case the menu bar icon is hidden.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        openSettings()
        return false
    }

    private func observeSystem() {
        let workspace = NSWorkspace.shared.notificationCenter
        let distributed = DistributedNotificationCenter.default()
        let pairs: [(NotificationCenter, String, String, String)] = [
            (workspace, NSWorkspace.screensDidSleepNotification.rawValue,
             NSWorkspace.screensDidWakeNotification.rawValue, "asleep"),
            (workspace, NSWorkspace.sessionDidResignActiveNotification.rawValue,
             NSWorkspace.sessionDidBecomeActiveNotification.rawValue, "switched"),
            (distributed, "com.apple.screenIsLocked", "com.apple.screenIsUnlocked", "locked"),
            (distributed, "com.apple.screensaver.didstart", "com.apple.screensaver.didstop", "saver"),
        ]
        for (center, begin, end, reason) in pairs {
            center.publisher(for: Notification.Name(begin)).receive(on: RunLoop.main)
                .sink { [weak self] _ in self?.setHidden(reason, true) }.store(in: &subscriptions)
            center.publisher(for: Notification.Name(end)).receive(on: RunLoop.main)
                .sink { [weak self] _ in self?.setHidden(reason, false) }.store(in: &subscriptions)
        }
        NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)
            .debounce(for: .milliseconds(500), scheduler: RunLoop.main)
            .sink { [weak self] _ in self?.restartIfSnowing() }
            .store(in: &subscriptions)
    }

    private func setHidden(_ reason: String, _ hidden: Bool) {
        if hidden { hiddenReasons.insert(reason) } else { hiddenReasons.remove(reason) }
        if hidden { transition { $0.reset() } }
    }

    // MARK: Snow

    private var now: TimeInterval { ProcessInfo.processInfo.systemUptime }

    private func tick() {
        guard hiddenReasons.isEmpty else { return }
        let idle = IdleMonitor.idleSeconds
        let blocked = preferences.skipDuringVideo && idle >= preferences.idleSeconds
            && IdleMonitor.displayIsKeptAwake
        transition {
            $0.update(now: now, idle: idle, threshold: preferences.idleSeconds,
                      enabled: !preferences.paused, blocked: blocked,
                      drainDuration: overlays.drainDuration)
        }
        if case .snowing = machine.state, preferences.windowSnow || preferences.dockSnow {
            overlays.updateWindows(WindowList.current())
        }
    }

    private func transition(_ change: (inout SnowStateMachine) -> Void) {
        let old = machine.state
        change(&machine)
        guard machine.state != old else { return }
        apply()
        scheduleTimer()
    }

    private func apply() {
        switch machine.state {
        case .waiting:
            overlays.hide()
        case .snowing:
            if let style { overlays.start(style: style, decor: decor) }
        case .draining:
            overlays.stop()
        }
    }

    private var style: SnowStyle? {
        currentTheme.map {
            SnowStyle(theme: $0, density: preferences.density, size: preferences.size, speed: preferences.speed,
                      wind: preferences.wind)
        }
    }

    private var decor: Decor {
        Decor(dim: preferences.dimEnabled ? preferences.dimAmount : 0,
              lights: preferences.lights, windowSnow: preferences.windowSnow,
              dockSnow: preferences.dockSnow, twinkle: preferences.twinkle)
    }

    /// Rebuilds the overlays after a settings or display change.
    private func restartIfSnowing() {
        switch machine.state {
        case .waiting: break
        case .snowing: overlays.hide(); apply()
        case .draining: transition { $0.reset() }
        }
    }

    /// Checks once a second while waiting, and faster during snow so it reacts promptly to input.
    private func scheduleTimer() {
        timer?.invalidate()
        let interval = machine.state == .waiting ? 1.0 : 0.25
        let timer = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        timer.tolerance = interval * 0.2
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    // MARK: Themes

    func reloadThemes() { themes = store.loadAll() }

    func addImages() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.allowsMultipleSelection = true
        panel.message = "Choose images to fall as snow. Transparent PNGs look best."
        panel.prompt = "Add"
        guard panel.runModal() == .OK else { return }
        do {
            try store.importImages(panel.urls)
            reloadThemes()
            preferences.themeID = ThemeStore.importedThemeID
            restartIfSnowing()
        } catch {
            NSAlert(error: error).runModal()
        }
    }

    func showThemeFolder() {
        try? FileManager.default.createDirectory(at: store.userDirectory, withIntermediateDirectories: true)
        NSWorkspace.shared.open(store.userDirectory)
    }

    // MARK: Menu

    func menuNeedsUpdate(_ menu: NSMenu) {
        reloadThemes()
        menu.removeAllItems()
        func add(_ title: String, _ action: Selector, key: String = "", to target: NSMenu) -> NSMenuItem {
            let item = target.addItem(withTitle: title, action: action, keyEquivalent: key)
            item.target = self
            return item
        }
        var snowing = false
        if case .snowing = machine.state { snowing = true }
        _ = add(snowing ? "Stop Snow" : "Snow Now", #selector(toggleSnow), to: menu)
        add("Pause Automatic Snow", #selector(togglePause), to: menu).state = preferences.paused ? .on : .off
        menu.addItem(.separator())

        let themeMenu = NSMenu()
        for theme in themes {
            let item = add(theme.name, #selector(chooseTheme), to: themeMenu)
            item.representedObject = theme.id
            item.state = theme.id == currentTheme?.id ? .on : .off
        }
        menu.addItem(withTitle: "Theme", action: nil, keyEquivalent: "").submenu = themeMenu
        add("Christmas Lights", #selector(toggleLights), to: menu).state = preferences.lights ? .on : .off
        add("Snow on Windows", #selector(toggleWindowSnow), to: menu).state = preferences.windowSnow ? .on : .off
        add("Snow on Dock", #selector(toggleDockSnow), to: menu).state = preferences.dockSnow ? .on : .off
        add("Dim Screen", #selector(toggleDim), to: menu).state = preferences.dimEnabled ? .on : .off
        menu.addItem(.separator())
        _ = add("Settings…", #selector(openSettings), key: ",", to: menu)
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit Christmas Snow", action: #selector(NSApplication.terminate), keyEquivalent: "q")
    }

    @objc private func toggleSnow() {
        transition {
            if case .snowing = $0.state {
                $0.stop(now: now, drainDuration: overlays.drainDuration)
            } else {
                $0.startManually()
            }
        }
    }

    @objc private func togglePause() { preferences.paused.toggle() }

    @objc private func toggleLights() { preferences.lights.toggle() }
    @objc private func toggleWindowSnow() { preferences.windowSnow.toggle() }
    @objc private func toggleDockSnow() { preferences.dockSnow.toggle() }
    @objc private func toggleDim() { preferences.dimEnabled.toggle() }

    @objc private func chooseTheme(_ sender: NSMenuItem) {
        if let id = sender.representedObject as? String { preferences.themeID = id }
    }

    @objc func openSettings() {
        reloadThemes()
        if settingsWindow == nil {
            let window = NSWindow(contentViewController: NSHostingController(
                rootView: SettingsView(controller: self, preferences: preferences, loginItem: LoginItem())))
            window.title = "Christmas Snow"
            window.styleMask = [.titled, .closable]
            window.isReleasedWhenClosed = false
            window.center()
            settingsWindow = window
        }
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow?.makeKeyAndOrderFront(nil)
    }
}
