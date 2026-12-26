import AppKit
import AudioToolbox
import CoreAudio

/// Volume, audio output, microphone: all from Core Audio, no permissions needed.
final class AudioService {
    private let store: AudioStore
    private var output = AudioObjectID(kAudioObjectUnknown)
    private var input = AudioObjectID(kAudioObjectUnknown)
    private var hasStarted = false
    private var volumeBlock: AudioObjectPropertyListenerBlock?
    private var inputBlock: AudioObjectPropertyListenerBlock?

    var onAlert: (IslandAlert.Kind) -> Void = { _ in }

    init(store: AudioStore) {
        self.store = store
        store.onToggleInput = { [weak self] in self?.toggleInputMute() }
    }

    func start() {
        let system = AudioObjectID(kAudioObjectSystemObject)
        listen(system, kAudioHardwarePropertyDefaultOutputDevice) { [weak self] in self?.outputChanged() }
        listen(system, kAudioHardwarePropertyDefaultInputDevice) { [weak self] in self?.inputChanged() }
        outputChanged()
        inputChanged()
        hasStarted = true
    }

    /// Nobody should be left with a silent microphone and no switch for it.
    func stop() {
        for microphone in Array(silenced.keys) where isMuted(microphone) { setMuted(microphone, false) }
    }

    // MARK: Output

    private func outputChanged() {
        let device: AudioObjectID = read(AudioObjectID(kAudioObjectSystemObject), kAudioHardwarePropertyDefaultOutputDevice) ?? 0
        guard device != 0, device != output else { return }

        if let volumeBlock {
            for selector in Self.volumeSelectors { unlisten(output, selector, kAudioDevicePropertyScopeOutput, volumeBlock) }
        }
        output = device
        volumeBlock = { [weak self] _, _ in MainActor.assumeIsolated { self?.volumeChanged() } }
        if let volumeBlock {
            for selector in Self.volumeSelectors { add(device, selector, kAudioDevicePropertyScopeOutput, volumeBlock) }
        }

        let name = string(device, kAudioObjectPropertyName) ?? "Output"
        let transport: UInt32 = read(device, kAudioDevicePropertyTransportType) ?? 0
        let isWireless = transport == kAudioDeviceTransportTypeBluetooth || transport == kAudioDeviceTransportTypeBluetoothLE
        store.outputName = name
        store.outputSymbol = Self.symbol(name: name, uid: string(device, kAudioDevicePropertyDeviceUID) ?? "", transport: transport)
        let level = readVolume()
        store.volume = level.volume
        store.isMuted = level.muted

        guard hasStarted else { return }
        if isWireless {
            let symbol = store.outputSymbol
            Task { [weak self] in
                let battery = await BluetoothBattery.percent(for: name)
                self?.onAlert(.device(name: name, symbol: symbol, battery: battery))
            }
        } else if transport == kAudioDeviceTransportTypeUSB || transport == kAudioDeviceTransportTypeAirPlay || transport == kAudioDeviceTransportTypeThunderbolt {
            onAlert(.device(name: name, symbol: store.outputSymbol, battery: nil))
        }
    }

    private static let volumeSelectors: [AudioObjectPropertySelector] = [kAudioHardwareServiceDeviceProperty_VirtualMainVolume, kAudioDevicePropertyMute]

    private func readVolume() -> (volume: Double, muted: Bool) {
        let volume: Float32 = read(output, kAudioHardwareServiceDeviceProperty_VirtualMainVolume, kAudioDevicePropertyScopeOutput) ?? 0
        let muted: UInt32 = read(output, kAudioDevicePropertyMute, kAudioDevicePropertyScopeOutput) ?? 0
        return (Double(volume), muted != 0)
    }

    private func volumeChanged() {
        let level = readVolume()
        guard abs(level.volume - store.volume) > 0.001 || level.muted != store.isMuted else { return }
        store.volume = level.volume
        store.isMuted = level.muted
        onAlert(.volume(level: level.volume, muted: level.muted))
    }

