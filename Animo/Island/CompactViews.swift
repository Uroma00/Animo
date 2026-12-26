import SwiftUI

/// Two spaces beside the notch: the subject on the left, the figure on the right.
struct SideRow<Leading: View, Trailing: View>: View {
    @Environment(AppState.self) private var app
    var side: CGFloat
    var inset: CGFloat = 11
    @ViewBuilder var leading: Leading
    @ViewBuilder var trailing: Trailing

    var body: some View {
        let geometry = app.island.geometry
        let swell: CGFloat = app.island.isHovering ? 1 : 0
        let width = side * geometry.unit + 7 * swell
        HStack(spacing: 0) {
            leading
                .frame(width: width - inset, alignment: .leading)
                .padding(.leading, inset)
            Color.clear.frame(width: geometry.notch.width)
            trailing
                .frame(width: width - inset, alignment: .trailing)
                .padding(.trailing, inset)
        }
        .font(.system(size: 13 * geometry.unit, weight: .semibold))
        .lineLimit(1)
        .frame(height: geometry.row + 5 * swell)
        .fixedSize(horizontal: true, vertical: false)
        .modifier(GrowsWithIsland(width: geometry.notch.width + 2 * side * geometry.unit, anchor: .center))
    }
}

/// The row beside the notch for a live activity.
struct CompactRow: View {
    @Environment(AppState.self) private var app
    var activity: LiveActivity

    var body: some View {
        switch activity {
        case .music:
            // Cover and waveform come from `HeroLayer`.
            Color.clear.frame(height: app.island.geometry.row)

        case .timer:
            SideRow(side: activity.side) {
                TimerRing(size: 19)
            } trailing: {
                TimerDigits(seconds: app.timer.secondsLeft)
                    .foregroundStyle(Ink.orange)
                    .opacity(app.timer.isPaused ? 0.55 : 1)
            }

        case .recording:
            SideRow(side: activity.side) {
                WaveformBars(
                    levels: Array(app.recorder.levels.suffix(8)),
                    palette: ArtworkPalette(primary: Ink.red, secondary: Ink.red),
                    barWidth: 2.2, spacing: 1.9, height: 16)
                .paced(.linear(duration: 0.08), by: app.recorder.levels)
            } trailing: {
                TimerDigits(seconds: app.recorder.seconds).foregroundStyle(Ink.red)
            }

        case .event:
            let event = app.today.imminent
            SideRow(side: activity.side) {
                Image(systemName: "calendar")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(event?.color ?? Ink.red)
            } trailing: {
                Text("\(event.map { app.today.minutes(until: $0) } ?? 0) min")
                    .monospacedDigit()
                    .contentTransition(.numericText(countsDown: true))
                    .foregroundStyle(event?.color ?? Ink.red)
            }
        }
    }
}

/// Countdown digits.
struct TimerDigits: View {
    var seconds: Int
    /// Digits roll only where you're looking at them: in the compact row they snap, as on iPhone.
    var rolls = false

    var body: some View {
        let digits = Text(TimerStore.clock(seconds)).monospacedDigit()
        if rolls {
            // Rolling blurs every digit: on the GPU it costs a fraction.
            digits.contentTransition(.numericText(countsDown: true)).padding(4).drawingGroup().padding(-4)
        } else {
            digits.contentTransition(.identity)
        }
    }
}

/// An orange ring with a hand, as in the Clock app.
struct TimerRing: View {
    @Environment(AppState.self) private var app
    var size: CGFloat
    var lineWidth: CGFloat = 2.4

    var body: some View {
        ZStack {
            Steady(speed: app.timer.speed(over: .pi * size)) { date in
                RingGauge(progress: app.timer.fraction(at: date), tint: Ink.orange, lineWidth: lineWidth)
            }
            Image(systemName: app.timer.isPaused ? "pause.fill" : "timer")
                .font(.system(size: size * (app.timer.isPaused ? 0.40 : 0.50), weight: .bold))
                .foregroundStyle(Ink.orange)
                .contentTransition(.symbolEffect(.replace))
        }
        .frame(width: size, height: size)
    }
}

/// What the droplet holds when two activities run together.
struct BubbleContent: View {
    @Environment(AppState.self) private var app
    var activity: LiveActivity

    var body: some View {
        let unit = app.island.geometry.unit
        Group {
            switch activity {
            case .music: ArtworkTile(image: app.music.artwork, size: 18 * unit, radius: 9 * unit)
            case .timer: TimerRing(size: 19 * unit, lineWidth: 2.2)
            case .recording: Circle().fill(Ink.red).frame(width: 9 * unit, height: 9 * unit)
            case .event:
                Image(systemName: "calendar")
                    .font(.system(size: 12 * unit, weight: .bold))
                    .foregroundStyle(app.today.imminent?.color ?? Ink.red)
            }
        }
        .frame(width: 24 * unit, height: 24 * unit)
    }
}
