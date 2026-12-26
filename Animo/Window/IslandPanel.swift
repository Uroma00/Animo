import AppKit
import SwiftUI

/// The transparent panel that hosts the island, above the menu bar and on every Space.
/// It never activates the app: what you're doing stays in front.
final class IslandPanel: NSPanel {
    init(rootView: some View) {
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: Self.canvas.width, height: Self.canvas.height),
            styleMask: [.borderless, .nonactivatingPanel, .fullSizeContentView],
            backing: .buffered, defer: false)

        level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.mainMenuWindow)) + 3)
        collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        backgroundColor = .clear
        isOpaque = false
        hasShadow = false
        isMovable = false
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        animationBehavior = .none
        becomesKeyOnlyIfNeeded = true
        acceptsMouseMovedEvents = true
        ignoresMouseEvents = true
        title = Brand.name
        setAccessibilityLabel(Brand.name)

        let host = IslandHostingView(rootView: rootView)
        host.safeAreaRegions = []
        host.sizingOptions = []
        host.frame = NSRect(origin: .zero, size: Self.canvas)
        host.autoresizingMask = [.width, .height]
        contentView = host
    }

    /// Drawing room: fits the largest page plus shadow and overshoot.
    static let canvas = CGSize(width: 860, height: 400)

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }

    func place(on screen: NSScreen) {
        let frame = NSRect(
            x: screen.frame.midX - Self.canvas.width / 2,
            y: screen.frame.maxY - Self.canvas.height,
            width: Self.canvas.width, height: Self.canvas.height)
        setFrame(frame, display: true)
    }
}

private final class IslandHostingView<Content: View>: NSHostingView<Content> {
    /// The first click acts at once, even if another app is active.
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override var isOpaque: Bool { false }
}
