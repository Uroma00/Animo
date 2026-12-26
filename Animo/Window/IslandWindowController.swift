import AppKit
import SwiftUI

/// Positions the island, follows the pointer and turns gestures into states.
final class IslandWindowController {
    private let app: AppState
    fileprivate let panel: IslandPanel
    private let sensor = NotchSensor()
    private var sensorTask: Task<Void, Never>?
    private var monitors: [Any] = []
    private var openTask: Task<Void, Never>?
    private var closeTask: Task<Void, Never>?
    private var visibilityTask: Task<Void, Never>?
    private var watchdog: Task<Void, Never>?

    private var pointerIsInside = false
    /// Stays open until the pointer has entered at least once (opened from the keyboard).
    private var waitsForPointer = false
    private var swipe = CGSize.zero
    private var swipeIsSpent = false

    #if DEBUG
    fileprivate(set) var moves: [String: Int] = [:]
    #endif

    private var dragChangeCount = NSPasteboard(name: .drag).changeCount
    private var isDraggingFiles = false

    init(app: AppState) {
        self.app = app
        panel = IslandPanel(rootView: IslandView().environment(app))
        app.island.onHaptic = { [weak app] kind in
            if app?.prefs.haptics == true { Haptics.play(kind) }
        }
        app.island.onOpenChange = { [weak self] _ in self?.refreshMouse() }
    }

