import SwiftUI

/// The mark: a capsule and its reflection on the water.
struct BrandMark: Shape {
    /// 0 = just the capsule, 1 = full reflection. Animates the ripples as they arrive.
    var reflection: CGFloat = 1

    var animatableData: CGFloat {
        get { reflection }
        set { reflection = newValue }
    }

    /// Width to height ratio of the full mark.
    static let aspect: CGFloat = 100 / 62

    static func capsule(in rect: CGRect) -> CGRect {
        let unit = rect.width / 100
        return CGRect(x: rect.minX, y: rect.minY, width: 100 * unit, height: 33 * unit)
    }

    static func lines(in rect: CGRect) -> [CGRect] {
        let unit = rect.width / 100
        return [
            CGRect(x: rect.minX + 19 * unit, y: rect.minY + 41.5 * unit, width: 62 * unit, height: 7.5 * unit),
            CGRect(x: rect.minX + 36 * unit, y: rect.minY + 54.5 * unit, width: 28 * unit, height: 7.5 * unit),
        ]
    }

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let capsule = Self.capsule(in: rect)
        path.addRoundedRect(in: capsule, cornerSize: CGSize(width: capsule.height / 2, height: capsule.height / 2))
        for (index, line) in Self.lines(in: rect).enumerated() {
            let t = min(1, max(0, reflection * 1.4 - CGFloat(index) * 0.4))
            guard t > 0.01 else { continue }
            let width = max(line.height * t, line.width * t)
            let height = line.height * min(1, t * 1.6)
            let grown = CGRect(x: line.midX - width / 2, y: line.midY - height / 2, width: width, height: height)
            path.addRoundedRect(in: grown, cornerSize: CGSize(width: height / 2, height: height / 2))
        }
        return path
    }
}

/// Mother-of-pearl: the brand's iridescent background, drifting very slowly.
struct PearlBackground: View {
    var time: Double = 0
    var intensity: Double = 1

    var body: some View {
        let t = time
        func wave(_ speed: Double, _ phase: Double, _ amount: Double) -> Float { Float(sin(t * speed + phase) * amount) }
        let base = Color(.sRGB, red: 0.965, green: 0.96, blue: 0.975)
        func tone(_ index: Int, _ amount: Double) -> Color { base.mix(with: Ink.pearl[index], by: amount * intensity) }
        return MeshGradient(
            width: 3, height: 3,
            points: [
                [0, 0], [0.5 + wave(0.31, 0, 0.10), 0], [1, 0],
                [0, 0.5 + wave(0.27, 1.2, 0.10)], [0.5 + wave(0.37, 2.0, 0.14), 0.5 + wave(0.29, 0.6, 0.14)], [1, 0.5 + wave(0.33, 2.6, 0.10)],
                [0, 1], [0.5 + wave(0.25, 3.1, 0.12), 1], [1, 1],
            ],
            colors: [
                tone(3, 0.95), tone(4, 0.70), tone(0, 0.90),
                tone(4, 0.80), base, tone(1, 0.95),
                tone(2, 0.95), tone(3, 0.80), tone(4, 0.95),
            ],
            smoothsColors: true
        )
    }
}
