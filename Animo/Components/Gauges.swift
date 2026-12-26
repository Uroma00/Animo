import SwiftUI

/// The battery, in the style of the iOS status bar.
struct BatteryGlyph: View {
    var level: Double
    var tint: Color
    var isCharging = false
    var width: CGFloat = 25

    var body: some View {
        let height = width * 0.5
        HStack(spacing: width * 0.045) {
            ZStack(alignment: .leading) {
                Rectangle().fill(.white.opacity(0.34))
                Rectangle()
                    .fill(tint)
                    .frame(width: max(width * 0.12, width * min(1, max(0, level))))
            }
            .frame(width: width, height: height)
            .clipShape(RoundedRectangle(cornerRadius: height * 0.32, style: .continuous))
            .overlay {
                if isCharging {
                    Image(systemName: "bolt.fill")
                        .font(.system(size: height * 0.72, weight: .black))
                        .foregroundStyle(level > 0.55 ? .black : .white)
                        .transition(.scale.combined(with: .opacity))
                }
            }
            UnevenRoundedRectangle(bottomTrailingRadius: 2, topTrailingRadius: 2, style: .continuous)
                .fill(level > 0.985 ? tint : .white.opacity(0.42))
                .frame(width: width * 0.06, height: height * 0.36)
        }
    }
}

/// A progress ring with round caps.
struct RingGauge<Center: View>: View {
    var progress: Double
    var tint: Color
    var lineWidth: CGFloat = 3
    @ViewBuilder var center: Center

    var body: some View {
        ZStack {
            Circle().stroke(tint.opacity(0.26), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: min(1, max(0.001, progress)))
                .stroke(tint, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
            center
        }
        .padding(lineWidth / 2)
    }
}

extension RingGauge where Center == EmptyView {
    init(progress: Double, tint: Color, lineWidth: CGFloat = 3) {
        self.init(progress: progress, tint: tint, lineWidth: lineWidth) { EmptyView() }
    }
}

/// The level bar for volume and brightness.
struct LevelBar: View {
    var level: Double
    var tint: Color = .white
    var width: CGFloat = 58
    var height: CGFloat = 6

    var body: some View {
        Capsule()
            .fill(.white.opacity(0.24))
            .frame(width: width, height: height)
            .overlay(alignment: .leading) {
                Capsule()
                    .fill(tint)
                    .frame(width: max(level > 0.001 ? height : 0, width * min(1, max(0, level))), height: height)
            }
            .clipShape(Capsule())
    }
}
