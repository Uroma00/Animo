import SwiftUI

/// Today: what you're listening to and what's coming up.
struct HomePage: View {
    static let inset: CGFloat = 22
    static let top: CGFloat = 11
    static let musicWidth: CGFloat = 330

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            MusicCard().frame(width: Self.musicWidth)
            Rectangle()
                .fill(Ink.hairline)
                .frame(width: 1, height: 112)
                .padding(.top, 5)
                .padding(.horizontal, 19)
            TodayCard()
        }
        .padding(.top, Self.top)
        .padding(.horizontal, Self.inset)
    }
}

struct MusicCard: View {
    @Environment(AppState.self) private var app

    var body: some View {
        let music = app.music
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                // Room for the cover: `HeroLayer` draws it.
                Color.clear.frame(width: 54, height: 54)
                VStack(alignment: .leading, spacing: 2) {
                    MarqueeText(text: music.track?.title ?? "Not Playing", font: .system(size: 14.5, weight: .semibold))
                    MarqueeText(
                        text: music.track.map { $0.artist.isEmpty ? music.appName : $0.artist } ?? "Play something in any app",
                        font: .system(size: 13), color: Ink.secondary)
                }
                .id(music.changeCount)
                .transition(.emerge(from: .leading, scale: 0.96, blur: 6))
                Color.clear.frame(width: 26, height: 20)
            }
            .contentShape(Rectangle())
            .onTapGesture { music.onOpenApp() }
            .paced(Motion.content, by: music.changeCount)

            let duration = music.track?.duration ?? 0
            Steady(speed: music.isPlaying ? (duration > 0 ? 250 / duration : 0.25) : 0) { date in
                let elapsed = music.elapsed(at: date)
                HStack(spacing: 9) {
                    time(duration > 0 || elapsed > 0 ? elapsed : nil, alignment: .leading)
                    Scrubber(progress: duration > 0 ? elapsed / duration : 0) { music.seek(to: $0 * duration) }
                        .disabled(duration <= 0)
                    time(duration > 0 ? duration - elapsed : nil, prefix: "-", alignment: .trailing)
                }
            }
            .padding(.top, 9)

            ZStack {
                HStack(spacing: 20) {
                    TransportButton(symbol: "backward.fill", size: 18, direction: -1, help: "Previous") { music.send(.previous) }
                    TransportButton(symbol: music.isPlaying ? "pause.fill" : "play.fill", size: 25, direction: 0, help: music.isPlaying ? "Pause" : "Play") {
                        music.send(.togglePlay)
                    }
                    TransportButton(symbol: "forward.fill", size: 18, direction: 1, help: "Next") { music.send(.next) }
                }
                HStack {
                    if let icon = music.appIcon, music.track != nil {
                        Button { music.onOpenApp() } label: {
                            Image(nsImage: icon).resizable().frame(width: 22, height: 22)
                        }
                        .buttonStyle(PressStyle())
                        .help("Open \(music.appName)")
                    }
                    Spacer()
                    Image(systemName: app.audio.outputSymbol)
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(Ink.secondary)
                        .contentTransition(.symbolEffect(.replace))
                        .frame(width: 24)
                        .help("Output: \(app.audio.outputName)")
                }
            }
            .frame(height: 40)
            .padding(.top, 3)
            .opacity(music.track == nil ? 0.4 : 1)
        }
    }

    private func time(_ seconds: Double?, prefix: String = "", alignment: Alignment) -> some View {
        Text(seconds.map { prefix + TimerStore.clock(Int($0)) } ?? "--:--")
            .font(.system(size: 11, weight: .medium))
            .monospacedDigit()
            .foregroundStyle(Ink.secondary)
            .frame(width: 34, alignment: alignment)
            .fixedSize()
    }
}

/// Back and forward get a nudge in their direction, as on iPhone.
struct TransportButton: View {
    var symbol: String
    var size: CGFloat
    var direction: CGFloat
    var help: String
    var action: () -> Void

    @State private var taps = 0
    @State private var isHovering = false

