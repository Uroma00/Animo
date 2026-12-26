import SwiftUI

@Observable
final class TimerStore {
    nonisolated enum Phase: Equatable, Sendable {
        case idle
        case running(end: Date)
        case paused(remaining: TimeInterval)
        case ringing
    }

    private(set) var phase: Phase = .idle
    private(set) var total: TimeInterval = 0
    /// Whole seconds to show: changes once a second.
    private(set) var secondsLeft = 0
    /// Minutes chosen on the dial.
    var selection: Double = 5

    private var frozenFraction: Double?

    @ObservationIgnored private var ticker: Task<Void, Never>?
    @ObservationIgnored var onFinish: (Int) -> Void = { _ in }
    @ObservationIgnored var onStart: (Int) -> Void = { _ in }

    var isActive: Bool {
        switch phase {
        case .running, .paused: true
        default: false
        }
    }

    var isPaused: Bool {
        if case .paused = phase { return true }
        return false
    }

    var minutes: Int { max(1, Int((total / 60).rounded())) }

    func remaining(at date: Date = .now) -> TimeInterval {
        switch phase {
        case .running(let end): max(0, end.timeIntervalSince(date))
        case .paused(let remaining): remaining
        default: 0
        }
    }

    /// Fraction still to go, from 1 to 0.
    func fraction(at date: Date = .now) -> Double {
        frozenFraction ?? (total > 0 ? min(1, max(0, remaining(at: date) / total)) : 0)
    }

    /// How far an indicator `length` points long moves in one second.
    func speed(over length: CGFloat) -> Double {
        guard case .running = phase, frozenFraction == nil, total > 0 else { return 0 }
        return length / total
    }

    func start(minutes: Double) {
        start(seconds: max(1, (minutes * 60).rounded()))
        onStart(self.minutes)
    }

    func start(seconds: TimeInterval) {
        total = seconds
        run(for: seconds)
    }

    func toggle() {
        switch phase {
        case .running: 
            let left = remaining()
            ticker?.cancel()
            withAnimation(Motion.quick) { phase = .paused(remaining: left) }
        case .paused(let left):
            run(for: left)
        default:
            break
        }
    }

    func cancel() {
        ticker?.cancel()
        withAnimation(Motion.content) {
            phase = .idle
            secondsLeft = 0
        }
    }

    func addMinute() {
        guard case .running(let end) = phase else { return }
        total += 60
        run(for: end.timeIntervalSinceNow + 60)
    }

    private func run(for seconds: TimeInterval) {
        let end = Date.now.addingTimeInterval(seconds)
        withAnimation(Motion.content) {
            phase = .running(end: end)
            secondsLeft = Int(seconds.rounded(.up))
        }
        ticker?.cancel()
        ticker = Task { [weak self] in
            while !Task.isCancelled {
                let left = end.timeIntervalSinceNow
                if left <= 0.02 { break }
                // Wakes up exactly at the next whole second.
                let fraction = left.truncatingRemainder(dividingBy: 1)
                try? await Task.sleep(for: .seconds(fraction > 0.02 ? fraction : 1))
                guard !Task.isCancelled, let self else { return }
                let whole = max(0, Int(end.timeIntervalSinceNow.rounded()))
                if whole != self.secondsLeft {
                    withAnimation(Motion.quick) { self.secondsLeft = whole }
                }
            }
            guard !Task.isCancelled, let self else { return }
            self.finish()
        }
    }

    private func finish() {
        withAnimation(Motion.content) { phase = .ringing }
        onFinish(minutes)
    }

    /// Sets a frozen state: used by the previews and the film.
    func freeze(total: TimeInterval, left: TimeInterval, paused: Bool = false) {
        self.total = total
        secondsLeft = Int(left.rounded(.up))
        frozenFraction = total > 0 ? min(1, max(0, left / total)) : 0
        phase = paused ? .paused(remaining: left) : .running(end: .now.addingTimeInterval(left))
    }

    static func clock(_ seconds: Int) -> String {
        let h = seconds / 3600, m = seconds % 3600 / 60, s = seconds % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%d:%02d", m, s)
    }
}