    func start() {
        reposition()
        panel.orderFrontRegardless()
        installSensor()
        installMonitors()
        installDropTarget()

        let center = NotificationCenter.default
        center.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.reposition() }
        }
        let workspace = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.activeSpaceDidChangeNotification, NSWorkspace.didActivateApplicationNotification] {
            workspace.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.updateVisibility() }
            }
        }
        updateVisibility()
    }

    func reposition() {
        guard let screen = NSScreen.island(following: app.prefs.followPointer) else { return }
        let geometry = NotchGeometry(screen: screen)
        if geometry != app.island.geometry { app.island.geometry = geometry }
        panel.place(on: screen)
    }

    /// Keyboard shortcut and menu.
    func toggle(page: IslandPage? = nil) {
        if app.island.isOpen, page == nil || page == app.island.page {
            app.island.close()
        } else {
            waitsForPointer = !pointerIsInside
            app.island.open(page)
        }
    }

    // MARK: Full screen

    private func updateVisibility() {
        if app.prefs.followPointer { reposition() }
        visibilityTask?.cancel()
        visibilityTask = Task { [weak self] in
            // The full-screen window is in place only once the transition is over.
            for delay in [0.05, 0.7] {
                try? await Task.sleep(for: .seconds(delay))
                guard !Task.isCancelled, let self else { return }
                self.app.island.setQuiet(self.app.prefs.quietInFullScreen && self.isFullScreenActive)
            }
        }
    }

    private var isFullScreenActive: Bool {
        if NSApp.currentSystemPresentationOptions.contains(.fullScreen) { return true }
        guard let front = NSWorkspace.shared.frontmostApplication, front.processIdentifier != getpid(),
              let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]]
        else { return false }

        let screen = app.island.geometry.screenFrame.size
        func bounds(_ window: [String: Any]) -> CGRect {
            (window[kCGWindowBounds as String] as? NSDictionary).flatMap { CGRect(dictionaryRepresentation: $0) } ?? .zero
        }
        let menuBarIsVisible = windows.contains { window in
            window[kCGWindowLayer as String] as? Int == Int(CGWindowLevelForKey(.mainMenuWindow))
                && window[kCGWindowOwnerName as String] as? String == "Window Server"
                && bounds(window).width >= screen.width - 2 && bounds(window).minY > -4
        }
        guard !menuBarIsVisible else { return false }
        return windows.contains { window in
            window[kCGWindowOwnerPID as String] as? pid_t == front.processIdentifier
                && window[kCGWindowLayer as String] as? Int == 0
                && bounds(window).width >= screen.width
                && bounds(window).height >= screen.height - app.island.geometry.row - 8
        }
    }

    // MARK: Pointer

    /// The island's rectangle, in screen coordinates.
    private var islandRect: NSRect {
        let island = app.island
        let size = island.layout.size
        let geometry = island.geometry
        let top = geometry.screenFrame.maxY - geometry.topInset
        return NSRect(x: geometry.screenFrame.midX - size.width / 2, y: top - size.height, width: size.width, height: size.height + geometry.topInset)
    }

    private var bubbleRect: NSRect? {
        let island = app.island
        guard island.layout.bubble else { return nil }
        let rect = islandRect
        let side = island.geometry.row
        return NSRect(x: rect.maxX + 4, y: island.geometry.screenFrame.maxY - island.geometry.topInset - side, width: side + 8, height: side)
    }

    /// The sensor always covers just the resting island, droplet included.
    private var sensorRect: NSRect { islandRect.union(bubbleRect ?? islandRect) }

    private func installSensor() {
        sensor.onPointer = { [weak self] in self?.refreshMouse() }
        sensor.onClick = { [weak self] in
            guard let self, !self.app.island.isOpen else { return }
            self.refreshMouse()
            self.openTask?.cancel()
            self.openFromPointer()
        }
        sensor.setFrame(sensorRect, display: false)
        sensor.orderFrontRegardless()
        sensorTask = Task { [weak self, island = app.island] in
            for await _ in Observations({ (island.layout, island.geometry, island.isOpen, island.isHovering) }) {
                guard let self else { return }
                // Open or hovered, the island gets the mouse by itself: the sensor waits for it to rest again.
                guard !island.isOpen, !island.isHovering, self.sensor.frame != self.sensorRect else { continue }
                self.sensor.setFrame(self.sensorRect, display: false)
            }
        }
    }

    private func installMonitors() {
        let moves: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged, .rightMouseDragged]
        monitors.append(NSEvent.addGlobalMonitorForEvents(matching: moves) { [weak self] event in
            MainActor.assumeIsolated { self?.pointerMoved(event) }
        } as Any)
        monitors.append(NSEvent.addLocalMonitorForEvents(matching: moves) { [weak self] event in
            MainActor.assumeIsolated { self?.pointerMoved(event) }
            return event
        } as Any)
        monitors.append(NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            MainActor.assumeIsolated { self?.clickedOutside() }
        } as Any)
        monitors.append(NSEvent.addGlobalMonitorForEvents(matching: .leftMouseUp) { [weak self] _ in
            MainActor.assumeIsolated { self?.dragEnded() }
        } as Any)
        monitors.append(NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .leftMouseUp, .scrollWheel, .keyDown]) { [weak self] event in
            nonisolated(unsafe) let event = event
            let isHandled = MainActor.assumeIsolated { self?.handles(event) ?? false }
            return isHandled ? nil : event
        } as Any)
    }

    private func pointerMoved(_ event: NSEvent) {
        #if DEBUG
        moves[event.window === panel ? "inside" : "outside", default: 0] += 1
        #endif
        if event.type == .leftMouseDragged { trackDrag() }
        refreshMouse()
    }

    /// Updates the state from where the pointer is right now.
    private func refreshMouse() {
        let point = NSEvent.mouseLocation
        let slop: CGFloat = app.island.isOpen ? 12 : 0
        let inside = islandRect.insetBy(dx: -slop, dy: -slop).contains(point) || (bubbleRect?.contains(point) ?? false)

        let wantsMouse = inside || isDraggingFiles && app.island.isDropTarget
        if panel.ignoresMouseEvents == wantsMouse {
            panel.ignoresMouseEvents = !wantsMouse
            wantsMouse ? startWatchdog() : watchdog?.cancel()
        }

        guard inside != pointerIsInside else { return }
        pointerIsInside = inside
        inside ? pointerEntered(at: point) : pointerExited()
    }

    /// As long as the window accepts the mouse, it checks on its own that the pointer is still on the island:
    /// a movement that was never delivered must not block clicks on what lies below.
    private func startWatchdog() {
        watchdog?.cancel()
        watchdog = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(120))
                guard !Task.isCancelled, let self else { return }
                self.refreshMouse()
            }
        }
    }

    private func pointerEntered(at point: NSPoint) {
        closeTask?.cancel()
        waitsForPointer = false
        guard !app.island.isOpen, !app.island.isHidden, NSEvent.pressedMouseButtons == 0 else { return }
        app.island.setHovering(true)
        guard app.prefs.openOnHover, !isAlertInteractive else { return }
        openTask?.cancel()
        openTask = Task { [weak self] in
            guard let self else { return }
            try? await Task.sleep(for: .seconds(self.app.prefs.hoverDelay))
            guard !Task.isCancelled, self.pointerIsInside, NSEvent.pressedMouseButtons == 0 else { return }
            self.openFromPointer()
        }
    }

    private func pointerExited() {
        openTask?.cancel()
        app.island.setHovering(false)
        guard app.island.isOpen, !waitsForPointer else { return }
        closeTask?.cancel()
        closeTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(260))
            guard !Task.isCancelled, let self, !self.pointerIsInside, NSEvent.pressedMouseButtons == 0 else { return }
            self.app.island.close()
        }
    }

    private var isAlertInteractive: Bool {
        if case .expanded = app.island.alert?.form { return app.island.presentation == .alert(group: app.island.alert?.group ?? "") }
        return false
    }

    private func openFromPointer() {
        let onBubble = bubbleRect?.contains(NSEvent.mouseLocation) ?? false
        app.island.open(onBubble ? app.island.secondary?.page : nil)
    }

    private func clickedOutside() {
        dragChangeCount = NSPasteboard(name: .drag).changeCount
        guard app.island.isOpen, !pointerIsInside else { return }
        waitsForPointer = false
        app.island.close()
    }

    /// Returns `true` when the event was consumed.
    private func handles(_ event: NSEvent) -> Bool {
        guard event.window === panel else { return false }
        switch event.type {
        case .leftMouseDown where !app.island.isOpen && !isAlertInteractive:
            openTask?.cancel()
            openFromPointer()
            return true
        case .leftMouseUp:
            // After dragging out of the tray the pointer may already be far away.
            refreshMouse()
        case .scrollWheel where app.prefs.gestures:
            return handleSwipe(event)
        case .keyDown where event.keyCode == 53:
            app.island.close()
            return true
        default:
            break
        }
        return false
    }

    // MARK: Gestures

    /// Two fingers: down opens, up closes, sideways changes page.
    private func handleSwipe(_ event: NSEvent) -> Bool {
        guard event.hasPreciseScrollingDeltas else { return false }
        if event.phase == .began {
            swipe = .zero
            swipeIsSpent = false
        }
        guard event.momentumPhase == [], !swipeIsSpent else { return swipeIsSpent }

        let natural: CGFloat = event.isDirectionInvertedFromDevice ? 1 : -1
        swipe.width += event.scrollingDeltaX * natural
        swipe.height += event.scrollingDeltaY * natural

        let island = app.island
        if !island.isOpen {
            if swipe.height > 26 {
                swipeIsSpent = true
                openTask?.cancel()
                openFromPointer()
            } else if swipe.height < -26, island.alert != nil {
                swipeIsSpent = true
                island.dismissAlert()
            }
            return true
        }
        if abs(swipe.height) > abs(swipe.width), swipe.height < -34 {
            swipeIsSpent = true
            island.close()
            return true
        }
        if abs(swipe.width) > 46, abs(swipe.width) > abs(swipe.height) * 1.6 {
            swipeIsSpent = true
            island.step(by: swipe.width < 0 ? 1 : -1)
            return true
        }
        return false
    }

    // MARK: Dragged files

    /// New content on the drag pasteboard signals that a drag has begun.
    private func trackDrag() {
        guard app.prefs.trayOnDrag else { return }
        let pasteboard = NSPasteboard(name: .drag)
        if !isDraggingFiles, pasteboard.changeCount != dragChangeCount {
            dragChangeCount = pasteboard.changeCount
            isDraggingFiles = pasteboard.types?.contains(where: { DropReceiver.accepted.contains($0) }) ?? false
        }
        guard isDraggingFiles, !app.island.isOpen else { return }
        let point = NSEvent.mouseLocation
        let frame = app.island.geometry.screenFrame
        let near = abs(point.x - frame.midX) < 260 && frame.maxY - point.y < (app.island.isDropTarget ? 210 : 130)
        app.island.setDropTarget(near)
    }

    private func dragEnded() {
        guard isDraggingFiles else { return }
        isDraggingFiles = false
        Task { [weak self] in
            // Gives the system time to deliver the file before closing again.
            try? await Task.sleep(for: .milliseconds(180))
            self?.app.island.setDropTarget(false)
            self?.refreshMouse()
        }
    }

    private func installDropTarget() {
        guard let host = panel.contentView else { return }
        let receiver = DropReceiver(app: app)
        receiver.frame = host.bounds
        receiver.autoresizingMask = [.width, .height]
        receiver.onFinish = { [weak self] in self?.dragEnded() }
        host.addSubview(receiver)
        // Delivers movements even when another app is active.
        host.addTrackingArea(NSTrackingArea(rect: .zero, options: [.activeAlways, .mouseMoved, .mouseEnteredAndExited, .inVisibleRect], owner: receiver))
    }
}

