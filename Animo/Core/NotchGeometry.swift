import AppKit

/// Real measurements of the notch on the display the island lives on.
struct NotchGeometry: Equatable {
    var style: IslandSilhouette.Style
    /// The physical cutout, or the resting pill on displays without a notch.
    var notch: CGSize
    /// Distance from the top edge (0 when the island hugs the notch).
    var topInset: CGFloat
    var screenFrame: CGRect

    static let preview = NotchGeometry(
        style: .notch,
        notch: CGSize(width: 185, height: 32),
        topInset: 0,
        screenFrame: CGRect(x: 0, y: 0, width: 1512, height: 982)
    )

    static let floatingPreview = NotchGeometry(
        style: .floating,
        notch: CGSize(width: 104, height: 30),
        topInset: 4,
        screenFrame: CGRect(x: 0, y: 0, width: 1920, height: 1080)
    )

    /// Height of the compact row.
    var row: CGFloat { notch.height }
    /// Scale of compact content relative to a 32 pt notch.
    var unit: CGFloat { notch.height / 32 }
}

extension NotchGeometry {
    init(screen: NSScreen) {
        screenFrame = screen.frame
        let safeTop = screen.safeAreaInsets.top
        if safeTop > 0, let left = screen.auxiliaryTopLeftArea, let right = screen.auxiliaryTopRightArea {
            style = .notch
            notch = CGSize(width: max(120, right.minX - left.maxX), height: safeTop)
            topInset = 0
        } else {
            let bar = screen.frame.maxY - screen.visibleFrame.maxY
            let menuBar = bar > 4 ? bar : 24
            let height = max(22, min(32, menuBar - 4))
            style = .floating
            notch = CGSize(width: 104, height: height)
            topInset = max(2, (menuBar - height) / 2)
        }
    }
}

extension NSScreen {
    var hasNotch: Bool { safeAreaInsets.top > 0 && auxiliaryTopLeftArea != nil }

    /// The best display for the island: the one with the notch, otherwise the main one.
    static func island(following pointer: Bool) -> NSScreen? {
        if pointer, let hovered = screens.first(where: { NSMouseInRect(NSEvent.mouseLocation, $0.frame, false) }) {
            return hovered
        }
        return screens.first(where: \.hasNotch) ?? main ?? screens.first
    }
}
