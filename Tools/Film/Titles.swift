import SwiftUI

/// The words of the film: each one rises out of focus and settles.
struct Titles: View {
    var captions: [Caption]
    var time: Double

    static func isVisible(_ caption: Caption, at time: Double) -> Bool { time > caption.enter && time < caption.exit + caption.leave }

    /// How much the picture has to darken behind the words.
    static func shade(_ captions: [Caption], at time: Double) -> Double {
        captions.map { Ease.smooth(Ease.ramp(time, $0.enter, $0.enter + 0.3)) * (1 - Ease.smooth(Ease.ramp(time, $0.exit, $0.exit + $0.leave))) * $0.shade }.max() ?? 0
    }

    var body: some View {
        ZStack {
            ForEach(captions.indices, id: \.self) { index in
                if Self.isVisible(captions[index], at: time) { line(captions[index]) }
            }
        }
        .frame(width: 1920, height: 1080)
    }

    private func line(_ caption: Caption) -> some View {
        let words = caption.text.split(separator: " ").map(String.init), stagger = caption.isQuick ? 0.04 : 0.07
        let enter = Spring(duration: caption.isQuick ? 0.36 : 0.62, bounce: 0), leave = Ease.smooth(Ease.ramp(time, caption.exit, caption.exit + caption.leave))
        return HStack(spacing: caption.size * 0.25) {
            ForEach(words.indices, id: \.self) { index in
                let p = enter.value(target: 1.0, time: max(0, time - caption.enter - Double(index) * stagger))
                Text(words[index])
                    .font(.system(size: caption.size, weight: caption.weight))
                    .tracking(-0.022 * caption.size)
                    .opacity(p)
                    .blur(radius: (1 - p) * caption.size * 0.16)
                    .offset(y: (1 - p) * caption.size * 0.30)
            }
        }
        .foregroundStyle(.white)
        .fixedSize()
        .opacity(caption.opacity * (1 - leave))
        .blur(radius: leave * caption.size * 0.12)
        .position(x: 960, y: caption.y)
    }
}
