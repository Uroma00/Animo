import AppKit

/// Brightness of the built-in display. Tells your key presses apart from the sensor's
/// automatic adjustments, which are slow and don't deserve an alert.
final class BrightnessService {
    private typealias Get = @convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32
    private typealias Set = @convention(c) (CGDirectDisplayID, Float) -> Int32
    private typealias Register = @convention(c) (CGDirectDisplayID, CGDirectDisplayID, CFNotificationCallback) -> Int32

    private static let handle = dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_NOW)
    private static weak var current: BrightnessService?

    private var registered: CGDirectDisplayID?
    private var samples: [(date: Date, value: Double)] = []
    private var showing = false

    var onAlert: (IslandAlert.Kind) -> Void = { _ in }

    private var display: CGDirectDisplayID? {
        var ids = [CGDirectDisplayID](repeating: 0, count: 8), count: UInt32 = 0
        CGGetOnlineDisplayList(8, &ids, &count)
        return ids.prefix(Int(count)).first { CGDisplayIsBuiltin($0) != 0 }
    }

    func start() {
        Self.current = self
        register()
        // With the lid closed at launch, the display shows up later.
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.register() }
        }
    }

    private func register() {
        let display = display
        defer { registered = display }
        guard let display, display != registered, let symbol = dlsym(Self.handle, "DisplayServicesRegisterForBrightnessChangeNotifications") else { return }
        _ = unsafeBitCast(symbol, to: Register.self)(display, display) { _, _, _, _, info in
            let value = (info as NSDictionary?)?["value"] as? Double
            Task { @MainActor in
                if let value { BrightnessService.current?.changed(to: value) }
            }
        }
    }

    private func changed(to value: Double) {
        let now = Date.now
        samples.append((now, value))
        samples.removeAll { now.timeIntervalSince($0.date) > 0.35 }
        let oldest = samples.first?.value ?? value
        if abs(value - oldest) > 0.03 { showing = true }
        guard showing else { return }
        onAlert(.brightness(level: value))
        Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(600))
            if let last = self?.samples.last, Date.now.timeIntervalSince(last.date) > 0.5 { self?.showing = false }
        }
    }

    /// Used when Animo handles the keys instead of the system indicators.
    func step(_ direction: Double, fine: Bool) {
        guard let display, let get = dlsym(Self.handle, "DisplayServicesGetBrightness"), let set = dlsym(Self.handle, "DisplayServicesSetBrightness") else { return }
        var value: Float = 0
        guard unsafeBitCast(get, to: Get.self)(display, &value) == 0 else { return }
        let step = (fine ? 1.0 / 64 : 1.0 / 16) * direction
        let target = min(1, max(0, ((Double(value) + step) * 64).rounded() / 64))
        _ = unsafeBitCast(set, to: Set.self)(display, Float(target))
        onAlert(.brightness(level: target))
    }
}
