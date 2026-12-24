import Combine
import Foundation

/// User settings, saved to UserDefaults on every change.
final class Preferences: ObservableObject {
    @Published var idleSeconds: Double { didSet { defaults.set(idleSeconds, forKey: "idleSeconds") } }
    @Published var density: Double { didSet { defaults.set(density, forKey: "density") } }
    @Published var size: Double { didSet { defaults.set(size, forKey: "size") } }
    @Published var speed: Double { didSet { defaults.set(speed, forKey: "speed") } }
    @Published var themeID: String { didSet { defaults.set(themeID, forKey: "themeID") } }
    @Published var skipDuringVideo: Bool { didSet { defaults.set(skipDuringVideo, forKey: "skipDuringVideo") } }
    @Published var dimEnabled: Bool { didSet { defaults.set(dimEnabled, forKey: "dimEnabled") } }
    @Published var dimAmount: Double { didSet { defaults.set(dimAmount, forKey: "dimAmount") } }
    @Published var lights: Bool { didSet { defaults.set(lights, forKey: "lights") } }
    @Published var windowSnow: Bool { didSet { defaults.set(windowSnow, forKey: "windowSnow") } }
    @Published var paused: Bool { didSet { defaults.set(paused, forKey: "paused") } }

    private let defaults = UserDefaults.standard

    init() {
        defaults.register(defaults: [
            "idleSeconds": 120.0, "density": 1.0, "size": 1.0, "speed": 1.0,
            "themeID": "builtin:Snowflakes", "skipDuringVideo": true, "paused": false,
            "dimEnabled": true, "dimAmount": 0.4, "lights": true, "windowSnow": true,
        ])
        idleSeconds = max(1, defaults.double(forKey: "idleSeconds"))
        density = min(max(defaults.double(forKey: "density"), 0.25), 3)
        size = min(max(defaults.double(forKey: "size"), 0.5), 2)
        speed = min(max(defaults.double(forKey: "speed"), 0.5), 2)
        themeID = defaults.string(forKey: "themeID") ?? "builtin:Snowflakes"
        skipDuringVideo = defaults.bool(forKey: "skipDuringVideo")
        dimEnabled = defaults.bool(forKey: "dimEnabled")
        dimAmount = min(max(defaults.double(forKey: "dimAmount"), 0.1), 0.8)
        lights = defaults.bool(forKey: "lights")
        windowSnow = defaults.bool(forKey: "windowSnow")
        paused = defaults.bool(forKey: "paused")
    }
}
