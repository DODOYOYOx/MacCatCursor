import AppKit
import CoreGraphics

/// Borderless, non-activating, click-through transparent panel used to host the
/// sticker cat above all spaces and fullscreen applications.
@MainActor
final class OverlayPanel: NSPanel {
    static let defaultSize = CGSize(width: 320, height: 320)

    init(size: CGSize = OverlayPanel.defaultSize) {
        let initialFrame = NSRect(origin: .zero, size: size)
        super.init(
            contentRect: initialFrame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )

        configureOverlayProperties()
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    func configureOverlayProperties() {
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        ignoresMouseEvents = true
        hidesOnDeactivate = false
        isFloatingPanel = true
        animationBehavior = .none
        isMovable = false
        isMovableByWindowBackground = false
        level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.cursorWindow)))
        collectionBehavior = [
            .canJoinAllSpaces,
            .fullScreenAuxiliary,
            .stationary,
            .ignoresCycle
        ]
    }
}
