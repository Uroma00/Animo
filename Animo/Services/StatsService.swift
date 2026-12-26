import Darwin
import Foundation

/// Processor, memory, disk and network. Measures only while the Controls page is visible.
final class StatsService {
    private let store: StatsStore
    private var loop: Task<Void, Never>?
    private var ticks: [UInt32]?
    private var traffic: (date: Date, down: UInt64, up: UInt64)?

    init(store: StatsStore) {
        self.store = store
        store.onVisibility = { [weak self] visible in visible ? self?.start() : self?.stop() }
    }

    private func start() {
        loop?.cancel()
        ticks = nil
        traffic = nil
        sample()
        loop = Task { [weak self] in
            // A quick first update, then take it easy.
            try? await Task.sleep(for: .milliseconds(450))
            while !Task.isCancelled {
                self?.sample()
                try? await Task.sleep(for: .seconds(2))
            }
        }
    }

    private func stop() { loop?.cancel() }

    private func sample() {
        if let latest = cpuTicks() {
            if let ticks {
                // The counters have 32 bits and start over every few weeks.
                let spent = zip(latest, ticks).map { Double($0 &- $1) }, total = spent.reduce(0, +)
                if total > 0 { store.cpu = 1 - spent[Int(CPU_STATE_IDLE)] / total }
            }
            ticks = latest
        }
        store.memory = memoryPressure()
        store.disk = diskUsage()
        let bytes = networkBytes(), now = Date.now
        if let traffic {
            let elapsed = max(0.1, now.timeIntervalSince(traffic.date))
            // An adapter that's unplugged takes its count away with it.
            store.download = max(0, Double(bytes.down) - Double(traffic.down)) / elapsed
            store.upload = max(0, Double(bytes.up) - Double(traffic.up)) / elapsed
        }
        traffic = (now, bytes.down, bytes.up)
    }

    /// Time spent since startup by all cores, in each of the four states.
    private func cpuTicks() -> [UInt32]? {
        var info = host_cpu_load_info()
        var count = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info>.size / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { host_statistics(mach_host_self(), HOST_CPU_LOAD_INFO, $0, &count) }
        }
        guard result == KERN_SUCCESS else { return nil }
        return [info.cpu_ticks.0, info.cpu_ticks.1, info.cpu_ticks.2, info.cpu_ticks.3]
    }

    /// The same math as "Memory Used" in Activity Monitor.
    private func memoryPressure() -> Double {
        var info = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.size / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count) }
        }
        guard result == KERN_SUCCESS else { return 0 }
        let app = UInt64(info.internal_page_count) - min(UInt64(info.internal_page_count), UInt64(info.purgeable_count))
        let pages = app + UInt64(info.wire_count) + UInt64(info.compressor_page_count)
        return min(1, Double(pages) * Double(getpagesize()) / Double(ProcessInfo.processInfo.physicalMemory))
    }

    private func diskUsage() -> Double {
        let values = try? URL(fileURLWithPath: "/").resourceValues(forKeys: [.volumeTotalCapacityKey, .volumeAvailableCapacityForImportantUsageKey])
        guard let total = values?.volumeTotalCapacity, total > 0, let free = values?.volumeAvailableCapacityForImportantUsage else { return 0 }
        return 1 - Double(free) / Double(total)
    }

    /// 64-bit counters of physical interfaces only, so a VPN doesn't count twice.
    private func networkBytes() -> (down: UInt64, up: UInt64) {
        var mib: [Int32] = [CTL_NET, PF_ROUTE, 0, 0, NET_RT_IFLIST2, 0]
        var length = 0
        guard sysctl(&mib, 6, nil, &length, nil, 0) == 0, length > 0 else { return (0, 0) }
        var buffer = [UInt8](repeating: 0, count: length)
        guard sysctl(&mib, 6, &buffer, &length, nil, 0) == 0 else { return (0, 0) }

        var down: UInt64 = 0, up: UInt64 = 0
        buffer.withUnsafeBytes { raw in
            var offset = 0
            while offset + MemoryLayout<if_msghdr>.size <= length {
                let header = raw.loadUnaligned(fromByteOffset: offset, as: if_msghdr.self)
                guard header.ifm_msglen > 0 else { break }
                if Int32(header.ifm_type) == RTM_IFINFO2, offset + MemoryLayout<if_msghdr2>.size <= length {
                    let message = raw.loadUnaligned(fromByteOffset: offset, as: if_msghdr2.self)
                    if message.ifm_data.ifi_type == UInt8(IFT_ETHER) {
                        down &+= message.ifm_data.ifi_ibytes
                        up &+= message.ifm_data.ifi_obytes
                    }
                }
                offset += Int(header.ifm_msglen)
            }
        }
        return (down, up)
    }
}
