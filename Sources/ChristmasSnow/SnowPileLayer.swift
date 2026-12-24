import AppKit
import SnowCore

/// Snow that slowly builds up along the top edges of windows.
final class SnowPileLayer: CALayer {
    /// How long a pile takes to reach full height.
    var growDuration: TimeInterval = 120
    /// Height of the menu bar area; piles that would cover it stay low.
    var menuBarHeight: CGFloat = 0

    private var piles: [Ledge: CAShapeLayer] = [:]
    /// Where each window was and when snow began settling on it. Moving a window shakes its snow off.
    private var settled: [Int: (frame: CGRect, since: TimeInterval)] = [:]

    /// - Parameter screen: this display in the same y-down global coordinates as the windows.
    func update(windows: [WindowInfo], screen: CGRect) {
        let now = CACurrentMediaTime()
        var next: [Int: (frame: CGRect, since: TimeInterval)] = [:]
        var moved: Set<Int> = []
        for window in windows {
            if let old = settled[window.id], old.frame == window.frame {
                next[window.id] = old
            } else {
                next[window.id] = (window.frame, now)
                moved.insert(window.id)
            }
        }
        settled = next

        let ledges = Set(WindowLedges.find(in: windows, screen: screen))
        for (ledge, pile) in piles where !ledges.contains(ledge) || moved.contains(ledge.windowID) {
            piles[ledge] = nil
            fadeOut(pile, duration: 0.3)
        }
        for ledge in ledges where piles[ledge] == nil {
            let pile = makePile(ledge, screen: screen, since: settled[ledge.windowID]?.since ?? now)
            addSublayer(pile)
            piles[ledge] = pile
        }
    }

    func melt() {
        piles.values.forEach { fadeOut($0, duration: 2) }
        piles = [:]
        settled = [:]
    }

    private func fadeOut(_ pile: CALayer, duration: TimeInterval) {
        CATransaction.begin()
        CATransaction.setAnimationDuration(duration)
        CATransaction.setCompletionBlock { pile.removeFromSuperlayer() }
        pile.opacity = 0
        CATransaction.commit()
    }

    private func makePile(_ ledge: Ledge, screen: CGRect, since: TimeInterval) -> CAShapeLayer {
        let edge = ledge.y - screen.minY
        let height: CGFloat = edge < menuBarHeight + 20 ? 8 : 24

        let pile = CAShapeLayer()
        pile.anchorPoint = .zero
        pile.bounds = CGRect(x: 0, y: 0, width: ledge.width, height: height)
        // Sits slightly over the edge so no gap shows.
        pile.position = CGPoint(x: ledge.minX - screen.minX, y: bounds.height - edge - 2)
        pile.path = Self.outline(width: ledge.width, height: height, seed: ledge.windowID)
        pile.fillColor = CGColor(srgbRed: 0.97, green: 0.985, blue: 1, alpha: 1)
        // A cool rim keeps the snow visible against white windows.
        pile.strokeColor = CGColor(srgbRed: 0.62, green: 0.74, blue: 0.88, alpha: 0.8)
        pile.lineWidth = 1

        let grow = CABasicAnimation(keyPath: "transform.scale.y")
        grow.fromValue = 0.05
        grow.toValue = 1
        grow.beginTime = since
        grow.duration = growDuration
        grow.fillMode = .both
        pile.add(grow, forKey: "grow")
        return pile
    }

    /// A lumpy drift that tapers to nothing at both ends.
    private static func outline(width: CGFloat, height: CGFloat, seed: Int) -> CGPath {
        let phase = CGFloat(seed % 97)
        let taper = min(36, width / 2)
        func top(_ x: CGFloat) -> CGFloat {
            let end = min(1, min(x, width - x) / taper)
            let lumps = 0.72 + 0.16 * sin(x / 47 + phase) + 0.08 * sin(x / 19 + phase * 2) + 0.04 * sin(x / 9 + phase)
            return height * lumps * sqrt(max(0, end * (2 - end)))
        }
        let path = CGMutablePath()
        path.move(to: .zero)
        for x in stride(from: 0, to: width, by: 4) { path.addLine(to: CGPoint(x: x, y: top(x))) }
        path.addLine(to: CGPoint(x: width, y: 0))
        path.closeSubpath()
        return path
    }
}
