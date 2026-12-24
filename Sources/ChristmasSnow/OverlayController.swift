import AppKit
import SnowCore

/// See-through window that covers one screen and never takes clicks or focus.
private final class OverlayPanel: NSPanel {
    init(screen: NSScreen, content: NSView) {
        super.init(contentRect: screen.frame, styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        isReleasedWhenClosed = false
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        ignoresMouseEvents = true
        hidesOnDeactivate = false
        animationBehavior = .none
        level = .screenSaver
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        contentView = content
        setFrame(screen.frame, display: false)
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

/// Owns one overlay per display. Overlays exist only while there is snow on screen.
@MainActor
final class OverlayController {
    private var overlays: [(panel: OverlayPanel, view: SceneView)] = []

    var drainDuration: TimeInterval { overlays.map(\.view.drainDuration).max() ?? 0 }

    /// Starts snow, or resumes it if flakes are still falling.
    func start(style: SnowStyle, decor: Decor) {
        if overlays.isEmpty {
            overlays = NSScreen.screens.map { screen in
                let view = SceneView(screen: screen, style: style, decor: decor)
                let panel = OverlayPanel(screen: screen, content: view)
                panel.orderFrontRegardless()
                return (panel, view)
            }
        }
        overlays.forEach { $0.view.setActive(true) }
    }

    /// Existing flakes finish falling; dimming, lights and window snow fade away.
    func stop() { overlays.forEach { $0.view.setActive(false) } }

    func setDecor(_ decor: Decor) { overlays.forEach { $0.view.setDecor(decor) } }

    func updateWindows(_ windows: [WindowInfo]) { overlays.forEach { $0.view.updateWindows(windows) } }

    func hide() {
        overlays.forEach { $0.panel.close() }
        overlays = []
    }
}
