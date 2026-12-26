import SwiftUI

/// Text on one line that scrolls, with faded edges, only when it doesn't fit.
struct MarqueeText: View {
    var text: String
    var font: Font
    var color: Color = .white

    @State private var textWidth: CGFloat = 0
    @State private var boxWidth: CGFloat = 0
    @State private var isMoving = false

    private let gap: CGFloat = 36
    private var overflows: Bool { textWidth > boxWidth + 1 && boxWidth > 0 }

    var body: some View {
        Text(text)
            .font(font)
            .lineLimit(1)
            .hidden()
            .frame(maxWidth: .infinity, alignment: .leading)
            .onGeometryChange(for: CGFloat.self, of: \.size.width) { boxWidth = $0 }
            .overlay(alignment: .leading) {
                HStack(spacing: gap) {
                    label.onGeometryChange(for: CGFloat.self, of: \.size.width) { textWidth = $0 }
                    if overflows { label }
                }
                .fixedSize()
                .offset(x: isMoving && overflows ? -(textWidth + gap) : 0)
                .animation(
                    isMoving && overflows
                        ? .linear(duration: Double(textWidth + gap) / 26).delay(1.6).repeatForever(autoreverses: false)
                        : nil,
                    value: isMoving && overflows
                )
            }
            .mask {
                if overflows {
                    HStack(spacing: 0) {
                        Rectangle()
                        LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing).frame(width: 18)
                    }
                } else {
                    Rectangle()
                }
            }
            .task(id: "\(text)|\(overflows)") {
                isMoving = false
                guard overflows, !Motion.reduced else { return }
                try? await Task.sleep(for: .milliseconds(60))
                isMoving = true
            }
            .accessibilityElement()
            .accessibilityLabel(text)
    }

    private var label: some View {
        Text(text).font(font).foregroundStyle(color).lineLimit(1).fixedSize()
    }
}
