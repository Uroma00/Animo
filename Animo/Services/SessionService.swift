import AVFoundation
import CoreMediaIO
import Foundation

/// Mac unlocked and camera in use.
final class SessionService {
    private let store: AudioStore
    private var cameras: Set<CMIOObjectID> = []

    var onUnlock: () -> Void = {}

    init(store: AudioStore) { self.store = store }

    func start() {
        DistributedNotificationCenter.default().addObserver(
            forName: .init("com.apple.screenIsUnlocked"), object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.onUnlock() }
        }
        watchCameras()
    }

    private func watchCameras() {
        var address = CMIOObjectPropertyAddress(
            mSelector: CMIOObjectPropertySelector(kCMIOHardwarePropertyDevices),
            mScope: CMIOObjectPropertyScope(kCMIOObjectPropertyScopeGlobal),
            mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementMain))
        CMIOObjectAddPropertyListenerBlock(CMIOObjectID(kCMIOObjectSystemObject), &address, .main) { [weak self] _, _ in
            MainActor.assumeIsolated { self?.readCameras() }
        }
        readCameras()
    }

    private func readCameras() {
        var address = CMIOObjectPropertyAddress(
            mSelector: CMIOObjectPropertySelector(kCMIOHardwarePropertyDevices),
            mScope: CMIOObjectPropertyScope(kCMIOObjectPropertyScopeGlobal),
            mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementMain))
        var size: UInt32 = 0, used: UInt32 = 0
        guard CMIOObjectGetPropertyDataSize(CMIOObjectID(kCMIOObjectSystemObject), &address, 0, nil, &size) == noErr else { return }
        var ids = [CMIOObjectID](repeating: 0, count: Int(size) / MemoryLayout<CMIOObjectID>.size)
        guard CMIOObjectGetPropertyData(CMIOObjectID(kCMIOObjectSystemObject), &address, 0, nil, size, &used, &ids) == noErr else { return }

        for id in ids where cameras.insert(id).inserted {
            var running = Self.runningAddress
            CMIOObjectAddPropertyListenerBlock(id, &running, .main) { [weak self] _, _ in
                MainActor.assumeIsolated { self?.readUsage() }
            }
        }
        readUsage()
    }

    private static var runningAddress: CMIOObjectPropertyAddress {
        CMIOObjectPropertyAddress(
            mSelector: CMIOObjectPropertySelector(kCMIODevicePropertyDeviceIsRunningSomewhere),
            mScope: CMIOObjectPropertyScope(kCMIOObjectPropertyScopeWildcard),
            mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementWildcard))
    }

    private func readUsage() {
        store.isCameraInUse = cameras.contains { id in
            var address = Self.runningAddress
            var running: UInt32 = 0, used: UInt32 = 0
            return CMIOObjectGetPropertyData(id, &address, 0, nil, UInt32(MemoryLayout<UInt32>.size), &used, &running) == noErr && running != 0
        }
    }
}
