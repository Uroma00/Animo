import SwiftUI

/// 120 beats per minute, 24 frames per second: a beat is exactly 12 frames, so every cut lands on the music.
nonisolated enum Beat {
    static let length = 0.5
    static let bar = length * 4
    static func at(_ bar: Int, _ beat: Double = 0) -> Double { Double(bar) * Self.bar + beat * length }
}

/// A value driven by springs. When a new destination arrives it keeps position and velocity,
/// exactly as SwiftUI does with an interrupted animation.
struct SpringTrack {
    private struct Key {
        var time: Double
        var target: Double
        var spring: Spring
    }

    private var start: Double
    private var keys: [Key] = []

    init(_ start: Double) { self.start = start }

    var target: Double { keys.last?.target ?? start }

    mutating func go(to target: Double, at time: Double, _ spring: Spring) {
        keys.append(Key(time: time, target: target, spring: spring))
    }

    func value(at time: Double) -> Double {
        var value = start, velocity = 0.0
        for (index, key) in keys.enumerated() {
            guard time > key.time else { break }
            let end = index + 1 < keys.count ? min(time, keys[index + 1].time) : time
            let elapsed = end - key.time, distance = key.target - value
            let next = value + key.spring.value(target: distance, initialVelocity: velocity, time: elapsed)
            velocity = key.spring.velocity(target: distance, initialVelocity: velocity, time: elapsed)
            value = next
        }
        return value
    }
}

/// Curves for what isn't a spring: camera, fades, light.
nonisolated enum Ease {
    static func clamp(_ x: Double) -> Double { min(1, max(0, x)) }
    /// Progress from 0 to 1 between two instants.
    static func ramp(_ time: Double, _ from: Double, _ to: Double) -> Double { clamp((time - from) / max(0.0001, to - from)) }
    static func smooth(_ x: Double) -> Double { x * x * x * (x * (x * 6 - 15) + 10) }
    /// Rises between the first two instants, then drops at once at the third.
    static func gate(_ time: Double, _ from: Double, _ to: Double, _ end: Double) -> Double { time < from || time >= end ? 0 : smooth(ramp(time, from, to)) }
    static func out(_ x: Double) -> Double { 1 - pow(1 - x, 3) }
    static func `in`(_ x: Double) -> Double { x * x * x }
    static func mix(_ a: Double, _ b: Double, _ x: Double) -> Double { a + (b - a) * x }
    static func mix(_ a: Point3, _ b: Point3, _ x: Double) -> Point3 { a + (b - a) * x }
}
