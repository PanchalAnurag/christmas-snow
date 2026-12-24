import CoreGraphics

/// A window on screen, in global coordinates with y pointing down.
public struct WindowInfo: Equatable {
    public let id: Int
    public let frame: CGRect
    /// How far in from each side the top edge is flat enough to hold snow.
    public let cornerInset: CGFloat
    public init(id: Int, frame: CGRect, cornerInset: CGFloat = 6) {
        self.id = id
        self.frame = frame
        self.cornerInset = cornerInset
    }
}

/// A visible stretch of a window's top edge, where snow can settle.
public struct Ledge: Hashable {
    public let windowID: Int
    public let minX: CGFloat
    public let maxX: CGFloat
    public let y: CGFloat
    public var width: CGFloat { maxX - minX }
}

public enum WindowLedges {
    static let minWidth: CGFloat = 40
    /// Room a pile needs above the edge; a nearer window ending inside it hides the edge.
    static let clearance: CGFloat = 12

    /// - Parameter windows: ordered front to back, as the window server lists them.
    public static func find(in windows: [WindowInfo], screen: CGRect) -> [Ledge] {
        var ledges: [Ledge] = []
        for (index, window) in windows.enumerated() {
            let y = window.frame.minY
            // Skip full-screen windows and edges off this screen.
            guard y > screen.minY + 4, y < screen.maxY else { continue }
            let start = max(window.frame.minX + window.cornerInset, screen.minX)
            let end = min(window.frame.maxX - window.cornerInset, screen.maxX)
            guard start < end else { continue }

            var open = [(start, end)]
            for front in windows[..<index] where front.frame.minY <= y && front.frame.maxY > y - clearance {
                open = open.flatMap { lo, hi -> [(CGFloat, CGFloat)] in
                    [(lo, min(hi, front.frame.minX)), (max(lo, front.frame.maxX), hi)].filter { $0.0 < $0.1 }
                }
            }
            for (lo, hi) in open where hi - lo >= minWidth {
                ledges.append(Ledge(windowID: window.id, minX: lo, maxX: hi, y: y))
            }
        }
        return ledges
    }
}