    var body: some View {
        Button {
            taps += 1
            action()
        } label: {
            Image(systemName: symbol)
                .font(.system(size: size, weight: .semibold))
                .contentTransition(.symbolEffect(.replace.downUp))
                .keyframeAnimator(initialValue: CGFloat.zero, trigger: taps) { view, x in
                    view.offset(x: x)
                } keyframes: { _ in
                    SpringKeyframe(7 * direction, duration: 0.12, spring: .snappy)
                    SpringKeyframe(0, duration: 0.4, spring: .bouncy)
                }
                .frame(width: 40, height: 40)
                .background(Circle().fill(.white.opacity(isHovering ? 0.10 : 0)))
                .contentShape(Circle())
        }
        .buttonStyle(PressStyle())
        .onHover { isHovering = $0 }
        .animation(Motion.quick, value: isHovering)
        .help(help)
        .accessibilityLabel(help)
    }
}

struct TodayCard: View {
    @Environment(AppState.self) private var app

    var body: some View {
        let today = app.today
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: -2) {
                    Text(today.now.formatted(.dateTime.weekday(.wide)).uppercased())
                        .font(.system(size: 10.5, weight: .bold))
                        .foregroundStyle(Ink.red)
                    Text(today.now.formatted(.dateTime.day()))
                        .font(.system(size: 31, weight: .regular))
                        .monospacedDigit()
                }
                Spacer(minLength: 6)
                if let report = app.weather.report {
                    VStack(alignment: .trailing, spacing: 1) {
                        HStack(spacing: 5) {
                            Image(systemName: report.symbol).symbolRenderingMode(.multicolor).font(.system(size: 15))
                            Text("\(report.temperature)°").font(.system(size: 19, weight: .regular)).monospacedDigit()
                        }
                        Text(app.weather.city).font(.system(size: 11, weight: .medium)).foregroundStyle(Ink.secondary).lineLimit(1)
                    }
                    .padding(.top, 3)
                }
            }
            .frame(height: 52, alignment: .top)

            Spacer(minLength: 6)
            events
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: 122, alignment: .topLeading)
    }

    @ViewBuilder
    private var events: some View {
        let today = app.today
        let upcoming = Array(today.upcoming.prefix(2))
        if !upcoming.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(upcoming) { event in EventRow(event: event) }
            }
        } else if today.access == .granted {
            note("No events", "The rest of the day is yours")
        } else if today.access == .denied {
            note("Calendar is off", "You can turn it on in Settings")
        } else {
            Button { today.onRequestAccess() } label: {
                Label("Show my events", systemImage: "calendar")
                    .font(.system(size: 12, weight: .semibold))
                    .padding(.horizontal, 12)
                    .frame(height: 30)
                    .background(Capsule().fill(Ink.fill))
            }
            .buttonStyle(PressStyle(scale: 0.95))
            .padding(.top, 8)
        }
    }

    private func note(_ title: String, _ detail: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.system(size: 12.5, weight: .semibold))
            Text(detail).font(.system(size: 11.5)).foregroundStyle(Ink.secondary).lineLimit(2)
        }
    }
}

struct EventRow: View {
    var event: TodayStore.Event

    var body: some View {
        HStack(spacing: 7) {
            Capsule().fill(event.color).frame(width: 3.5, height: 27)
            VStack(alignment: .leading, spacing: 0.5) {
                Text(event.title).font(.system(size: 12, weight: .semibold))
                Text(when).font(.system(size: 11)).foregroundStyle(Ink.secondary).monospacedDigit()
            }
            .lineLimit(1)
            Spacer(minLength: 0)
            if let url = event.joinURL {
                GlyphButton(symbol: "video.fill", size: 10.5, box: 24, tint: Ink.green, help: "Join") { NSWorkspace.shared.open(url) }
            }
        }
    }

    private var when: String {
        if event.isAllDay { return "All day" }
        let style = Date.FormatStyle.dateTime.hour().minute()
        return "\(event.start.formatted(style)) – \(event.end.formatted(style))"
    }
}
