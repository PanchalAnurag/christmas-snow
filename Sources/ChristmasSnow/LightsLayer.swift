import AppKit

/// A string of twinkling bulbs. The layer's top edge is where the wire hangs from.
final class LightsLayer: CALayer {
    static let height: CGFloat = 110

    private static let colors: [NSColor] = [
        NSColor(srgbRed: 1, green: 0.18, blue: 0.2, alpha: 1), // red
        NSColor(srgbRed: 1, green: 0.76, blue: 0.2, alpha: 1), // gold
        NSColor(srgbRed: 0.2, green: 0.85, blue: 0.4, alpha: 1), // green
        NSColor(srgbRed: 0.3, green: 0.35, blue: 1, alpha: 1), // blue --> Purple
        NSColor(srgbRed: 1, green: 0.45, blue: 0.75, alpha: 1), // pink 
    ]

    /// Holds the bulbs, so twinkling can speed up without affecting the string's own fades.
    private let bulbs = CALayer()

    /// 1 is the normal pace.
    func setTwinkleSpeed(_ speed: Double) {
        // Restart the bulbs' clock from its current time, so they carry on instead of jumping.
        let now = CACurrentMediaTime()
        let elapsed = bulbs.convertTime(now, from: nil)
        bulbs.speed = Float(speed)
        bulbs.timeOffset = elapsed
        bulbs.beginTime = now
    }

    init(width: CGFloat, scale: CGFloat) {
        super.init()
        bounds = CGRect(x: 0, y: 0, width: width, height: Self.height)

        let swags = max(1, (width / 260).rounded())
        let swagWidth = width / swags
        func wireY(_ x: CGFloat) -> CGFloat {
            let t = (x / swagWidth).truncatingRemainder(dividingBy: 1)
            return Self.height - 2 - 26 * 4 * t * (1 - t)
        }

        let path = CGMutablePath()
        path.move(to: CGPoint(x: 0, y: wireY(0)))
        for x in stride(from: 4, through: width + 4, by: 4) { path.addLine(to: CGPoint(x: x, y: wireY(x))) }
        let wire = CAShapeLayer()
        wire.path = path
        wire.fillColor = nil
        wire.strokeColor = CGColor(srgbRed: 0.07, green: 0.25, blue: 0.14, alpha: 1)
        wire.lineWidth = 3.5
        addSublayer(wire)
        bulbs.frame = bounds
        addSublayer(bulbs)

        let off = Self.colors.map { Self.bulb($0, lit: false, scale: scale * Self.bulbScale) }
        let on = Self.colors.map { Self.bulb($0, lit: true, scale: scale * Self.bulbScale) }
        let perSwag = 5
        for i in 0..<(Int(swags) * perSwag) {
            let x = (CGFloat(i) + 0.5) * swagWidth / CGFloat(perSwag)
            let color = i % Self.colors.count
            for (image, lit) in [(off[color], false), (on[color], true)] {
                let bulb = CALayer()
                bulb.contents = image
                bulb.contentsScale = scale * Self.bulbScale
                bulb.bounds = CGRect(x: 0, y: 0, width: Self.bulbSize.width * Self.bulbScale,
                                     height: Self.bulbSize.height * Self.bulbScale)
                // Anchored at the socket, where the bulb meets the wire.
                bulb.anchorPoint = CGPoint(x: 0.5, y: Self.socketTop / Self.bulbSize.height)
                bulb.position = CGPoint(x: x, y: wireY(x) + 1)
                bulb.transform = CATransform3DMakeRotation(CGFloat.random(in: -0.15...0.15), 0, 0, 1)
                if lit {
                    bulb.transform = bulbs.sublayers!.last!.transform
                    bulb.add(Self.twinkle(), forKey: "twinkle")
                }
                bulbs.addSublayer(bulb)
            }
        }
    }

    override init(layer: Any) { super.init(layer: layer) }
    required init?(coder: NSCoder) { fatalError("not used") }

    /// Slow fades at a different pace per bulb; never a hard flash.
    private static func twinkle() -> CAAnimation {
        let fade = CAKeyframeAnimation(keyPath: "opacity")
        fade.values = [1, 1, 0.15, 1]
        fade.keyTimes = [0, 0.45, 0.72, 1]
        fade.duration = .random(in: 2.5...5)
        fade.timeOffset = .random(in: 0...5)
        fade.repeatCount = .infinity
        return fade
    }

    /// Large enough to read as closer than the nearest flakes.
    private static let bulbScale: CGFloat = 1.4
    private static let bulbSize = CGSize(width: 64, height: 72)
    private static let socketTop: CGFloat = 58

    private static func bulb(_ color: NSColor, lit: Bool, scale: CGFloat) -> CGImage? {
        guard let ctx = CGContext(
            data: nil, width: Int(bulbSize.width * scale), height: Int(bulbSize.height * scale),
            bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.scaleBy(x: scale, y: scale)
        let center = CGPoint(x: 32, y: 38)
        func gradient(_ colors: [NSColor], _ stops: [CGFloat], at p: CGPoint, radius: CGFloat) {
            let g = CGGradient(colorsSpace: nil, colors: colors.map(\.cgColor) as CFArray, locations: stops)!
            ctx.drawRadialGradient(g, startCenter: p, startRadius: 0, endCenter: p, endRadius: radius, options: [])
        }
        if lit {
            gradient([color.withAlphaComponent(0.85), color.withAlphaComponent(0.4), color.withAlphaComponent(0)],
                     [0, 0.5, 1], at: center, radius: 32)
        }
        let glass = CGMutablePath()
        glass.move(to: CGPoint(x: 27, y: 51))
        glass.addCurve(to: CGPoint(x: 32, y: 23), control1: CGPoint(x: 19, y: 42), control2: CGPoint(x: 24, y: 28))
        glass.addCurve(to: CGPoint(x: 37, y: 51), control1: CGPoint(x: 40, y: 28), control2: CGPoint(x: 45, y: 42))
        glass.closeSubpath()
        ctx.saveGState()
        ctx.addPath(glass)
        ctx.clip()
        let body = lit ? color : color.blended(withFraction: 0.55, of: .black)!
        ctx.setFillColor(body.cgColor)
        ctx.fill(CGRect(origin: .zero, size: bulbSize))
        if lit {
            gradient([NSColor(white: 1, alpha: 0.95), NSColor(white: 1, alpha: 0)], [0, 1],
                     at: CGPoint(x: 32, y: 40), radius: 12)
        }
        ctx.restoreGState()
        ctx.setFillColor(CGColor(srgbRed: 0.07, green: 0.25, blue: 0.14, alpha: 1))
        ctx.addPath(CGPath(roundedRect: CGRect(x: 27, y: 49, width: 10, height: 9),
                           cornerWidth: 2, cornerHeight: 2, transform: nil))
        ctx.fillPath()
        return ctx.makeImage()
    }
}
