import AppKit
import SwiftUI

final class WelcomeWindow: NSObject, NSWindowDelegate {
    private let window: NSWindow
    private var onDone: (() -> Void)?

    init(app: AppState, onDone: @escaping () -> Void) {
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 580, height: 706), styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: false)
        self.onDone = onDone
        super.init()
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.title = "Welcome to \(Brand.name)"
        window.isMovableByWindowBackground = true
        window.isReleasedWhenClosed = false
        window.delegate = self
        let content = NSHostingView(rootView: WelcomeView { [weak self] in self?.window.close() })
        // The pearl reaches the edge: the title bar mustn't push anything.
        content.safeAreaRegions = []
        window.contentView = content
        window.standardWindowButton(.miniaturizeButton)?.isHidden = true
        window.standardWindowButton(.zoomButton)?.isHidden = true
    }

    func show() {
        window.center()
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
        // Even if macOS keeps another app active, the window you just asked for goes in front.
        window.orderFrontRegardless()
    }

    func windowWillClose(_ notification: Notification) {
        window.contentView = nil
        onDone?()
        onDone = nil
    }
}

struct WelcomeView: View {
    var onDone: () -> Void
    @State private var opensAtLogin = LoginItem.isEnabled

    var body: some View {
        VStack(spacing: 0) {
            DemoStage().frame(height: 262)

            VStack(spacing: 6) {
                Text("Welcome to \(Brand.name)").font(.system(size: 29, weight: .bold))
                Text(Brand.tagline).font(.system(size: 17)).foregroundStyle(.secondary)
            }
            .padding(.top, 26)

            VStack(alignment: .leading, spacing: 19) {
                feature("cursorarrow.motionlines", Ink.blue, "Come close and it opens", "Move the pointer to the notch: music, events, files and controls are right there.")
                feature("drop.halffull", Ink.orange, "It splits when it needs to", "Playing a song while a timer runs? A droplet breaks away and keeps track of both.")
                feature("tray.and.arrow.down.fill", Ink.green, "It holds your files", "Drag something to the notch and pick it up when you need it, or send it with AirDrop.")
            }
            .padding(.horizontal, 62)
            .padding(.top, 26)

            Spacer(minLength: 0)

            Toggle("Open \(Brand.name) at login", isOn: $opensAtLogin)
                .toggleStyle(.checkbox)
                .foregroundStyle(.secondary)
                .onChange(of: opensAtLogin) { _, enabled in opensAtLogin = LoginItem.set(enabled) }
            Button(action: onDone) {
                Text("Get Started").font(.system(size: 15, weight: .semibold)).frame(width: 220, height: 24)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.extraLarge)
            .keyboardShortcut(.defaultAction)
            .padding(.top, 16)
            .padding(.bottom, 32)
        }
        .frame(width: 580, height: 706)
        .background(.background)
    }

    private func feature(_ symbol: String, _ tint: Color, _ title: String, _ detail: String) -> some View {
        HStack(alignment: .center, spacing: 18) {
            Image(systemName: symbol)
                .font(.system(size: 26, weight: .medium))
                .foregroundStyle(tint)
                .frame(width: 40)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 14, weight: .semibold))
                Text(detail).font(.system(size: 13)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
