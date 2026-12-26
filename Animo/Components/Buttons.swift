import SwiftUI

/// A soft press, like a Control Center button.
struct PressStyle: ButtonStyle {
    var scale: CGFloat = 0.86

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? scale : 1)
            .opacity(configuration.isPressed ? 0.75 : 1)
            .animation(Motion.press, value: configuration.isPressed)
    }
}

/// An icon with no background that lights up under the pointer.
struct GlyphButton: View {
    var symbol: String
    var size: CGFloat = 13
    var box: CGFloat = 26
    var weight: Font.Weight = .semibold
    var tint: Color = Ink.secondary
    var help: String
    var action: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size, weight: weight))
                .foregroundStyle(isHovering ? .white : tint)
                .contentTransition(.symbolEffect(.replace.downUp))
                .frame(width: box, height: box)
                .background(Circle().fill(.white.opacity(isHovering ? 0.12 : 0)))
                .contentShape(Circle())
        }
        .buttonStyle(PressStyle())
        .onHover { isHovering = $0 }
        .animation(Motion.quick, value: isHovering)
        .help(help)
        .accessibilityLabel(help)
    }
}

/// A filled round button: pause, cancel, start.
struct DiscButton: View {
    var symbol: String
    var tint: Color
    var background: Color
    var diameter: CGFloat = 46
    var help: String
    var action: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: diameter * 0.38, weight: .semibold))
                .foregroundStyle(tint)
                .contentTransition(.symbolEffect(.replace.downUp))
                .frame(width: diameter, height: diameter)
                .background(Circle().fill(background))
                .overlay(Circle().fill(.white.opacity(isHovering ? 0.08 : 0)))
                .contentShape(Circle())
        }
        .buttonStyle(PressStyle(scale: 0.9))
        .onHover { isHovering = $0 }
        .animation(Motion.quick, value: isHovering)
        .help(help)
        .accessibilityLabel(help)
    }
}

/// Catches two-finger scrolling without stealing clicks.
struct ScrollCatcher: NSViewRepresentable {
    var onScroll: (NSEvent) -> Void

    func makeNSView(context: Context) -> CatcherView { CatcherView() }
    func updateNSView(_ view: CatcherView, context: Context) { view.onScroll = onScroll }

    final class CatcherView: NSView {
        var onScroll: (NSEvent) -> Void = { _ in }
        private var monitor: Any?

        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let monitor { NSEvent.removeMonitor(monitor) }
            monitor = nil
            guard window != nil else { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
                guard let self, event.window === self.window,
                      self.bounds.contains(self.convert(event.locationInWindow, from: nil))
                else { return event }
                self.onScroll(event)
                return nil
            }
        }

        deinit {
            if let monitor { NSEvent.removeMonitor(monitor) }
        }
    }
}
