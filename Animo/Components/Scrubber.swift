import SwiftUI

/// The iOS progress bar: thin at rest, full when you touch it.
struct Scrubber: View {
    var progress: Double
    var onSeek: (Double) -> Void = { _ in }

    @State private var isHovering = false
    @State private var dragged: Double?

    var body: some View {
        let isActive = isHovering || dragged != nil
        GeometryReader { proxy in
            let width = proxy.size.width
            let value = min(1, max(0, dragged ?? progress))
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.24))
                Rectangle().fill(.white.opacity(isActive ? 1 : 0.86)).frame(width: width * value)
            }
            .clipShape(Capsule())
            .frame(height: isActive ? 9 : 6)
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { dragged = min(1, max(0, $0.location.x / width)) }
                    .onEnded { _ in
                        if let dragged { onSeek(dragged) }
                        dragged = nil
                    }
            )
        }
        .frame(height: 14)
        .onHover { isHovering = $0 }
        .paced(Motion.press, by: isActive)
    }
}
