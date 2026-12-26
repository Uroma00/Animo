import SwiftUI

/// The minute dial: drag it or scroll with two fingers, with a haptic tick at every minute.
struct MinuteDial: View {
    @Binding var value: Double
    var range: ClosedRange<Double> = 1...180
    var tint = Ink.orange
    var onTick: () -> Void = {}

    static let pitch: CGFloat = 11

    @Environment(\.staticTime) private var staticTime
    @State private var dragStart: Double?
    @State private var settle: Task<Void, Never>?

    var body: some View {
        DialFace(value: value, tint: tint, range: range)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 1)
                    .onChanged { drag in
                        let start = dragStart ?? value
                        dragStart = start
                        move(to: start - Double(drag.translation.width / Self.pitch))
                    }
                    .onEnded { drag in
                        let start = dragStart ?? value
                        dragStart = nil
                        snap(to: start - Double(drag.predictedEndTranslation.width / Self.pitch))
                    }
            )
            .overlay {
                if staticTime == nil { ScrollCatcher { event in
                    let delta = abs(event.scrollingDeltaX) > abs(event.scrollingDeltaY) ? -event.scrollingDeltaX : event.scrollingDeltaY
                    move(to: value + Double(delta / Self.pitch) * (event.hasPreciseScrollingDeltas ? 0.7 : 4))
                    settle?.cancel()
                    settle = Task {
                        try? await Task.sleep(for: .milliseconds(140))
                        guard !Task.isCancelled else { return }
                        snap(to: value)
                    }
                } }
            }
            .accessibilityElement()
            .accessibilityLabel("Minutes")
            .accessibilityValue("\(Int(value.rounded()))")
            .accessibilityAdjustableAction { direction in
                snap(to: value.rounded() + (direction == .increment ? 1 : -1))
            }
    }

    private func move(to target: Double) {
        let clamped = min(range.upperBound, max(range.lowerBound, target))
        if Int(clamped.rounded()) != Int(value.rounded()) { onTick() }
        value = clamped
    }

    private func snap(to target: Double) {
        let clamped = min(range.upperBound, max(range.lowerBound, target)).rounded()
        withAnimation(.spring(duration: 0.45, bounce: 0.18)) { value = clamped }
    }
}

/// The dial's drawing, animatable on its value.
struct DialFace: View, Animatable {
    var value: Double
    var tint: Color
    var range: ClosedRange<Double>

    var animatableData: Double {
        get { value }
        set { value = newValue }
    }

    var body: some View {
        Canvas { context, size in
            let middle = size.width / 2
            let visible = Int(middle / MinuteDial.pitch) + 1
            let center = Int(value.rounded())
            for minute in (center - visible)...(center + visible) where Double(minute) >= range.lowerBound && Double(minute) <= range.upperBound {
                let x = middle + CGFloat(Double(minute) - value) * MinuteDial.pitch
                let distance = min(1, abs(x - middle) / middle)
                let fade = pow(1 - distance, 0.9)
                let isMajor = minute % 5 == 0
                let height: CGFloat = isMajor ? 16 : 9
                let tick = CGRect(x: x - 0.9, y: size.height - height, width: 1.8, height: height)
                context.fill(Path(roundedRect: tick, cornerRadius: 0.9), with: .color(.white.opacity((isMajor ? 0.85 : 0.38) * fade)))
                if isMajor {
                    let near = max(0, 1 - abs(CGFloat(Double(minute) - value)) / 2)
                    context.draw(
                        Text("\(minute)")
                            .font(.system(size: 11, weight: .semibold))
                            .monospacedDigit()
                            .foregroundStyle(.white.opacity((0.55 + 0.45 * near) * fade)),
                        at: CGPoint(x: x, y: size.height - 27)
                    )
                }
            }
            let needle = CGRect(x: middle - 1.4, y: size.height - 21, width: 2.8, height: 21)
            context.fill(Path(roundedRect: needle, cornerRadius: 1.4), with: .color(tint))
        }
    }
}