/// Receives dragged files over the whole island without catching clicks.
final class DropReceiver: NSView {
    static let accepted: Set<NSPasteboard.PasteboardType> = [.fileURL, .png, .tiff, .URL, NSPasteboard.PasteboardType("com.apple.pasteboard.promised-file-url")]

    private let app: AppState
    var onFinish: () -> Void = {}

    init(app: AppState) {
        self.app = app
        super.init(frame: .zero)
        registerForDraggedTypes(Array(Self.accepted) + NSFilePromiseReceiver.readableDraggedTypes.map { NSPasteboard.PasteboardType($0) })
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    private func isOverAirDrop(_ sender: NSDraggingInfo) -> Bool {
        let x = convert(sender.draggingLocation, from: nil).x - bounds.midX
        if app.island.isOpen {
            guard app.island.page == .tray else { return false }
            return x < -(IslandModel.pageSize(.tray).width / 2) + 128
        }
        return x > 0
    }

    private func isInternal(_ sender: NSDraggingInfo) -> Bool { sender.draggingSource != nil }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation { draggingUpdated(sender) }

    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        guard !isInternal(sender) else { return [] }
        let airDrop = isOverAirDrop(sender)
        if app.shelf.isAirDropTargeted != airDrop { app.shelf.isAirDropTargeted = airDrop }
        if app.shelf.isTargeted == airDrop { app.shelf.isTargeted = !airDrop }
        return .copy
    }

