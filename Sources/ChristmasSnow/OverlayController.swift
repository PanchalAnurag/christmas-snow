import AppKit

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
    private var overlays: [(panel: OverlayPanel, view: SnowEmitterView)] = []

    var drainDuration: TimeInterval { overlays.map(\.view.maxLifetime).max() ?? 0 }

    /// Starts snow, or resumes it if flakes are still falling.
    func start(style: SnowStyle) {
        if overlays.isEmpty {
            overlays = NSScreen.screens.map { screen in
                let view = SnowEmitterView(frame: NSRect(origin: .zero, size: screen.frame.size), style: style)
                let panel = OverlayPanel(screen: screen, content: view)
                panel.orderFrontRegardless()
                return (panel, view)
            }
        } else {
            overlays.forEach { $0.view.setEmitting(true) }
        }
    }

    func stopEmitting() { overlays.forEach { $0.view.setEmitting(false) } }

    func hide() {
        overlays.forEach { $0.panel.close() }
        overlays = []
    }
}
