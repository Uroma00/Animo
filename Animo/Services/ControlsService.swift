import AppKit
import IOKit.pwr_mgt

/// The quick actions of the Controls page.
final class ControlsService {
    private let store: ControlsStore
    private var assertion: IOPMAssertionID = 0
    private var appearance: NSKeyValueObservation?

    var onAlert: (IslandAlert.Kind) -> Void = { _ in }
    /// Closes the island before actions that need a clear screen.
    var onNeedsScreen: () -> Void = {}

    init(store: ControlsStore) {
        self.store = store
        store.onAwake = { [weak self] in self?.toggleAwake() }
        store.onAppearance = { [weak self] in self?.toggleAppearance() }
        store.onPickColor = { [weak self] in self?.pickColor() }
        store.onScreenshot = { [weak self] in self?.takeScreenshot() }
        store.onLock = { [weak self] in self?.lockScreen() }
    }

    func start() {
        appearance = NSApp.observe(\.effectiveAppearance, options: [.initial]) { [weak self] app, _ in
            MainActor.assumeIsolated {
                self?.store.isDark = app.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            }
        }
    }

    func stop() { releaseAssertion() }

    // MARK: Keep awake

    private func toggleAwake() {
        if store.isAwake {
            releaseAssertion()
        } else {
            let result = IOPMAssertionCreateWithName(
                kIOPMAssertionTypePreventUserIdleDisplaySleep as CFString, IOPMAssertionLevel(kIOPMAssertionLevelOn),
                "\(Brand.name) is keeping the display awake" as CFString, &assertion)
            guard result == kIOReturnSuccess else { return }
        }
        store.isAwake.toggle()
        onAlert(.awake(store.isAwake))
    }

    private func releaseAssertion() {
        guard assertion != 0 else { return }
        IOPMAssertionRelease(assertion)
        assertion = 0
    }

    // MARK: Appearance

    private func toggleAppearance() {
        typealias SetTheme = @convention(c) (Bool) -> Void
        let handle = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_NOW)
        guard let symbol = dlsym(handle, "SLSSetAppearanceThemeLegacy") else { return }
        unsafeBitCast(symbol, to: SetTheme.self)(!store.isDark)
    }

    // MARK: Screen

    private func pickColor() {
        onNeedsScreen()
        NSColorSampler().show { [weak self] color in
            guard let color = color?.usingColorSpace(.sRGB) else { return }
            MainActor.assumeIsolated {
                let hex = String(
                    format: "#%02X%02X%02X",
                    Int((color.redComponent * 255).rounded()), Int((color.greenComponent * 255).rounded()), Int((color.blueComponent * 255).rounded()))
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(hex, forType: .string)
                self?.onAlert(.color(hex: hex, red: color.redComponent, green: color.greenComponent, blue: color.blueComponent))
            }
        }
    }

    private func takeScreenshot() {
        onNeedsScreen()
        let url = URL(fileURLWithPath: "/System/Applications/Utilities/Screenshot.app")
        Task {
            try? await Task.sleep(for: .milliseconds(380))
            _ = try? await NSWorkspace.shared.openApplication(at: url, configuration: .init())
        }
    }

    private func lockScreen() {
        onNeedsScreen()
        typealias Lock = @convention(c) () -> Int32
        let handle = dlopen("/System/Library/PrivateFrameworks/login.framework/login", RTLD_NOW)
        guard let symbol = dlsym(handle, "SACLockScreenImmediate") else { return }
        _ = unsafeBitCast(symbol, to: Lock.self)()
    }
}
