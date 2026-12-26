import SwiftUI

/// The real island, in miniature, playing its parts on a mother-of-pearl stage.
struct DemoStage: View {
    @State private var demo = DemoContent.state(
        geometry: NotchGeometry(style: .floating, notch: CGSize(width: 122, height: 36), topInset: 0, screenFrame: .zero))
    @State private var isVisible = false
    var scale: CGFloat = 0.86

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 20, paused: !isVisible)) { context in
            PearlBackground(time: context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 10_000))
        }
        // As an overlay: the island can be wider than the space without stretching it.
        .overlay(alignment: .top) {
            IslandView()
                .environment(demo)
                .frame(width: 660, height: 250)
                .scaleEffect(scale, anchor: .top)
                .offset(y: 26)
        }
        .clipped()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .background(WindowVisibility(isVisible: $isVisible))
        .task(id: isVisible) { if isVisible { try? await perform() } }
    }

    /// Goes on as long as someone is watching; then the island goes back to rest.
    private func perform() async throws {
        let island = demo.island
        func wait(_ seconds: Double) async throws { try await Task.sleep(for: .seconds(seconds)) }
        func refresh() { island.setLive(demo.liveActivities) }

        defer {
            island.close()
            demo.timer.cancel()
            demo.music.isResting = true
            refresh()
        }

        DemoContent.agenda(on: demo)
        while true {
            try await wait(1.0)
            DemoContent.play(on: demo)
            refresh()
            try await wait(2.0)
            demo.timer.start(minutes: 15)
            refresh()
            try await wait(2.6)
            island.open(.home)
            try await wait(3.4)
            island.show(.timer)
            try await wait(2.6)
            island.close()
            try await wait(1.6)
            demo.timer.cancel()
            refresh()
            try await wait(1.0)
            island.present(.charging(percent: 82, full: false))
            try await wait(3.4)
            island.present(.device(name: "AirPods Pro", symbol: "airpodspro", battery: 86))
            try await wait(4.2)
            demo.music.isResting = true
            refresh()
        }
    }
}
