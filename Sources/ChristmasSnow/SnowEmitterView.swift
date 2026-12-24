import AppKit
import SnowCore

/// What to draw: a theme with the user's multipliers applied.
struct SnowStyle {
    var theme: Theme
    var density: Double
    var size: Double
    var speed: Double
    /// -1 to 1; positive blows to the right.
    var wind: Double
}

extension SnowStyle {
    /// Slant of the falling snow away from vertical, up to about 40 degrees.
    var windAngle: Double { atan(wind * 0.85) }
}

/// Snow for one screen. The window server animates the particles, so the app does no per-frame work.
final class SnowEmitterView: NSView {
    /// Time the slowest flake needs to leave the screen.
    private(set) var maxLifetime: TimeInterval = 0
    private let emitter = CAEmitterLayer()

    init(frame: NSRect, style: SnowStyle) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.masksToBounds = true

        let flakeSize = style.theme.manifest.size * style.size
        emitter.frame = bounds
        emitter.emitterShape = .line
        // Start flakes upwind, over a wider line, so slanted snow still fills the whole screen.
        let windDrift = tan(style.windAngle) * bounds.height
        emitter.emitterPosition = CGPoint(x: bounds.midX - windDrift / 2, y: bounds.maxY + flakeSize)
        emitter.emitterSize = CGSize(width: bounds.width * 1.2 + abs(windDrift), height: 0)
        emitter.emitterCells = makeCells(style: style, flakeSize: flakeSize)
        // Without this the layer behaves as if it had been snowing since boot.
        emitter.beginTime = CACurrentMediaTime()
        layer?.addSublayer(emitter)
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    /// At 0, existing flakes finish falling and no new ones appear.
    func setEmitting(_ on: Bool) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        emitter.birthRate = on ? 1 : 0
        CATransaction.commit()
    }

    private func makeCells(style: SnowStyle, flakeSize: Double) -> [CAEmitterCell] {
        // Far to near: distant flakes are smaller, slower, fainter and more numerous.
        let depths: [(scale: Double, speed: Double, alpha: Double, share: Double)] = [
            (0.4, 0.5, 0.7, 0.45), (0.65, 0.72, 0.85, 0.33), (1, 1, 1, 0.22),
        ]
        let images = style.theme.images
        let lineWidth = emitter.emitterSize.width / 1.2
        let flakesPerSecond = lineWidth / 1440 * 22 * style.theme.manifest.density * style.density
        let halfAngle = 0.12
        let fall = bounds.height + flakeSize * 2.5

        var cells: [CAEmitterCell] = []
        for (d, depth) in depths.enumerated() {
            for (i, image) in images.enumerated() {
                // Wind adds sideways speed without slowing the fall.
                let speed = style.theme.manifest.speed * style.speed * depth.speed / cos(style.windAngle)
                let lifetime = fall / (speed * 0.8 * cos(abs(style.windAngle) + halfAngle))
                maxLifetime = max(maxLifetime, lifetime)

                let cell = CAEmitterCell()
                cell.contents = image
                cell.minificationFilter = CALayerContentsFilter.trilinear.rawValue
                cell.birthRate = Float(flakesPerSecond * depth.share / Double(images.count))
                cell.lifetime = Float(lifetime)
                cell.velocity = speed
                cell.velocityRange = speed * 0.2
                cell.emissionLongitude = SnowEmitterView.down + style.windAngle
                cell.emissionRange = halfAngle
                // Neighbouring cells curve opposite ways, up to 70 points over a full fall.
                cell.xAcceleration = ((d + i).isMultiple(of: 2) ? 1 : -1) * 140 / (lifetime * lifetime)
                cell.spinRange = style.theme.manifest.spin
                cell.scale = flakeSize * depth.scale / Double(max(image.width, image.height))
                cell.scaleRange = cell.scale * 0.25
                cell.color = CGColor(gray: 1, alpha: depth.alpha)
                cells.append(cell)
            }
        }
        return cells
    }

    /// A line emitter measures angles from its own normal, so 0 is straight down here, not -π/2.
    private static let down: CGFloat = 0
}
