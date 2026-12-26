import AppKit

/// An invisible window the size of the resting island: it tells when the pointer reaches the notch,
/// without polling the mouse and without asking for permissions.
final class NotchSensor: NSPanel {
    var onPointer: () -> Void = {}
    var onClick: () -> Void = {}

    init() {
        super.init(contentRect: NSRect(x: 0, y: 0, width: 10, height: 10), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.mainMenuWindow)) + 2)
        collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        backgroundColor = .clear
        isOpaque = false
        hasShadow = false
        isMovable = false
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        animationBehavior = .none
        ignoresMouseEvents = false
        isExcludedFromWindowsMenu = true
        setAccessibilityElement(false)

        let view = SensorView(frame: NSRect(x: 0, y: 0, width: 10, height: 10))
        view.sensor = self
        view.addTrackingArea(NSTrackingArea(rect: .zero, options: [.activeAlways, .mouseEnteredAndExited, .mouseMoved, .inVisibleRect], owner: view))
        contentView = view
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

private final class SensorView: NSView {
    weak var sensor: NotchSensor?

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseEntered(with event: NSEvent) { sensor?.onPointer() }
    override func mouseMoved(with event: NSEvent) { sensor?.onPointer() }
    override func mouseDown(with event: NSEvent) { sensor?.onClick() }
}
