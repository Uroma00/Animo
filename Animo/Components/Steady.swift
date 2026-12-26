import SwiftUI

/// For anything that moves with time (bars, rings): redraws only when the change can be seen,
/// a quarter of a point at a time. The eye sees continuous motion, the processor hardly notices.
struct Steady<Content: View>: View {
    /// Points travelled each second; 0 when it's still.
    var speed: Double
    @ViewBuilder var content: (Date) -> Content

    var body: some View {
        if speed > 0 {
            TimelineView(.periodic(from: .now, by: min(1, max(1 / 30, 0.25 / speed)))) { content($0.date) }
        } else {
            content(.now)
        }
    }
}
