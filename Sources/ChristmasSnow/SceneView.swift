import AppKit
import SnowCore

/// The optional extras around the falling snow.
struct Decor: Equatable {
    /// 0 is off; 1 would be fully black.
    var dim: Double
    var lights: Bool
    var windowSnow: Bool
}

/// Everything drawn on one screen. Back to front: dimming, snow on windows, falling snow, lights.
final class SceneView: NSView {
    var drainDuration: TimeInterval { max(flakes.maxLifetime, 2) }

    private let flakes: SnowEmitterView
    private let dimLayer = CALayer()
    private let piles = SnowPileLayer()
    private let lights: LightsLayer
    private let displayBounds: CGRect
    private var decor: Decor
    private var active = false

    init(screen: NSScreen, style: SnowStyle, decor: Decor) {
        let frame = NSRect(origin: .zero, size: screen.frame.size)
        let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID
        displayBounds = CGDisplayBounds(number ?? CGMainDisplayID())
        flakes = SnowEmitterView(frame: frame, style: style)
        lights = LightsLayer(width: frame.width, scale: screen.backingScaleFactor)
        self.decor = decor
        super.init(frame: frame)
        wantsLayer = true

        let menuBarHeight = screen.frame.maxY - screen.visibleFrame.maxY
        let back = NSView(frame: frame)
        back.wantsLayer = true
        dimLayer.frame = bounds
        dimLayer.backgroundColor = CGColor(srgbRed: 0.01, green: 0.02, blue: 0.07, alpha: 1)
        dimLayer.opacity = 0
        piles.frame = bounds
        piles.menuBarHeight = menuBarHeight
        piles.growDuration = 120 / style.density
        back.layer?.addSublayer(dimLayer)
        back.layer?.addSublayer(piles)

        let front = NSView(frame: frame)
        front.wantsLayer = true
        lights.anchorPoint = CGPoint(x: 0, y: 1)
        lights.position = CGPoint(x: 0, y: bounds.height - menuBarHeight)
        lights.opacity = 0
        front.layer?.addSublayer(lights)

        [back, flakes, front].forEach(addSubview)
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    func setActive(_ active: Bool) {
        self.active = active
        flakes.setEmitting(active)
        refreshDecor()
    }

    func setDecor(_ decor: Decor) {
        self.decor = decor
        refreshDecor()
    }

    func updateWindows(_ windows: [WindowInfo]) {
        guard active, decor.windowSnow else { return }
        piles.update(windows: windows, screen: displayBounds)
    }

    private func refreshDecor() {
        // Ease in gently, but get out of the way quickly once the user is back.
        CATransaction.begin()
        CATransaction.setAnimationDuration(active ? 2 : 0.8)
        dimLayer.opacity = active ? Float(decor.dim) : 0
        lights.opacity = active && decor.lights ? 1 : 0
        CATransaction.commit()
        if !active || !decor.windowSnow { piles.melt() }
    }
}
