import SwiftUI

/// The cover: a single view that travels between compact row, droplet and open panel.
struct ArtworkTile: View {
    var image: NSImage?
    var size: CGFloat
    var radius: CGFloat

    var body: some View {
        ZStack {
            if let image {
                Image(nsImage: image)
                    .resizable()
                    .interpolation(.high)
                    .aspectRatio(contentMode: .fill)
            } else {
                LinearGradient(colors: [Color(white: 0.30), Color(white: 0.17)], startPoint: .top, endPoint: .bottom)
                Image(systemName: "music.note")
                    .font(.system(size: size * 0.42, weight: .medium))
                    .foregroundStyle(.white.opacity(0.55))
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .strokeBorder(.white.opacity(0.10), lineWidth: 0.5)
        }
    }
}

extension ArtworkPalette {
    /// Finds the dominant tints, weighing every pixel by how vivid it is.
    nonisolated init(image: CGImage) {
        let side = 40
        var pixels = [UInt8](repeating: 0, count: side * side * 4)
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(
                data: &pixels, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4, space: space,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else {
            self = .neutral
            return
        }
        context.interpolationQuality = .medium
        context.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))

        struct Bin { var weight = 0.0, h = 0.0, s = 0.0, b = 0.0 }
        var bins = [Bin](repeating: Bin(), count: 24)
        for i in stride(from: 0, to: pixels.count, by: 4) {
            let r = Double(pixels[i]) / 255, g = Double(pixels[i + 1]) / 255, b = Double(pixels[i + 2]) / 255
            let high = max(r, g, b), low = min(r, g, b), delta = high - low
            guard high > 0.12, delta > 0.04 else { continue }
            var hue = 0.0
            if high == r { hue = (g - b) / delta } else if high == g { hue = 2 + (b - r) / delta } else { hue = 4 + (r - g) / delta }
            hue = (hue / 6 + 1).truncatingRemainder(dividingBy: 1)
            let saturation = delta / high
            let weight = pow(saturation, 1.4) * pow(high, 0.8)
            let index = min(23, Int(hue * 24))
            bins[index].weight += weight
            bins[index].h += hue * weight
            bins[index].s += saturation * weight
            bins[index].b += high * weight
        }

        let ranked = bins.indices.filter { bins[$0].weight > 6 }.sorted { bins[$0].weight > bins[$1].weight }
        guard let first = ranked.first else {
            self = .neutral
            return
        }
        func color(_ index: Int, lift: Double) -> Color {
            let bin = bins[index]
            return Color(
                hue: bin.h / bin.weight,
                saturation: min(0.82, max(0.34, bin.s / bin.weight)),
                brightness: min(1, max(0.86, bin.b / bin.weight + lift))
            )
        }
        let second = ranked.dropFirst().first { candidate in
            let distance = abs(candidate - first)
            return min(distance, 24 - distance) >= 3 && bins[candidate].weight > bins[first].weight * 0.18
        }
        self.init(primary: color(first, lift: 0.1), secondary: color(second ?? first, lift: second == nil ? 0 : 0.1))
    }
}
