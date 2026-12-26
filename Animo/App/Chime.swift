import AVFoundation

/// The timer's ringtone: three notes of wood and air, synthesized on the fly.
final class Chime {
    private var player: AVAudioPlayer?
    private var timeout: Task<Void, Never>?

    func ring() {
        stop()
        guard let player = try? AVAudioPlayer(data: Self.sound) else { return }
        player.numberOfLoops = -1
        player.volume = 0.55
        player.play()
        self.player = player
        timeout = Task { [weak self] in
            try? await Task.sleep(for: .seconds(45))
            if !Task.isCancelled { self?.stop() }
        }
    }

    func stop() {
        timeout?.cancel()
        player?.stop()
        player = nil
    }

    private static let sound: Data = {
        let rate = 44_100.0, length = 2.2
        var samples = [Float](repeating: 0, count: Int(rate * length))
        func strike(_ frequency: Double, at start: Double, gain: Double) {
            for index in Int(start * rate)..<samples.count {
                let t = Double(index) / rate - start
                let attack = min(1, t / 0.004)
                let body = sin(2 * .pi * frequency * t) * exp(-t * 4.2)
                let wood = sin(2 * .pi * frequency * 3.93 * t) * exp(-t * 17) * 0.28
                let air = sin(2 * .pi * frequency * 2 * t) * exp(-t * 7) * 0.16
                samples[index] += Float((body + wood + air) * attack * gain)
            }
        }
        // E, G sharp, B: a rising triplet, then a breath.
        strike(659.26, at: 0.00, gain: 0.34)
        strike(830.61, at: 0.15, gain: 0.32)
        strike(987.77, at: 0.30, gain: 0.36)
        strike(987.77, at: 0.62, gain: 0.22)

        var data = Data()
        func append<T: FixedWidthInteger>(_ value: T) { withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) } }
        let bytes = UInt32(samples.count * 2)
        data.append(contentsOf: Array("RIFF".utf8)); append(36 + bytes)
        data.append(contentsOf: Array("WAVEfmt ".utf8)); append(UInt32(16)); append(UInt16(1)); append(UInt16(1))
        append(UInt32(rate)); append(UInt32(rate) * 2); append(UInt16(2)); append(UInt16(16))
        data.append(contentsOf: Array("data".utf8)); append(bytes)
        for sample in samples { append(Int16(max(-1, min(1, sample)) * 32_000)) }
        return data
    }()
}