    override func draggingExited(_ sender: NSDraggingInfo?) { clearTargets() }
    override func draggingEnded(_ sender: NSDraggingInfo) { clearTargets() }

    private func clearTargets() {
        app.shelf.isTargeted = false
        app.shelf.isAirDropTargeted = false
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        let toAirDrop = isOverAirDrop(sender)
        let pasteboard = sender.draggingPasteboard
        let deliver: ([URL]) -> Void = { [weak self] urls in
            guard let self, !urls.isEmpty else { return }
            if toAirDrop {
                self.app.shelf.onAirDrop(urls)
            } else {
                self.app.shelf.add(urls)
                self.app.island.onHaptic(.success)
                self.app.island.open(.tray)
            }
        }
        defer { onFinish() }

        if let urls = pasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL], !urls.isEmpty {
            deliver(urls)
            return true
        }

        if let promises = pasteboard.readObjects(forClasses: [NSFilePromiseReceiver.self]) as? [NSFilePromiseReceiver], !promises.isEmpty {
            let queue = OperationQueue()
            for promise in promises {
                promise.receivePromisedFiles(atDestination: ShelfFiles.incoming, options: [:], operationQueue: queue) { url, error in
                    guard error == nil else { return }
                    Task { @MainActor in deliver([url]) }
                }
            }
            return true
        }
        if let data = pasteboard.data(forType: .png) ?? pasteboard.data(forType: .tiff),
           let image = NSBitmapImageRep(data: data)?.representation(using: .png, properties: [:]) {
            let url = ShelfFiles.new("Image", "png")
            guard (try? image.write(to: url)) != nil else { return false }
            deliver([url])
            return true
        }
        return false
    }
}