    /// Volume step for the media keys, one sixteenth as in macOS.
    func stepVolume(_ direction: Double, fine: Bool) {
        let step = (fine ? 1.0 / 64 : 1.0 / 16) * direction
        let target = min(1, max(0, ((store.volume + step) * 64).rounded() / 64))
        if store.isMuted, direction > 0 { setMute(false) }
        write(output, kAudioHardwareServiceDeviceProperty_VirtualMainVolume, kAudioDevicePropertyScopeOutput, Float32(target))
        store.volume = target
        onAlert(.volume(level: target, muted: store.isMuted))
    }

    func toggleMute() { setMute(!store.isMuted) }

    private func setMute(_ muted: Bool) {
        write(output, kAudioDevicePropertyMute, kAudioDevicePropertyScopeOutput, UInt32(muted ? 1 : 0))
        store.isMuted = muted
        onAlert(.volume(level: store.volume, muted: muted))
    }

    // MARK: Microphone

    private func inputChanged() {
        let device: AudioObjectID = read(AudioObjectID(kAudioObjectSystemObject), kAudioHardwarePropertyDefaultInputDevice) ?? 0
        guard device != input else { return }
        if let inputBlock {
            unlisten(input, kAudioDevicePropertyDeviceIsRunningSomewhere, kAudioObjectPropertyScopeGlobal, inputBlock)
            for selector in [Self.mute, Self.gain] { unlisten(input, selector, kAudioDevicePropertyScopeInput, inputBlock) }
        }
        input = device
        guard device != 0 else { return }
        inputBlock = { [weak self] _, _ in MainActor.assumeIsolated { self?.readInput() } }
        if let inputBlock {
            add(device, kAudioDevicePropertyDeviceIsRunningSomewhere, kAudioObjectPropertyScopeGlobal, inputBlock)
            for selector in [Self.mute, Self.gain] { add(device, selector, kAudioDevicePropertyScopeInput, inputBlock) }
        }
        readInput()
    }

    private func readInput() {
        let running: UInt32 = read(input, kAudioDevicePropertyDeviceIsRunningSomewhere) ?? 0
        store.isMicrophoneInUse = running != 0
        store.isInputMuted = isMuted(input)
    }

    private static let mute = AudioObjectPropertySelector(kAudioDevicePropertyMute)
    private static let gain = AudioObjectPropertySelector(kAudioHardwareServiceDeviceProperty_VirtualMainVolume)
    /// The microphones muted from here, with the gain they had.
    private var silenced: [AudioObjectID: Float32] = [:]

    /// Always asked to the microphone itself: a wrong answer here would be worse than none.
    private func isMuted(_ microphone: AudioObjectID) -> Bool {
        let muted: UInt32 = read(microphone, Self.mute, kAudioDevicePropertyScopeInput) ?? 0
        let gain: Float32 = read(microphone, Self.gain, kAudioDevicePropertyScopeInput) ?? 1
        return muted != 0 || gain == 0
    }

    private func setMuted(_ microphone: AudioObjectID, _ muted: Bool) {
        let scope = kAudioDevicePropertyScopeInput
        let gain: Float32 = read(microphone, Self.gain, scope) ?? 1
        let hasSwitch = isSettable(microphone, Self.mute, scope)
        if hasSwitch { write(microphone, Self.mute, scope, UInt32(muted ? 1 : 0)) }
        if muted {
            silenced[microphone] = gain
            // Without a switch, the gain goes to zero.
            if !hasSwitch { write(microphone, Self.gain, scope, Float32(0)) }
        } else {
            let previous = silenced.removeValue(forKey: microphone) ?? 0.7
            if gain == 0 { write(microphone, Self.gain, scope, previous) }
        }
    }

    private func toggleInputMute() {
        let wanted = !store.isInputMuted
        setMuted(input, wanted)
        store.isInputMuted = isMuted(input)
        // Some have no switch at all: better a beep than a false promise.
        store.isInputMuted == wanted ? onAlert(.microphone(muted: wanted)) : NSSound.beep()
    }

    // MARK: Symbols

