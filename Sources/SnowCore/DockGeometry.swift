import CoreGraphics

/// Works out where the Dock is. macOS does not report its real bounds without the Accessibility
/// permission, but they follow from the icon size and count. Measured on macOS 27.
public enum DockGeometry {
    /// - Parameters:
    ///   - screen: the display, in global coordinates with y pointing down.
    ///   - inset: height macOS keeps free for the Dock at the bottom of the screen.
    ///   - tileSize: the icon size from the Dock's settings.
    /// - Returns: nil if there is no Dock at the bottom, such as when it hides automatically.
    public static func frame(screen: CGRect, inset: CGFloat, tileSize: CGFloat,
                             tiles: Int, separators: Int) -> CGRect? {
        guard inset > 30, tiles > 0 else { return nil }
        // A crowded Dock shrinks its icons below the chosen size, which shows up in the inset.
        let pitch = min(tileSize + 4, inset - 22)
        let width = min(CGFloat(tiles) * pitch + CGFloat(separators) * pitch * 0.45 + 16.5, screen.width)
        let height = inset + 4
        return CGRect(x: screen.midX - width / 2, y: screen.maxY - height, width: width, height: height)
    }
}
