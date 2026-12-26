import AppKit
import SwiftUI

/// The wordmark: "animo" with a capsule for the dot of the i.
/// It's the middle letter, right where the notch is on your Mac: there's life up there.
struct Wordmark: View {
    var size: CGFloat
    /// Whether the dot is shown: the film detaches it and turns it into the island.
    var showsDot = true

    var body: some View {
        let dot = Self.dot(size: size)
        Text(Brand.wordmark)
            .font(.system(size: size, weight: .semibold))
            .tracking(Self.tracking * size)
            .fixedSize()
            .overlay(alignment: .topLeading) {
                if showsDot {
                    Capsule().frame(width: dot.width, height: dot.height).offset(x: dot.minX, y: dot.minY)
                }
            }
            .accessibilityLabel(Brand.name)
    }

    static let tracking: CGFloat = -0.022
    /// The capsule's proportions, relative to the type size.
    static let dotSize = CGSize(width: 0.345, height: 0.165)

    /// The dot, in the text's coordinates (origin at the top left).
    static func dot(size: CGFloat) -> CGRect {
        let font = NSFont.systemFont(ofSize: size, weight: .semibold)
        let line = CTLineCreateWithAttributedString(
            NSAttributedString(string: Brand.wordmark, attributes: [.font: font, .kern: tracking * size]))
        let start = CTLineGetOffsetForStringIndex(line, (Brand.wordmark as NSString).range(of: "ı").location, nil)
        var character: UniChar = 0x131, glyph: CGGlyph = 0
        CTFontGetGlyphsForCharacters(font, &character, &glyph, 1)
        let stem = CTFontGetBoundingRectsForGlyphs(font, .horizontal, &glyph, nil, 1)
        let width = dotSize.width * size, height = dotSize.height * size
        let bottom = font.ascender - font.xHeight - 0.085 * size
        return CGRect(x: start + stem.midX - width / 2, y: bottom - height, width: width, height: height)
    }
}
