import AppKit
import SwiftUI

/// Tells whether the window can really be seen. Covered, in another space or closed, animations rest.
struct WindowVisibility: NSViewRepresentable {
    @Binding var isVisible: Bool

    func makeNSView(context: Context) -> Probe { Probe() }

    func updateNSView(_ view: Probe, context: Context) {
        view.onChange = { if isVisible != $0 { isVisible = $0 } }
    }

    final class Probe: NSView {
        var onChange: (Bool) -> Void = { _ in }
        private var observer: NSObjectProtocol?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let observer { NotificationCenter.default.removeObserver(observer) }
            observer = window.map { window in
                NotificationCenter.default.addObserver(forName: NSWindow.didChangeOcclusionStateNotification, object: window, queue: .main) { [weak self] _ in
                    MainActor.assumeIsolated { self?.report() }
                }
            }
            report()
        }

        private func report() {
            let isSeen = window?.occlusionState.contains(.visible) ?? false
            // Never during a SwiftUI update.
            DispatchQueue.main.async { [weak self] in self?.onChange(isSeen) }
        }
    }
}
