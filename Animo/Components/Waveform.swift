import QuartzCore
import SwiftUI

/// Bars drawn from explicit levels: used by the recorder, the previews and the film.
struct WaveformBars: View {
    var levels: [CGFloat]
    var palette = ArtworkPalette.neutral
    var barWidth: CGFloat = 2.4
    var spacing: CGFloat = 1.8
    var height: CGFloat = 15

    var body: some View {
        HStack(spacing: spacing) {
            ForEach(levels.indices, id: \.self) { index in
                Capsule()
                    .frame(width: barWidth, height: max(barWidth, min(1, levels[index]) * height))
            }
        }
        .frame(height: height)
        .foregroundStyle(LinearGradient(colors: [palette.primary, palette.secondary], startPoint: .leading, endPoint: .trailing))
    }

    /// A believable but deterministic rhythm: same instant, same shape.
    static func pulse(count: Int, at time: Double, energy: Double = 1) -> [CGFloat] {
        (0..<count).map { index in
            let i = Double(index)
            let beat = pow(max(0, sin(time * 2 * .pi * 1.0 + i * 0.35)), 3)
            let ripple = 0.5 + 0.5 * sin(time * (7.3 + i * 1.7) + i * 2.1)
            let drift = 0.5 + 0.5 * sin(time * (3.1 + i * 0.6) + i * 0.9)
            let center = 1 - abs(i - Double(count - 1) / 2) / Double(count) * 0.7
            let value = (0.24 + 0.34 * ripple + 0.22 * drift + 0.28 * beat) * center
            return CGFloat(0.16 + (value - 0.16) * energy)
        }
    }
}

/// The waveform of the current song: alive in the app, drawn at a precise instant in previews and film.
struct MusicWaveform: View {
    @Environment(\.staticTime) private var staticTime
    var isPlaying: Bool
    var palette: ArtworkPalette
    var size: CGSize

    var body: some View {
        if let staticTime {
            let pitch = size.width / 5
            WaveformBars(
                levels: isPlaying ? WaveformBars.pulse(count: 5, at: staticTime) : [CGFloat](repeating: 0, count: 5),
                palette: palette, barWidth: pitch * 0.58, spacing: pitch * 0.42, height: size.height
            )
            .frame(width: size.width, height: size.height)
        } else {
            LiveWaveform(isPlaying: isPlaying, palette: palette).frame(width: size.width, height: size.height)
        }
    }
}

/// The living waveform next to the notch. Animated entirely by Core Animation:
/// the render server does the work, the app stays at rest.
struct LiveWaveform: NSViewRepresentable {
    var isPlaying: Bool
    var palette: ArtworkPalette
    var barCount = 5

    func makeNSView(context: Context) -> WaveformLayerView { WaveformLayerView(barCount: barCount) }

    func updateNSView(_ view: WaveformLayerView, context: Context) {
        view.apply(palette: palette)
        view.setPlaying(isPlaying && !Motion.reduced)
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: WaveformLayerView, context: Context) -> CGSize? {
        CGSize(width: proposal.width ?? 20, height: proposal.height ?? 16)
    }
}

final class WaveformLayerView: NSView {
    private let bars: [CALayer]
    private var isPlaying: Bool?
    private var palette: ArtworkPalette?

    init(barCount: Int) {
        bars = (0..<barCount).map { _ in CALayer() }
        super.init(frame: .zero)
        wantsLayer = true
        layer?.masksToBounds = false
        for bar in bars {
            bar.anchorPoint = CGPoint(x: 0.5, y: 0.5)
            bar.actions = ["position": NSNull(), "bounds": NSNull(), "cornerRadius": NSNull()]
            layer?.addSublayer(bar)
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func layout() {
        super.layout()
        let count = CGFloat(bars.count)
        let pitch = bounds.width / count
        let width = max(1.6, pitch * 0.58)
        for (index, bar) in bars.enumerated() {
            bar.position = CGPoint(x: pitch * (CGFloat(index) + 0.5), y: bounds.midY)
            bar.bounds = CGRect(x: 0, y: 0, width: width, height: width)
            bar.cornerRadius = width / 2
        }
        if let playing = isPlaying {
            isPlaying = nil
            setPlaying(playing)
        }
    }

    func apply(palette new: ArtworkPalette) {
        guard new != palette else { return }
        palette = new
        let from = NSColor(new.primary).usingColorSpace(.sRGB) ?? .white
        let to = NSColor(new.secondary).usingColorSpace(.sRGB) ?? .white
        CATransaction.begin()
        CATransaction.setAnimationDuration(0.5)
        for (index, bar) in bars.enumerated() {
            let t = CGFloat(index) / CGFloat(max(1, bars.count - 1))
            bar.backgroundColor = (from.blended(withFraction: t, of: to) ?? from).cgColor
        }
        CATransaction.commit()
    }

    func setPlaying(_ playing: Bool) {
        guard playing != isPlaying, bounds.height > 0 else {
            isPlaying = playing
            return
        }
        isPlaying = playing
        for (index, bar) in bars.enumerated() {
            let current = bar.presentation()?.bounds.height ?? bar.bounds.height
            bar.removeAllAnimations()
            if playing {
                let center = 1 - abs(CGFloat(index) - CGFloat(bars.count - 1) / 2) / CGFloat(bars.count) * 0.6
                var heights: [CGFloat] = [current]
                for step in 0..<9 {
                    let strong = (step + index) % 3 == 0
                    heights.append(bounds.height * center * CGFloat.random(in: strong ? 0.7...1.0 : 0.26...0.66))
                }
                let rise = CAKeyframeAnimation(keyPath: "bounds.size.height")
                rise.values = heights
                rise.calculationMode = .cubic
                rise.duration = Double.random(in: 1.9...2.5)
                rise.autoreverses = true
                rise.repeatCount = .infinity
                rise.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 60, preferred: 60)
                bar.add(rise, forKey: "pulse")
            } else {
                let settle = CASpringAnimation(perceptualDuration: 0.4, bounce: 0.1)
                settle.keyPath = "bounds.size.height"
                settle.fromValue = current
                settle.toValue = bar.bounds.height
                bar.add(settle, forKey: "settle")
            }
        }
    }
}
