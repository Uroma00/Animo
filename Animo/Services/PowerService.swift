import Foundation
import IOKit.ps

/// Battery and power adapter, through IOKit notifications.
final class PowerService {
    private let store: PowerStore
    private var source: CFRunLoopSource?
    private var hasRead = false
    private var warned: Set<Int> = []

    var onAlert: (IslandAlert.Kind) -> Void = { _ in }

    init(store: PowerStore) { self.store = store }

    func start() {
        let context = Unmanaged.passUnretained(self).toOpaque()
        source = IOPSNotificationCreateRunLoopSource({ context in
            guard let context else { return }
            MainActor.assumeIsolated { Unmanaged<PowerService>.fromOpaque(context).takeUnretainedValue().read() }
        }, context)?.takeRetainedValue()
        if let source { CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes) }
        NotificationCenter.default.addObserver(forName: .NSProcessInfoPowerStateDidChange, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.store.isLowPower = ProcessInfo.processInfo.isLowPowerModeEnabled }
        }
        read()
    }

    private func read() {
        store.isLowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
        let info = IOPSCopyPowerSourcesInfo().takeRetainedValue()
        let sources = IOPSCopyPowerSourcesList(info).takeRetainedValue() as [CFTypeRef]
        let battery = sources.lazy
            .compactMap { IOPSGetPowerSourceDescription(info, $0)?.takeUnretainedValue() as? [String: Any] }
            .first { $0[kIOPSTypeKey] as? String == kIOPSInternalBatteryType }
        guard let battery else {
            store.hasBattery = false
            return
        }

        store.hasBattery = true
        let wasPlugged = store.isPluggedIn
        let previous = store.percent
        let percent = battery[kIOPSCurrentCapacityKey] as? Int ?? 100
        store.percent = percent
        store.isCharging = battery[kIOPSIsChargingKey] as? Bool ?? false
        store.isPluggedIn = battery[kIOPSPowerSourceStateKey] as? String == kIOPSACPowerValue
        store.minutesToFull = (battery[kIOPSTimeToFullChargeKey] as? Int).flatMap { $0 > 0 ? $0 : nil }
        store.minutesToEmpty = (battery[kIOPSTimeToEmptyKey] as? Int).flatMap { $0 > 0 ? $0 : nil }

        defer { hasRead = true }
        guard hasRead else { return }

        if store.isPluggedIn != wasPlugged {
            warned.removeAll()
            onAlert(store.isPluggedIn ? .charging(percent: percent, full: percent >= 100) : .unplugged(percent: percent))
        } else if !store.isPluggedIn, percent < previous {
            for threshold in [20, 10, 5] where percent <= threshold && previous > threshold && !warned.contains(threshold) {
                warned.insert(threshold)
                onAlert(.lowBattery(percent: percent))
                break
            }
        }
    }
}
