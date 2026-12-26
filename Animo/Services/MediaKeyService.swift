import AppKit
import ApplicationServices

/// Optional: handles the volume and brightness keys instead of the macOS indicators.
/// Needs the Accessibility permission, which only you can grant in System Settings.
final class MediaKeyService {
    private var tap: CFMachPort?
    private var source: CFRunLoopSource?

    var onVolume: (_ direction: Double, _ fine: Bool) -> Void = { _, _ in }
    var onBrightness: (_ direction: Double, _ fine: Bool) -> Void = { _, _ in }
    var onMute: () -> Void = {}

    static var isTrusted: Bool { AXIsProcessTrusted() }

    static func requestTrust() {
        AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
    }

    var isRunning: Bool { tap != nil }

    func start() {
        guard tap == nil, Self.isTrusted else { return }
        let context = Unmanaged.passUnretained(self).toOpaque()
        tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
            eventsOfInterest: 1 << CGEventMask(NSEvent.EventType.systemDefined.rawValue),
            callback: { _, type, event, context in
                guard let context else { return Unmanaged.passUnretained(event) }
                let handled = MainActor.assumeIsolated {
                    Unmanaged<MediaKeyService>.fromOpaque(context).takeUnretainedValue().handle(type, event)
                }
                return handled ? nil : Unmanaged.passUnretained(event)
            }, userInfo: context)
        guard let tap else { return }
        source = CFMachPortCreateRunLoopSource(nil, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
    }

    func stop() {
        if let tap { CGEvent.tapEnable(tap: tap, enable: false) }
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        tap = nil
        source = nil
    }

    private func handle(_ type: CGEventType, _ cgEvent: CGEvent) -> Bool {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            return false
        }
        guard let event = NSEvent(cgEvent: cgEvent), event.type == .systemDefined, event.subtype.rawValue == 8 else { return false }
        let key = Int32((event.data1 & 0xFFFF_0000) >> 16)
        let isDown = ((event.data1 & 0xFF00) >> 8) == 0x0A
        let fine = event.modifierFlags.contains([.shift, .option])

        switch key {
        case NX_KEYTYPE_SOUND_UP: if isDown { onVolume(1, fine) }
        case NX_KEYTYPE_SOUND_DOWN: if isDown { onVolume(-1, fine) }
        case NX_KEYTYPE_MUTE: if isDown { onMute() }
        case NX_KEYTYPE_BRIGHTNESS_UP: if isDown { onBrightness(1, fine) }
        case NX_KEYTYPE_BRIGHTNESS_DOWN: if isDown { onBrightness(-1, fine) }
        default: return false
        }
        return true
    }
}
