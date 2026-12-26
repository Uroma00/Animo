import SwiftUI

/// Everything needed to draw the silhouette at a given instant.
struct IslandLayout: Equatable {
    var size: CGSize
    var top: CGFloat
    var bottom: CGFloat
    var bubble: Bool
    /// 0 at rest, 1 when open: drives the shadow and the edge light.
    var elevation: CGFloat
}

/// The island's state machine: decides what to show and in which shape.
@Observable
final class IslandModel {
    enum Presentation: Equatable {
        case idle
        case live(LiveActivity)
        case alert(group: String)
        case dropTarget
        case open(IslandPage)
    }

    var geometry = NotchGeometry.preview
    /// In full screen the island keeps quiet: no activities, but the notch still responds.
    private(set) var isQuiet = false

    private(set) var isHovering = false
    private(set) var isOpen = false
    private(set) var isDropTarget = false
    private(set) var page: IslandPage = .home
    private(set) var pageDirection: CGFloat = 1
    private(set) var alert: IslandAlert?
    private(set) var live: [LiveActivity] = []

    @ObservationIgnored private var dismissal: Task<Void, Never>?
    /// Reports opening and closing to whoever manages the window.
    @ObservationIgnored var onOpenChange: (Bool) -> Void = { _ in }
    @ObservationIgnored var onHaptic: (Haptics.Kind) -> Void = { _ in }

    var primary: LiveActivity? { live.first }
    var secondary: LiveActivity? { live.count > 1 ? live[1] : nil }

    var presentation: Presentation {
        if isOpen { return .open(page) }
        if isDropTarget { return .dropTarget }
        if let alert, !isQuiet || alert.duration == nil { return .alert(group: alert.group) }
        if let primary, !isQuiet { return .live(primary) }
        return .idle
    }

    /// Without a notch, when quiet, the pill leaves the screen altogether.
    var isHidden: Bool { isQuiet && geometry.style == .floating && presentation == .idle && !isHovering }

    /// The droplet breaks away only when the compact row is free of alerts.
    var showsBubble: Bool {
        if case .live = presentation { return secondary != nil }
        return false
    }

    // MARK: Shape

    /// Extra breathing room above the strip when the island is a floating pill.
    static func stripInset(_ geometry: NotchGeometry) -> CGFloat { geometry.style == .floating ? 9 : 0 }

    static func pageSize(_ page: IslandPage) -> CGSize {
        switch page {
        case .home: CGSize(width: 612, height: 188)
        case .tray: CGSize(width: 612, height: 176)
        case .timer: CGSize(width: 476, height: 184)
        case .controls: CGSize(width: 588, height: 204)
        case .mirror: CGSize(width: 436, height: 296)
        }
    }

    static let dropSize = CGSize(width: 432, height: 148)

    var layout: IslandLayout { layout(for: presentation, hovering: isHovering) }

    func layout(for presentation: Presentation, hovering: Bool) -> IslandLayout {
        let notch = geometry.notch
        let unit = geometry.unit
        let floating = geometry.style == .floating
        // Under the pointer the island "breathes": it swells ever so slightly.
        let swell = hovering ? CGSize(width: 14, height: 5) : .zero

        func compact(side: CGFloat, bubble: Bool) -> IslandLayout {
            let size = CGSize(width: notch.width + side * unit * 2 + swell.width, height: notch.height + swell.height)
            return IslandLayout(
                size: size,
                top: floating ? size.height / 2 : 6,
                bottom: floating ? size.height / 2 : 13 + swell.height * 0.5,
                bubble: bubble,
                elevation: hovering ? 0.35 : 0
            )
        }

        func expanded(_ size: CGSize, bottom: CGFloat) -> IslandLayout {
            IslandLayout(size: size, top: floating ? bottom : 12, bottom: bottom, bubble: false, elevation: 1)
        }

        switch presentation {
        case .idle:
            let size = CGSize(width: notch.width + swell.width, height: notch.height + swell.height)
            return IslandLayout(
                size: size,
                top: floating ? size.height / 2 : (hovering ? 6 : 0),
                bottom: floating ? size.height / 2 : (hovering ? 14 : 11),
                bubble: false,
                elevation: hovering ? 0.35 : 0
            )
        case .live(let activity):
            return compact(side: activity.side, bubble: secondary != nil)
        case .alert:
            switch alert?.form ?? .compact(side: 40) {
            case .compact(let side): return compact(side: side, bubble: false)
            case .expanded(let size): return expanded(size, bottom: 32)
            }
        case .dropTarget:
            return expanded(Self.dropSize, bottom: 36)
        case .open(let page):
            var size = Self.pageSize(page)
            size.height += Self.stripInset(geometry)
            return expanded(size, bottom: 38)
        }
    }

    // MARK: Interactions

    func setHovering(_ hovering: Bool) {
        guard hovering != isHovering else { return }
        withAnimation(Motion.hover) { isHovering = hovering }
        if hovering, !isOpen { onHaptic(.touch) }
    }

    func open(_ destination: IslandPage? = nil) {
        let target = destination ?? primary?.page ?? (page == .mirror ? .home : page)
        guard !isOpen else {
            show(target)
            return
        }
        withAnimation(Motion.content) {
            page = target
            isOpen = true
            isDropTarget = false
            isHovering = false
            if alert?.duration != nil { alert = nil }
        }
        onHaptic(.open)
        onOpenChange(true)
    }

    func close() {
        guard isOpen else { return }
        withAnimation(Motion.close) { isOpen = false }
        onOpenChange(false)
    }

    func show(_ destination: IslandPage) {
        guard destination != page else { return }
        let order = IslandPage.allCases
        pageDirection = (order.firstIndex(of: destination) ?? 0) >= (order.firstIndex(of: page) ?? 0) ? 1 : -1
        withAnimation(Motion.content) { page = destination }
        onHaptic(.tick)
    }

    func step(by delta: Int) {
        let tabs = IslandPage.tabs
        guard let index = tabs.firstIndex(of: page) else { return show(.home) }
        let next = index + delta
        guard tabs.indices.contains(next) else { return }
        show(tabs[next])
    }

    func setDropTarget(_ active: Bool) {
        guard active != isDropTarget, !isOpen else { return }
        withAnimation(active ? Motion.content : Motion.close) { isDropTarget = active }
        if active { onHaptic(.open) }
    }

    func setQuiet(_ quiet: Bool) {
        guard quiet != isQuiet else { return }
        withAnimation(Motion.close) { isQuiet = quiet }
    }

    func setLive(_ activities: [LiveActivity]) {
        guard activities != live else { return }
        withAnimation(Motion.content) { live = activities }
    }

    // MARK: Alerts

    func present(_ kind: IslandAlert.Kind) {
        let next = IslandAlert(kind: kind)
        // An alert waiting for an answer is never covered by a passing one.
        if let alert, alert.duration == nil, next.duration != nil { return }
        // While the island is open, it only shows what needs attention.
        if isOpen {
            guard next.duration == nil else { return }
            close()
        }
        withAnimation(alert?.group == next.group ? Motion.quick : Motion.content) { alert = next }
        dismissal?.cancel()
        guard let duration = next.duration else { return }
        dismissal = Task { [weak self] in
            try? await Task.sleep(for: .seconds(duration))
            guard !Task.isCancelled else { return }
            self?.dismissAlert()
        }
    }

    func dismissAlert() {
        dismissal?.cancel()
        guard alert != nil else { return }
        withAnimation(Motion.close) { alert = nil }
    }
}
