import AVFoundation
import Foundation

/// The instants the music has to know.
nonisolated struct Cues: Sendable {
    var beat: Double
    var light: ClosedRange<Double>, words: Double, wake: Double
    var cuts: [Double], opens: [Double], droplet: Double
    var alerts: [Double], volume: [Double]
    var files: Double, lands: [Double], switches: [Double]
    var away: Double, closes: Double, dive: Double
    var name: Double, alight: Double, tagline: Double, last: Double
}

/// The soundtrack, synthesized from nothing: a heartbeat, a felt piano, strings and a tight rhythm.
/// Three notes ask at the beginning, the fourth one answers when the name lights up.
nonisolated struct Score {
    static let rate = 48_000.0

    private(set) var left: [Float] = []
    private(set) var right: [Float] = []

    private struct Bus {
        var left: [Double], right: [Double]
        init(_ count: Int) { left = [Double](repeating: 0, count: count); right = left }

        mutating func add(_ sound: [Double], at first: Int, _ l: Double, _ r: Double) {
            for index in max(0, -first)..<max(0, min(sound.count, left.count - first)) where !sound.isEmpty {
                left[first + index] += sound[index] * l
                right[first + index] += sound[index] * r
            }
        }
    }
    private enum Part { case music, drums, effects }

    private let count: Int
    private var music, drums, effects, hall, echo: Bus
    private var kicks: [Double] = []
    private var seed: UInt64 = 0xA9140

    init(duration: Double, cues: Cues) {
        count = Int(duration * Self.rate)
        music = Bus(count)
        drums = music
        effects = music
        hall = music
        echo = music
        compose(cues)
        finish(cues)
    }

    // MARK: Score

    private static func hz(_ note: Double) -> Double { 440 * pow(2, (note - 69) / 12) }

    /// D major. Bass, strings and the notes the ostinato may use, bar by bar from the awakening to the wide shot.
    private static let harmony: [(bass: Double, chord: [Double], notes: [Double])] = [
        (38, [57, 62, 64, 66], [62, 69, 74, 76]),  // D add9
        (35, [57, 61, 62, 66], [62, 66, 73, 74]),  // Bm9
        (31, [59, 62, 66, 69], [62, 66, 71, 74]),  // Gmaj9
        (33, [57, 61, 64, 71], [64, 69, 71, 76]),  // A add9
        (35, [57, 62, 66, 73], [62, 66, 73, 74]),  // Bm9
        (31, [59, 62, 69, 74], [62, 67, 71, 74]),  // G add9
    ]

    private mutating func compose(_ cue: Cues) {
        let beat = cue.beat, step = beat / 4, bar = beat * 4

        // In the dark: a low breath, a heart, three notes that don't resolve.
        strings([38, 45], at: 0, length: cue.wake - 0.15, gain: 0.016, from: 0.05, to: 0.42, attack: 1.4, release: 0.05)
        strings([62, 64, 69], at: 1.6, length: cue.wake - 1.75, gain: 0.010, from: 0.05, to: 0.75, attack: 1.9, release: 0.05)
        for (index, time) in [0.5, 1.5, 2.5, 3.25].enumerated() { heart(at: time, gain: 0.20 + 0.05 * Double(index)) }
        for (index, note) in [62.0, 69, 76].enumerated() { felt(note, at: cue.words + Double(index) * beat, gain: 0.105, pan: Double(index) * 0.25 - 0.25) }
        felt(38, at: cue.words, gain: 0.040, pan: 0)
        felt(57, at: cue.words + 3.5 * beat, gain: 0.055, pan: -0.2)
        shimmer(at: cue.light.lowerBound, length: cue.light.upperBound - cue.light.lowerBound, gain: 0.030, from: -0.9, to: 0.9)
        rise(to: cue.wake - 0.12, length: 1.7, gain: 0.17)
        backwards([62, 69, 76, 78], to: cue.wake - 0.10, length: 1.5, gain: 0.075)

        // It wakes up.
        boom(at: cue.wake, gain: 0.80)
        swoosh(at: cue.wake, length: 1.5, from: 5200, to: 420, gain: 0.100, send: 0.7)
        for (index, note) in [74.0, 81, 88, 90].enumerated() { bell(note, at: cue.wake + Double(index) * 0.045, gain: 0.042, pan: Double(index) * 0.4 - 0.6) }

        // The rhythm: three, three, two.
        let bars = Int(((cue.away - cue.wake) / bar).rounded())
        for index in 0..<bars {
            let start = cue.wake + Double(index) * bar, chord = Self.harmony[index], isFirst = index == 0, isAlerts = abs(start - cue.alerts[0]) < 0.01, isLast = index == bars - 1
            strings(chord.chord, at: start - (isFirst ? 0 : 0.04), length: bar + 0.05, gain: 0.0240, from: isFirst ? 0.95 : 0.60, to: 0.80, attack: isFirst ? 0.02 : 0.16, release: 0.5)
            kick(at: start, gain: 0.62)
            if isAlerts { for n in 1..<4 { kick(at: start + Double(n) * beat, gain: 0.56) } } else {
                kick(at: start + 2 * beat, gain: 0.58)
                kick(at: start + 2.75 * beat, gain: 0.34)
            }
            for n in [1.0, 3.0] { clap(at: start + n * beat, gain: isFirst ? 0.32 : 0.44) }
            for n in 0..<16 where !(isFirst && n < 4) { hat(at: start + Double(n) * step, gain: n % 4 == 2 ? 0.170 : n % 2 == 0 ? 0.095 : 0.060, length: n % 8 == 6 ? 0.13 : 0.035, pan: n % 2 == 0 ? 0.22 : -0.18) }
            for half in 0..<2 {
                let from = start + Double(half) * 2 * beat
                for (n, length) in [(0, 2.6), (3, 2.6), (6, 1.7)] { bass(chord.bass + (half == 1 && n == 6 ? 12 : 0), at: from + Double(n) * step, length: Double(length) * step, gain: n == 0 ? 0.200 : 0.165) }
            }
            let figure = [0, 2, 1, 3, 0, 2, 3, 1, 0, 2, 1, 3, 2, 3, 1, 2]
            for n in 0..<16 {
                let accent = [0, 3, 6, 8, 11, 14].contains(n) ? 1.0 : 0.52, lift = isLast && n >= 8 ? 12.0 : 0
                pluck(chord.notes[figure[n]] + 12 + lift, at: start + Double(n) * step, gain: 0.118 * accent * (isFirst ? 0.75 : 1), pan: n % 2 == 0 ? -0.35 : 0.35, open: 0.35 + 0.55 * Double(index) / Double(bars - 1))
            }
        }
        // Drums that push into the wide shot.
        for (n, gain) in [(10, 0.20), (12, 0.26), (13, 0.22), (14, 0.32), (15, 0.36)] { tom(at: cue.away - bar + Double(n) * step, pitch: 1.45 - 0.07 * Double(n - 10), gain: gain, pan: n % 2 == 0 ? -0.35 : 0.35) }
        for n in 0..<3 { tom(at: cue.files - 3 * step + Double(n) * step, pitch: 1.3 - 0.12 * Double(n), gain: 0.22 + 0.05 * Double(n), pan: Double(n) * 0.4 - 0.4) }
        rise(to: cue.away, length: 0.95, gain: 0.12)

        // What happens on screen.
        for time in cue.cuts { swoosh(at: time - 0.09, length: 0.24, from: 900, to: 3400, gain: 0.060, send: 0.25); tick(at: time, gain: 0.07, tone: 1500) }
        for time in cue.opens { blip(at: time + 0.01, from: 180, to: 420, length: 0.10, gain: 0.15); swoosh(at: time - 0.02, length: 0.38, from: 500, to: 2100, gain: 0.050, send: 0.3) }
        blip(at: cue.droplet, from: 330, to: 1150, length: 0.085, gain: 0.16)
        drop(at: cue.droplet + 0.08, pitch: 1.2, gain: 0.17, pan: 0.45)
        for (index, time) in cue.alerts.enumerated() { bell([81.0, 83, 85, 88][index], at: time, gain: 0.060, pan: [-0.3, 0.3, 0.4, -0.4][index]); pluck([69.0, 71, 73, 76][index] + 12, at: time, gain: 0.13, pan: 0, open: 1) }
        for (index, time) in cue.volume.enumerated() { blip(at: time, from: 620 + 130 * Double(index), to: 640 + 130 * Double(index), length: 0.05, gain: 0.085) }
        tick(at: cue.alerts[3] + 0.12, gain: 0.15, tone: 1500)
        tick(at: cue.alerts[3] + 0.17, gain: 0.12, tone: 2300)
        swoosh(at: cue.files - 0.05, length: 0.9, from: 320, to: 1700, gain: 0.085, send: 0.4)
        for (index, time) in cue.lands.enumerated() {
            blip(at: time, from: 250 + 70 * Double(index), to: 520 + 90 * Double(index), length: 0.07, gain: 0.17)
            pluck([74.0, 78, 81][index] + 12, at: time, gain: 0.12, pan: Double(index) * 0.4 - 0.4, open: 0.9)
        }
        for (index, time) in cue.switches.enumerated() { tick(at: time, gain: 0.16, tone: 2100); pluck([74.0, 76, 81][index] + 12, at: time, gain: 0.12, pan: Double(index) * 0.3 - 0.3, open: 1) }

        // The whole Mac: everything opens, the piano comes back.
        boom(at: cue.away, gain: 0.55)
        kicks.append(cue.away)
        strings([54, 57, 62, 64, 69, 74], at: cue.away - 0.03, length: bar, gain: 0.021, from: 0.95, to: 0.45, attack: 0.03, release: 0.8)
        strings([55, 59, 62, 66, 69], at: cue.away + bar - 0.10, length: cue.dive - cue.away - bar + 0.25, gain: 0.021, from: 0.45, to: 0.80, attack: 0.5, release: 0.25)
        bass(42, at: cue.away, length: bar * 0.95, gain: 0.115)
        bass(31, at: cue.away + bar, length: bar * 0.80, gain: 0.125)
        for (offset, note) in [(1.0, 78.0), (2, 76), (3, 74), (4, 69), (5, 74), (6, 76)] { felt(note, at: cue.away + offset * beat, gain: 0.170, pan: 0.15 * sin(offset)) }
        for n in 0..<14 { hat(at: cue.away + Double(n) * beat / 2, gain: 0.050, length: 0.04, pan: n % 2 == 0 ? 0.3 : -0.3) }
        swoosh(at: cue.away - 0.05, length: 2.3, from: 2600, to: 300, gain: 0.075, send: 0.6)
        blip(at: cue.closes, from: 420, to: 190, length: 0.10, gain: 0.13)
        backwards([57, 62, 66, 73], to: cue.name - 0.03, length: 0.75, gain: 0.115)
        swoosh(at: cue.dive - 0.05, length: 0.62, from: 320, to: 4200, gain: 0.150, send: 0.2)

        // The name.
        thud(at: cue.name, gain: 0.26)
        strings([38, 45], at: cue.name, length: cue.alight - cue.name - 0.08, gain: 0.012, from: 0.05, to: 0.30, attack: 0.5, release: 0.05)
        heart(at: cue.name + 0.45, gain: 0.30)
        shimmer(at: cue.name + 0.05, length: 0.85, gain: 0.034, from: -0.8, to: 0.8)
        boom(at: cue.alight, gain: 0.72)
        strings([50, 57, 62, 66], at: cue.alight, length: 2.6, gain: 0.022, from: 0.85, to: 0.10, attack: 0.03, release: 1.4)
        for (index, note) in [62.0, 69, 76, 78].enumerated() {
            felt(note, at: cue.alight + Double(index) * beat / 2, gain: index == 3 ? 0.230 : 0.190, pan: Double(index) * 0.2 - 0.3)
            bell(note + 12, at: cue.alight + Double(index) * beat / 2, gain: 0.030, pan: 0.3 - Double(index) * 0.2)
        }
        felt(38, at: cue.alight, gain: 0.090, pan: 0)
        drop(at: cue.alight + 0.12, pitch: 1.0, gain: 0.15, pan: 0)
        drop(at: cue.alight + 0.29, pitch: 1.5, gain: 0.06, pan: 0.4)
        for note in [55.0, 62, 66, 69] { felt(note, at: cue.tagline, gain: 0.060, pan: (note - 62) * 0.03) }
        felt(43, at: cue.tagline, gain: 0.050, pan: 0)
        for note in [57.0, 62, 66, 73] { felt(note, at: cue.last, gain: 0.060, pan: (note - 64) * 0.03) }
        felt(38, at: cue.last, gain: 0.050, pan: 0)
        bell(86, at: cue.last, gain: 0.034, pan: 0.2)
    }

    // MARK: Instruments

    private mutating func random() -> Double {
        seed = seed &* 6364136223846793005 &+ 1442695040888963407
        return Double(seed >> 33) / Double(1 << 31) * 2 - 1
    }

    private mutating func play(_ part: Part, _ sound: [Double], at time: Double, pan: Double = 0, send: Double, echo amount: Double = 0) {
        let first = Int((time * Self.rate).rounded()), angle = (pan + 1) * .pi / 4, l = cos(angle) * 1.4142, r = sin(angle) * 1.4142
        switch part {
        case .music: music.add(sound, at: first, l, r)
        case .drums: drums.add(sound, at: first, l, r)
        case .effects: effects.add(sound, at: first, l, r)
        }
        if send > 0 { hall.add(sound, at: first, l * send, r * send) }
        if amount > 0 { echo.add(sound, at: first, l * amount, r * amount) }
    }

    private func sound(_ length: Double, _ sample: (Double) -> Double) -> [Double] {
        (0..<max(0, Int(length * Self.rate))).map { sample(Double($0) / Self.rate) }
    }

    /// A piano with felt between hammers and strings.
    private mutating func felt(_ note: Double, at time: Double, gain: Double, pan: Double) {
        let f = Self.hz(note), slow = 0.42 * pow(f / 262, 0.62), knock = (0..<Int(0.05 * Self.rate)).map { _ in random() }
        var partials: [(w: Double, a: Double, d: Double)] = []
        for n in 1...9 {
            let k = Double(n), stretch = k * sqrt(1 + 0.00035 * k * k)
            guard f * stretch < 9000 else { break }
            partials.append((2 * .pi * f * stretch, pow(k, -1.75) * (n == 2 ? 0.85 : 1) * exp(-k * f / 5200), slow * (1 + 0.62 * (k - 1))))
        }
        var low = 0.0
        let tone = sound(min(6, 5.2 / slow)) { t in
            var value = 0.0
            for p in partials { value += p.a * (0.6 * sin(p.w * t) + 0.4 * sin(p.w * 1.0009 * t + 0.4)) * (0.55 * exp(-t * p.d * 3.4) + 0.45 * exp(-t * p.d)) }
            let index = Int(t * Self.rate)
            if index < knock.count { low += 0.10 * (knock[index] - low) } else { low *= 0.9 }
            return (value * min(1, t / 0.006) + low * 0.55 * exp(-t * 90)) * gain
        }
        play(.music, tone, at: time, pan: pan, send: 0.42, echo: 0.10)
    }

    /// A short, round synth: its high harmonics die first.
    private mutating func pluck(_ note: Double, at time: Double, gain: Double, pan: Double, open: Double) {
        let w = 2 * Double.pi * Self.hz(note), top = min(11, Int(11_000 / Self.hz(note)))
        guard top > 0 else { return }
        let tone = sound(0.42) { t in
            var value = 0.0
            for n in 1...top { value += sin(w * Double(n) * t) / pow(Double(n), 1.15) * exp(-t * (7 + Double(n - 1) * (17 - 9 * open))) }
            return value * min(1, t / 0.0018) * gain
        }
        play(.music, tone, at: time, pan: pan, send: 0.16, echo: 0.24)
    }

    private mutating func bell(_ note: Double, at time: Double, gain: Double, pan: Double) {
        let w = 2 * Double.pi * Self.hz(note), partials: [(Double, Double, Double)] = [(1, 1, 1.4), (2.0, 0.45, 2.2), (2.99, 0.22, 3.4), (4.17, 0.10, 5.2)]
        let tone = sound(3.2) { t in partials.reduce(0) { $0 + sin(w * $1.0 * t) * $1.1 * exp(-t * $1.2) } * min(1, t / 0.004) * gain }
        play(.effects, tone, at: time, pan: pan, send: 0.70)
    }

    /// The fundamental for large speakers, its harmonics for the small ones.
    private mutating func bass(_ note: Double, at time: Double, length: Double, gain: Double) {
        let w = 2 * Double.pi * Self.hz(note)
        let tone = sound(length + 0.10) { t in
            let envelope = min(1, t / 0.006) * (t < length ? 1 : max(0, 1 - (t - length) / 0.10)) * (0.60 + 0.40 * exp(-t * 7))
            var edge = 0.0
            for n in 2...9 { edge += sin(w * Double(n) * t) / Double(n) * exp(-t * Double(n) * 2.1) }
            return tanh((sin(w * t) + 0.62 * edge) * 1.25) * envelope * gain
        }
        play(.music, tone, at: time, send: 0.02)
    }

    private mutating func kick(at time: Double, gain: Double) {
        kicks.append(time)
        let tone = sound(0.40) { t in (sin(2 * .pi * (49 * t + 125 / 38 * (1 - exp(-t * 38)))) * exp(-t * 11) + 0.10 * sin(2 * .pi * 1900 * t) * exp(-t * 320)) * min(1, t / 0.0008) * gain }
        play(.drums, tone, at: time, send: 0.03)
    }

    private mutating func tom(at time: Double, pitch: Double, gain: Double, pan: Double) {
        let tone = sound(0.55) { t in sin(2 * .pi * pitch * (82 * t + 70 / 26 * (1 - exp(-t * 26)))) * exp(-t * 8.5) * min(1, t / 0.0012) * gain }
        play(.drums, tone, at: time, pan: pan, send: 0.30)
    }

    /// Lub, dub.
    private mutating func heart(at time: Double, gain: Double) {
        for (delay, pitch, strength) in [(0.0, 1.0, 1.0), (0.235, 1.18, 0.68)] {
            let tone = sound(0.45) { t in tanh(1.6 * sin(2 * .pi * pitch * (46 * t + 42 / 30 * (1 - exp(-t * 30))))) * exp(-t * 13) * min(1, t / 0.004) * gain * strength }
            play(.effects, tone, at: time + delay, send: 0.14)
        }
    }

    /// The great hit: a falling fundamental, air pushed away, a long rumble.
    private mutating func boom(at time: Double, gain: Double) {
        let body = sound(2.6) { t in tanh(1.5 * sin(2 * .pi * (36 * t + 105 / 13 * (1 - exp(-t * 13))))) * exp(-t * 2.4) * min(1, t / 0.0015) * gain }
        play(.effects, body, at: time, send: 0.10)
        var low = 0.0, lower = 0.0
        let source = (0..<Int(1.8 * Self.rate)).map { _ in random() }
        let air = source.enumerated().map { index, x -> Double in
            let t = Double(index) / Self.rate, a = 0.02 + 0.30 * exp(-t * 16)
            low += a * (x - low)
            lower += a * (low - lower)
            return lower * exp(-t * 3.4) * min(1, t / 0.001) * gain * 1.1
        }
        play(.effects, air, at: time, pan: -0.25, send: 0.55)
        play(.effects, air, at: time + 0.007, pan: 0.25, send: 0.55)
    }

    private mutating func thud(at time: Double, gain: Double) {
        play(.effects, sound(0.9) { t in sin(2 * .pi * (38 * t + 40 / 20 * (1 - exp(-t * 20)))) * exp(-t * 6) * min(1, t / 0.003) * gain }, at: time, send: 0.25)
    }

    /// A bubble of air that rings as it rises.
    private mutating func drop(at time: Double, pitch: Double, gain: Double, pan: Double) {
        let tone = sound(0.36) { t in
            let f0 = 560 * pitch, f1 = 1240 * pitch, phase = 2 * Double.pi * (f1 * t - (f1 - f0) / 30 * (1 - exp(-t * 30)))
            return (sin(phase) + 0.16 * sin(phase * 2)) * exp(-t * 19) * min(1, t / 0.0018) * gain
        }
        play(.effects, tone, at: time, pan: pan, send: 0.90)
    }

    private mutating func blip(at time: Double, from: Double, to: Double, length: Double, gain: Double) {
        let k = 3.2 / length
        play(.effects, sound(length * 3) { t in sin(2 * .pi * (to * t - (to - from) / k * (1 - exp(-t * k)))) * exp(-t * 2.2 / length) * min(1, t / 0.003) * gain }, at: time, send: 0.20)
    }

    private mutating func tick(at time: Double, gain: Double, tone: Double) {
        play(.effects, sound(0.030) { t in (sin(2 * .pi * tone * t) + 0.5 * sin(2 * .pi * tone * 1.73 * t)) * exp(-t * 270) * min(1, t / 0.0004) * gain }, at: time, send: 0.10)
    }

    /// Noise through a filter that moves; `shape` is its envelope from 0 to 1.
    private mutating func air(_ length: Double, from: Double, to: Double, width: Double, _ shape: (Double) -> Double) -> [Double] {
        let total = Int(length * Self.rate)
        var low = 0.0, band = 0.0, out = [Double](repeating: 0, count: total)
        for index in 0..<total {
            let p = Double(index) / Double(total), f = 2 * sin(.pi * min(from * pow(to / from, p), 7800) / Self.rate), x = random()
            low += f * band
            let high = x - low - width * band
            band += f * high
            out[index] = band * shape(p)
        }
        return out
    }

    private mutating func swoosh(at time: Double, length: Double, from: Double, to: Double, gain: Double, send: Double) {
        for pan in [-0.75, 0.75] { play(.effects, air(length, from: from, to: to, width: 0.75) { pow(sin(.pi * pow($0, 0.8)), 2) * gain }, at: time, pan: pan, send: send) }
    }

    /// Tension: it grows and stops all at once.
    private mutating func rise(to end: Double, length: Double, gain: Double) {
        for pan in [-0.8, 0.8] { play(.effects, air(length, from: 380, to: 6800, width: 0.55) { pow($0, 3.2) * min(1, (1 - $0) * 40) * gain }, at: end - length, pan: pan, send: 0.15) }
    }

    /// Light sliding on glass.
    private mutating func shimmer(at time: Double, length: Double, gain: Double, from: Double, to: Double) {
        let source = air(length, from: 5200, to: 7600, width: 0.9) { pow(sin(.pi * $0), 1.5) * gain * 1.4 }, pieces = 24, size = source.count / pieces
        for piece in 0..<pieces {
            // Overlapping windows carry it from one side to the other.
            let first = piece * size, slice = (0..<min(size * 2, source.count - first)).map { source[first + $0] * pow(sin(.pi * Double($0) / Double(size * 2)), 2) }
            play(.effects, slice, at: time + Double(first) / Self.rate, pan: from + (to - from) * Double(piece) / Double(pieces - 1), send: 0.55)
        }
        let scale: [Double] = [93, 98, 100, 105, 110]
        for n in 0..<Int(length * 7) {
            let p = (Double(n) + 0.5 + 0.4 * random()) / (length * 7), w = 2 * Double.pi * Self.hz(scale[Int(abs(random()) * 4.99)])
            play(.effects, sound(0.5) { t in sin(w * t) * exp(-t * 11) * min(1, t / 0.003) * gain * 0.26 * sin(.pi * p) }, at: time + p * length, pan: from + (to - from) * p, send: 0.9)
        }
    }

    /// A chord played backwards.
    private mutating func backwards(_ chord: [Double], to end: Double, length: Double, gain: Double) {
        for (index, note) in chord.enumerated() {
            let w = 2 * Double.pi * Self.hz(note)
            let tone = sound(length) { t in
                let p = t / length, envelope = pow(p, 3) * min(1, (1 - p) * 60)
                return (sin(w * t) + 0.35 * p * sin(2 * w * t) + 0.18 * p * p * sin(3 * w * t)) * envelope * gain
            }
            play(.music, tone, at: end - length, pan: Double(index) * 0.4 - 0.6, send: 0.18)
        }
    }

    private mutating func clap(at time: Double, gain: Double) {
        let total = Int(0.20 * Self.rate)
        var low = 0.0, band = 0.0, out = [Double](repeating: 0, count: total)
        let f = 2 * sin(Double.pi * 1750 / Self.rate)
        for index in 0..<total {
            let t = Double(index) / Self.rate, x = random()
            low += f * band
            let high = x - low - 0.62 * band
            band += f * high
            out[index] = band * (exp(-t * 420) + (t > 0.011 ? exp(-(t - 0.011) * 380) : 0) + (t > 0.021 ? exp(-(t - 0.021) * 38) : 0)) * gain
        }
        play(.drums, out, at: time - 0.012, pan: 0.05, send: 0.34)
    }

    private mutating func hat(at time: Double, gain: Double, length: Double, pan: Double) {
        let total = Int((length * 3 + 0.02) * Self.rate)
        var a = 0.0, b = 0.0, out = [Double](repeating: 0, count: total)
        for index in 0..<total {
            let t = Double(index) / Self.rate, x = random()
            a += 0.60 * (x - a)
            b += 0.60 * (x - a - b)
            out[index] = (x - a - b) * exp(-t / length * 1.6) * min(1, t / 0.0008) * gain
        }
        play(.drums, out, at: time, pan: pan, send: 0.08)
    }

    /// Strings: three voices per note, barely out of tune, opened to the sides. `from` and `to` are how bright they are.
    private mutating func strings(_ chord: [Double], at time: Double, length: Double, gain: Double, from: Double, to: Double, attack: Double, release: Double) {
        let size = 4096
        func table(_ slope: Double) -> [Double] {
            (0...size).map { index in
                let p = 2 * Double.pi * Double(index % size) / Double(size)
                return (1...14).reduce(0.0) { $0 + sin(p * Double($1) + Double($1 * $1) * 0.7) / pow(Double($1), slope) }
            }
        }
        let dark = table(2.9), open = table(1.30)
        for (index, note) in chord.enumerated() {
            for voice in 0..<3 {
                let step = Self.hz(note + [-0.060, 0.0, 0.065][voice]) / Self.rate * Double(size), pan = [-0.72, 0.0, 0.72][voice] * (index % 2 == 0 ? 1 : -1)
                var phase = Double((index * 911 + voice * 1777) % size)
                let tone = sound(length + release) { t in
                    let rise = min(1, t / attack), fall = t < length ? 1 : max(0, 1 - (t - length) / release)
                    let mix = max(0, min(1, from + (to - from) * min(1, t / length))) * (0.88 + 0.12 * sin(2 * .pi * 0.23 * (time + t) + Double(index)))
                    let whole = Int(phase), part = phase - Double(whole)
                    let a = dark[whole] + (dark[whole + 1] - dark[whole]) * part, b = open[whole] + (open[whole + 1] - open[whole]) * part
                    phase += step
                    if phase >= Double(size) { phase -= Double(size) }
                    return (a * (1 - mix) + b * mix) * rise * rise * (3 - 2 * rise) * fall * fall * gain
                }
                play(.music, tone, at: time, pan: pan, send: 0.30)
            }
        }
    }

    // MARK: Space and mastering

    private mutating func finish(_ cue: Cues) {
        // The music makes room for every kick.
        for index in 0..<count {
            let t = Double(index) / Self.rate
            var duck = 1.0
            for kick in kicks where t >= kick && t < kick + 0.4 { duck = min(duck, 1 - 0.42 * exp(-(t - kick) * 9) * min(1, (t - kick) / 0.004)) }
            music.left[index] *= duck
            music.right[index] *= duck
        }
        repeats(every: cue.beat * 0.75)
        reverberate()

        var l = [Double](repeating: 0, count: count), r = l
        for index in 0..<count {
            let t = Double(index) / Self.rate
            // Silence right before the awakening, and a held breath before the name.
            let breath = 1 - Ease.gate(t, cue.wake - 0.17, cue.wake - 0.10, cue.wake - 0.004) - 0.92 * Ease.gate(t, cue.name - 0.05, cue.name - 0.015, cue.name - 0.003)
            l[index] = (music.left[index] + drums.left[index] + effects.left[index] + echo.left[index] + hall.left[index]) * breath
            r[index] = (music.right[index] + drums.right[index] + effects.right[index] + echo.right[index] + hall.right[index]) * breath
        }
        master(&l, &r)
    }

    /// Echoes that bounce from side to side.
    private mutating func repeats(every time: Double) {
        let delay = Int(time * Self.rate)
        var lowLeft = 0.0, lowRight = 0.0
        let source = echo
        echo = Bus(count)
        for index in delay..<count {
            lowLeft += 0.30 * (source.right[index - delay] + echo.right[index - delay] * 0.42 - lowLeft)
            lowRight += 0.30 * (source.left[index - delay] + echo.left[index - delay] * 0.42 - lowRight)
            echo.left[index] = lowLeft
            echo.right[index] = lowRight
        }
    }

    /// A large, soft room: four diffusers, then eight lines woven together.
    private mutating func reverberate() {
        for (length, gain) in [(142, 0.70), (107, 0.70), (379, 0.62), (277, 0.62)] {
            for channel in 0..<2 {
                let size = length + channel * 13
                var line = [Double](repeating: 0, count: size), head = 0
                for index in 0..<count {
                    let x = channel == 0 ? hall.left[index] : hall.right[index], held = line[head], v = x - gain * held
                    line[head] = v
                    head = head + 1 == size ? 0 : head + 1
                    if channel == 0 { hall.left[index] = held + gain * v } else { hall.right[index] = held + gain * v }
                }
            }
        }
        let lengths = [1811, 2017, 2347, 2593, 2833, 3023, 3299, 3527], seconds = 2.9, feedback = lengths.map { pow(10, -3 * Double($0) / Self.rate / seconds) }, predelay = Int(0.022 * Self.rate)
        var lines = lengths.map { [Double](repeating: 0, count: $0) }, heads = [Int](repeating: 0, count: 8), damp = [Double](repeating: 0, count: 8), taps = damp
        var highLeft = 0.0, highRight = 0.0
        let source = hall
        for index in 0..<count {
            let x = index >= predelay ? source.left[index - predelay] : 0, y = index >= predelay ? source.right[index - predelay] : 0
            var sum = 0.0
            for k in 0..<8 {
                damp[k] += 0.50 * (lines[k][heads[k]] - damp[k])
                taps[k] = damp[k]
                sum += taps[k]
            }
            for k in 0..<8 {
                lines[k][heads[k]] = (taps[k] - sum * 0.25) * feedback[k] + (k % 2 == 0 ? x : y) * 0.5
                heads[k] = heads[k] + 1 == lengths[k] ? 0 : heads[k] + 1
            }
            let l = taps[0] - taps[2] + taps[4] - taps[6] + 0.5 * taps[1], r = taps[1] - taps[3] + taps[5] - taps[7] + 0.5 * taps[0]
            // The room never touches the bass.
            highLeft += 0.028 * (l - highLeft)
            highRight += 0.028 * (r - highRight)
            hall.left[index] = (l - highLeft) * 0.60
            hall.right[index] = (r - highRight) * 0.60
        }
    }

    private mutating func master(_ l: inout [Double], _ r: inout [Double]) {
        let a = exp(-2 * Double.pi * 27 / Self.rate)
        func cut(_ x: inout [Double]) {
            for _ in 0..<2 {
                var before = 0.0, after = 0.0
                for index in x.indices {
                    let y = a * (after + x[index] - before)
                    before = x[index]
                    after = y
                    x[index] = y
                }
            }
        }
        cut(&l)
        cut(&r)
        // A limiter that sees 5 ms ahead, then a tail that ends with the last frame.
        let drive = 1.42, ceiling = 0.85, ahead = Int(0.005 * Self.rate), release = 1 - exp(-1 / (0.14 * Self.rate))
        let peaks = (0..<count).map { max(abs(l[$0]), abs(r[$0])) * drive }
        var window: [Int] = [], head = 0, gain = 1.0
        left = [Float](repeating: 0, count: count)
        right = left
        for index in 0..<count {
            let incoming = min(count - 1, index + ahead)
            while window.count > head, peaks[window[window.count - 1]] <= peaks[incoming] { window.removeLast() }
            window.append(incoming)
            while window[head] < index { head += 1 }
            let needed = min(1, ceiling / max(0.0001, peaks[window[head]]))
            gain += (needed - gain) * (needed < gain ? 0.022 : release)
            let limit = min(gain, ceiling / max(0.0001, peaks[index])), t = Double(index) / Self.rate, end = Double(count) / Self.rate
            let fade = min(1, max(0, (end - t) / 1.2)), edge = fade * fade * (3 - 2 * fade) * min(1, t / 0.02)
            left[index] = Float(l[index] * drive * limit * edge)
            right[index] = Float(r[index] * drive * limit * edge)
        }
    }

    func write(to url: URL) throws {
        let file = try AVAudioFile(forWriting: url, settings: [
            AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: Self.rate, AVNumberOfChannelsKey: 2, AVLinearPCMBitDepthKey: 24,
            AVLinearPCMIsFloatKey: false, AVLinearPCMIsBigEndianKey: false,
        ])
        guard let format = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: Self.rate, channels: 2, interleaved: false),
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(count)), let channels = buffer.floatChannelData
        else { throw FilmError("no audio buffer") }
        buffer.frameLength = AVAudioFrameCount(count)
        for index in 0..<count {
            channels[0][index] = left[index]
            channels[1][index] = right[index]
        }
        try file.write(from: buffer)
    }
}
