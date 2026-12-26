import AppKit
import SwiftUI

/// Things drawn once and placed on the set.
enum Props {
    private static func draw(_ width: Int, _ height: Int, _ body: (CGContext) -> Void) -> CGImage {
        let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        body(context)
        return context.makeImage()!
    }

    // MARK: Keyboard deck

    /// The deck seen from above, as data: height in red, glowing legends in green, key caps in blue.
    static let deck: CGImage = {
        let scale = 2.6, size = CGSize(width: 1564, height: 1106), unit = 95.25
        return draw(Int(size.width * scale), Int(size.height * scale)) { c in
            // The origin becomes the far left corner, with y growing towards the viewer.
            c.translateBy(x: 0, y: size.height * scale)
            c.scaleBy(x: scale, y: -scale)
            func fill(_ rect: CGRect, _ radius: CGFloat, _ height: CGFloat, _ key: CGFloat) {
                c.setFillColor(CGColor(srgbRed: height, green: 0, blue: key, alpha: 1))
                c.addPath(CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil))
                c.fillPath()
            }
            fill(CGRect(origin: .zero, size: size), 0, 0.5, 0)

            let width = 14.5 * unit, left = (size.width - width) / 2, top = 112.0
            fill(CGRect(x: left - 7, y: top - 7, width: width + 14, height: 6 * unit + 14), 16, 0.30, 0)

            func legend(_ text: String, _ key: CGRect, isWord: Bool, atLeft: Bool = true) {
                let font = NSFont.systemFont(ofSize: isWord ? 15 : 27, weight: .regular)
                let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: NSColor.white]))
                let bounds = CTLineGetBoundsWithOptions(line, .useOpticalBounds)
                c.saveGState()
                if isWord {
                    c.translateBy(x: atLeft ? key.minX + 11 : key.maxX - 11 - bounds.width, y: key.maxY - 13)
                } else {
                    c.translateBy(x: key.midX - bounds.width / 2, y: key.midY + font.capHeight / 2)
                }
                c.scaleBy(x: 1, y: -1)
                c.textPosition = .zero
                CTLineDraw(line, c)
                c.restoreGState()
            }
            func row(_ index: Double, _ keys: [(String, Double)]) {
                var x = left
                for (number, key) in keys.enumerated() {
                    let rect = CGRect(x: x + 6.4, y: top + index * unit + 6.4, width: key.1 * unit - 12.8, height: unit - 12.8)
                    fill(rect, 9, 1, 1)
                    if !key.0.isEmpty { legend(key.0, rect, isWord: key.0.count > 1, atLeft: number < keys.count / 2) }
                    x += key.1 * unit
                }
            }
            func letters(_ text: String) -> [(String, Double)] { text.map { (String($0), 1) } }
            row(0, [("esc", 1.5)] + (1...12).map { ("F\($0)", 1) } + [("", 1)])
            row(1, letters("`1234567890-=") + [("delete", 1.5)])
            row(2, [("tab", 1.5)] + letters("QWERTYUIOP[]\\"))
            row(3, [("caps lock", 1.75)] + letters("ASDFGHJKL;'") + [("return", 1.75)])
            row(4, [("shift", 2.25)] + letters("ZXCVBNM,./") + [("shift", 2.25)])
            row(5, [("fn", 1), ("control", 1), ("option", 1), ("command", 1.25), ("", 5), ("command", 1.25), ("option", 1)])
            let arrows = left + 11.5 * unit, y = top + 5 * unit, half = unit / 2
            for (column, isUpper) in [(0, false), (1, true), (1, false), (2, false)] {
                fill(CGRect(x: arrows + Double(column) * unit + 6.4, y: y + (isUpper ? 6.4 : half + 1.2), width: unit - 12.8, height: half - 7.6), 7, 1, 1)
            }

            // Trackpad: only its groove shows.
            let pad = CGRect(x: size.width / 2 - 325, y: 700, width: 650, height: 392)
            fill(pad, 15, 0.38, 0)
            fill(pad.insetBy(dx: 1.6, dy: 1.6), 14, 0.5, 0)

            // Speakers.
            c.setFillColor(CGColor(srgbRed: 0.2, green: 0, blue: 0, alpha: 1))
            for column in 0..<9 {
                for line in 0..<80 {
                    let y = top + 4 + Double(line) * 7.1, inset = 20 + Double(column) * 6.6 + (line % 2 == 0 ? 0 : 3.3)
                    for x in [inset, size.width - inset] { c.fillEllipse(in: CGRect(x: x - 1.7, y: y - 1.7, width: 3.4, height: 3.4)) }
                }
            }
        }
    }()

    // MARK: Lettering

    /// The wordmark without its dot, white on black: the capsule brings that.
    static let lettering: CGImage = {
        let renderer = ImageRenderer(content: Wordmark(size: 200, showsDot: false).foregroundStyle(.white).background(.black))
        renderer.scale = 8
        return renderer.cgImage!
    }()
    static let letteringSize = CGSize(width: Double(lettering.width) / 8, height: Double(lettering.height) / 8)

    // MARK: Files

    struct File {
        var name: String
        var size: CGSize
        var image: NSImage
    }

    /// Drawn here, borrowed from no one.
    static let files: [File] = [
        file("Harbor.heic", CGSize(width: 62, height: 48), Photo()),
        file("Contract.pdf", CGSize(width: 43, height: 56), Page()),
        file("Final mix.wav", CGSize(width: 56, height: 56), Sound()),
    ]

    /// Holds a file's place in the tray until it lands.
    static let blank = NSImage(size: CGSize(width: 62, height: 56), flipped: false) { _ in true }

    private static func file(_ name: String, _ size: CGSize, _ view: some View) -> File {
        let renderer = ImageRenderer(content: view.frame(width: size.width, height: size.height))
        renderer.scale = 16
        renderer.allowedDynamicRange = .standard
        return File(name: name, size: size, image: renderer.cgImage.map { NSImage(cgImage: $0, size: size) } ?? blank)
    }

    private struct Photo: View {
        var body: some View {
            ZStack {
                LinearGradient(colors: [Color(red: 0.42, green: 0.62, blue: 0.95), Color(red: 0.99, green: 0.80, blue: 0.74)], startPoint: .top, endPoint: .bottom)
                Circle().fill(Color(red: 1, green: 0.95, blue: 0.84)).frame(width: 11).offset(x: 11, y: -5)
                Ellipse().fill(Color(red: 0.37, green: 0.38, blue: 0.62)).frame(width: 56, height: 22).offset(x: -18, y: 11)
                Rectangle()
                    .fill(LinearGradient(colors: [Color(red: 0.24, green: 0.40, blue: 0.68), Color(red: 0.10, green: 0.18, blue: 0.40)], startPoint: .top, endPoint: .bottom))
                    .frame(height: 17)
                    .frame(maxHeight: .infinity, alignment: .bottom)
                VStack(spacing: 1.8) {
                    ForEach(0..<3) { Capsule().fill(.white.opacity(0.62 - Double($0) * 0.16)).frame(width: 13 - CGFloat($0) * 3, height: 0.9) }
                }
                .offset(x: 11, y: 14)
            }
        }
    }

    private struct Page: View {
        var body: some View {
            ZStack(alignment: .topLeading) {
                Color(white: 0.985)
                VStack(alignment: .leading, spacing: 2.6) {
                    Capsule().fill(Color(white: 0.16)).frame(width: 19, height: 2.8).padding(.bottom, 2)
                    ForEach(0..<8) { line in
                        Capsule().fill(Color(white: 0.76)).frame(width: [31, 28, 30, 18, 31, 27, 30, 12][line], height: 1.4)
                    }
                    Spacer(minLength: 0)
                }
                .padding(6)
                Path { path in
                    path.move(to: CGPoint(x: 23, y: 49))
                    path.addCurve(to: CGPoint(x: 37, y: 47), control1: CGPoint(x: 27, y: 39), control2: CGPoint(x: 29, y: 57))
                }
                .stroke(Ink.blue, style: StrokeStyle(lineWidth: 1.1, lineCap: .round))
            }
        }
    }

    private struct Sound: View {
        var body: some View {
            ZStack {
                LinearGradient(colors: [Color(red: 0.55, green: 0.46, blue: 0.98), Color(red: 0.93, green: 0.45, blue: 0.70)], startPoint: .topLeading, endPoint: .bottomTrailing)
                WaveformBars(levels: [0.30, 0.55, 0.95, 0.70, 0.42, 0.80, 0.58, 0.28], palette: ArtworkPalette(primary: .white, secondary: .white), barWidth: 2.6, spacing: 2.3, height: 27)
            }
        }
    }
}