#if DEBUG
extension IslandWindowController {
    var panelForDebug: NSWindow { panel }
    var isClickThrough: Bool { panel.ignoresMouseEvents }

    /// Internal click: x from the island's center, y from the top edge of the screen.
    func simulateClick(x: CGFloat, y: CGFloat) {
        let point = NSPoint(x: panel.frame.width / 2 + x, y: panel.frame.height - y)
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            guard let event = NSEvent.mouseEvent(
                with: type, location: point, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: panel.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: type == .leftMouseDown ? 1 : 0) else { continue }
            NSApp.postEvent(event, atStart: false)
        }
    }

    /// Internal two-finger gesture, in ten steps.
    func simulateSwipe(dx: Double, dy: Double) {
        for step in 0..<10 {
            guard let raw = CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 2, wheel1: Int32(dy / 10), wheel2: Int32(dx / 10), wheel3: 0) else { return }
            raw.setIntegerValueField(.scrollWheelEventIsContinuous, value: 1)
            raw.setIntegerValueField(.scrollWheelEventScrollPhase, value: step == 0 ? 1 : 2)
            if let event = NSEvent(cgEvent: raw) { _ = handleSwipe(event) }
        }
    }

    func simulateDrop(_ urls: [URL], x: CGFloat) -> Bool {
        guard let receiver = panel.contentView?.subviews.compactMap({ $0 as? DropReceiver }).first else { return false }
        let pasteboard = NSPasteboard(name: .init("app.animo.debug.drop"))
        pasteboard.clearContents()
        pasteboard.writeObjects(urls as [NSURL])
        let info = DebugDrag(pasteboard: pasteboard, location: NSPoint(x: panel.frame.width / 2 + x, y: panel.frame.height - 80))
        guard receiver.draggingEntered(info) == .copy else { return false }
        defer { receiver.draggingEnded(info) }
        return receiver.performDragOperation(info)
    }
}

private final class DebugDrag: NSObject, NSDraggingInfo {
    let draggingPasteboard: NSPasteboard
    let draggingLocation: NSPoint
    init(pasteboard: NSPasteboard, location: NSPoint) { (draggingPasteboard, draggingLocation) = (pasteboard, location) }

    var draggingDestinationWindow: NSWindow? { nil }
    var draggingSourceOperationMask: NSDragOperation { .copy }
    var draggedImageLocation: NSPoint { draggingLocation }
    var draggedImage: NSImage? { nil }
    var draggingSource: Any? { nil }
    var draggingSequenceNumber: Int { 1 }
    var draggingFormation: NSDraggingFormation = .default
    var animatesToDestination = false
    var numberOfValidItemsForDrop = 1
    var springLoadingHighlight: NSSpringLoadingHighlight { .none }
    func slideDraggedImage(to screenPoint: NSPoint) {}
    func resetSpringLoading() {}
    func enumerateDraggingItems(options: NSDraggingItemEnumerationOptions, for view: NSView?, classes: [AnyClass], searchOptions: [NSPasteboard.ReadingOptionKey: Any], using block: @escaping (NSDraggingItem, Int, UnsafeMutablePointer<ObjCBool>) -> Void) {}
}
#endif