    static func symbol(name: String, uid: String, transport: UInt32) -> String {
        let lower = name.lowercased()
        if lower.contains("airpods max") { return "airpodsmax" }
        if lower.contains("airpods pro") { return "airpodspro" }
        if lower.contains("airpods") { return "airpods" }
        if lower.contains("beats") { return "beats.headphones" }
        if lower.contains("homepod") { return "homepod.fill" }
        return switch transport {
        case kAudioDeviceTransportTypeBluetooth, kAudioDeviceTransportTypeBluetoothLE: "headphones"
        case kAudioDeviceTransportTypeAirPlay: "airplay.audio"
        case kAudioDeviceTransportTypeBuiltIn: uid.localizedCaseInsensitiveContains("headphone") ? "headphones" : "laptopcomputer"
        case kAudioDeviceTransportTypeHDMI, kAudioDeviceTransportTypeDisplayPort: "display"
        default: "hifispeaker.fill"
        }
    }

    // MARK: Core Audio

    private func address(_ selector: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }

    private func read<T: BitwiseCopyable>(_ id: AudioObjectID, _ selector: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> T? {
        var address = address(selector, scope)
        guard AudioObjectHasProperty(id, &address) else { return nil }
        var size = UInt32(MemoryLayout<T>.size)
        return withUnsafeTemporaryAllocation(of: T.self, capacity: 1) { buffer in
            guard let base = buffer.baseAddress, AudioObjectGetPropertyData(id, &address, 0, nil, &size, base) == noErr else { return nil }
            return base.pointee
        }
    }

    private func string(_ id: AudioObjectID, _ selector: AudioObjectPropertySelector) -> String? {
        var address = address(selector, kAudioObjectPropertyScopeGlobal)
        var size = UInt32(MemoryLayout<CFString?>.size)
        var value: Unmanaged<CFString>?
        guard AudioObjectGetPropertyData(id, &address, 0, nil, &size, &value) == noErr else { return nil }
        return value?.takeRetainedValue() as String?
    }

    private func isSettable(_ id: AudioObjectID, _ selector: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope) -> Bool {
        var address = address(selector, scope)
        var settable: DarwinBoolean = false
        return AudioObjectHasProperty(id, &address) && AudioObjectIsPropertySettable(id, &address, &settable) == noErr && settable.boolValue
    }

    private func write<T: BitwiseCopyable>(_ id: AudioObjectID, _ selector: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope, _ value: T) {
        guard isSettable(id, selector, scope) else { return }
        var address = address(selector, scope)
        var value = value
        AudioObjectSetPropertyData(id, &address, 0, nil, UInt32(MemoryLayout<T>.size), &value)
    }

    private func listen(_ id: AudioObjectID, _ selector: AudioObjectPropertySelector, _ action: @escaping () -> Void) {
        add(id, selector, kAudioObjectPropertyScopeGlobal) { _, _ in MainActor.assumeIsolated { action() } }
    }

    private func add(_ id: AudioObjectID, _ selector: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope, _ block: @escaping AudioObjectPropertyListenerBlock) {
        var address = address(selector, scope)
        if AudioObjectHasProperty(id, &address) { AudioObjectAddPropertyListenerBlock(id, &address, .main, block) }
    }

    private func unlisten(_ id: AudioObjectID, _ selector: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope, _ block: @escaping AudioObjectPropertyListenerBlock) {
        var address = address(selector, scope)
        AudioObjectRemovePropertyListenerBlock(id, &address, .main, block)
    }
}

/// Remaining headphone battery, read from the system's Bluetooth report.
enum BluetoothBattery {
    @concurrent
    nonisolated static func percent(for name: String) async -> Int? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/sbin/system_profiler")
        process.arguments = ["SPBluetoothDataType", "-json", "-timeout", "4"]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        guard (try? process.run()) != nil else { return nil }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()

        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let sections = root["SPBluetoothDataType"] as? [[String: Any]]
        else { return nil }
        for section in sections {
            for entry in section["device_connected"] as? [[String: Any]] ?? [] {
                for (device, value) in entry where device == name {
                    guard let properties = value as? [String: Any] else { continue }
                    let levels = ["device_batteryLevelMain", "device_batteryLevelLeft", "device_batteryLevelRight"]
                        .compactMap { properties[$0] as? String }
                        .compactMap { Int($0.trimmingCharacters(in: CharacterSet.decimalDigits.inverted)) }
                    return levels.min()
                }
            }
        }
        return nil
    }
}
