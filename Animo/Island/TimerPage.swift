import SwiftUI

struct TimerPage: View {
    @Environment(AppState.self) private var app

    var body: some View {
        ZStack {
            if app.timer.isActive {
                RunningTimer().transition(.emerge(from: .center, scale: 0.92, blur: 8))
            } else {
                TimerSetup().transition(.emerge(from: .center, scale: 0.92, blur: 8))
            }
        }
        .padding(.horizontal, 24)
        .frame(maxHeight: .infinity)
        .animation(Motion.content, value: app.timer.isActive)
    }
}

/// Pick the minutes on the dial, then go.
struct TimerSetup: View {
    @Environment(AppState.self) private var app
    private let presets = [5, 10, 25, 45]

    var body: some View {
        @Bindable var timer = app.timer
        VStack(spacing: 13) {
            MinuteDial(value: $timer.selection) { app.island.onHaptic(.tick) }
                .frame(height: 42)
            HStack(spacing: 8) {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text("\(Int(timer.selection.rounded()))")
                        .font(.system(size: 40, weight: .light))
                        .monospacedDigit()
                        .contentTransition(.numericText(value: timer.selection))
                    Text("min").font(.system(size: 14, weight: .medium)).foregroundStyle(Ink.secondary)
                }
                .foregroundStyle(Ink.orange)
                .frame(width: 104, alignment: .leading)

                Spacer(minLength: 0)
                ForEach(presets, id: \.self) { minutes in
                    let isSelected = Int(timer.selection.rounded()) == minutes
                    Button {
                        withAnimation(.spring(duration: 0.5, bounce: 0.2)) { timer.selection = Double(minutes) }
                        app.island.onHaptic(.tick)
                    } label: {
                        Text("\(minutes)")
                            .font(.system(size: 13, weight: .semibold))
                            .monospacedDigit()
                            .foregroundStyle(isSelected ? Ink.orange : .white)
                            .frame(width: 36, height: 36)
                            .background(Circle().fill(isSelected ? Ink.orange.opacity(0.22) : Ink.fill))
                            .contentShape(Circle())
                    }
                    .buttonStyle(PressStyle(scale: 0.9))
                    .accessibilityLabel("\(minutes) minutes")
                }
                DiscButton(symbol: "play.fill", tint: .black, background: Ink.orange, diameter: 46, help: "Start") {
                    timer.start(minutes: timer.selection.rounded())
                }
                .padding(.leading, 6)
            }
        }
    }
}

/// The running timer, laid out as on iPhone.
struct RunningTimer: View {
    @Environment(AppState.self) private var app
    @Environment(\.staticTime) private var staticTime

    var body: some View {
        let timer = app.timer
        VStack(spacing: 14) {
            HStack(spacing: 10) {
                DiscButton(
                    symbol: timer.isPaused ? "play.fill" : "pause.fill", tint: Ink.orange, background: Ink.orange.opacity(0.26),
                    diameter: 48, help: timer.isPaused ? "Resume" : "Pause"
                ) { timer.toggle() }
                DiscButton(symbol: "xmark", tint: .white, background: Ink.fill, diameter: 48, help: "Cancel") { timer.cancel() }

                Spacer(minLength: 0)

                VStack(alignment: .trailing, spacing: -3) {
                    Text(caption).font(.system(size: 12.5, weight: .medium)).foregroundStyle(Ink.orange.opacity(0.85))
                    TimerDigits(seconds: timer.secondsLeft, rolls: true)
                        .font(.system(size: 50, weight: .light))
                        .foregroundStyle(Ink.orange)
                        .opacity(timer.isPaused ? 0.55 : 1)
                }
            }
            HStack(spacing: 10) {
                Capsule()
                    .fill(Ink.orange.opacity(0.24))
                    .overlay(alignment: .leading) {
                        GeometryReader { proxy in
                            Steady(speed: timer.speed(over: proxy.size.width)) { date in
                                Capsule().fill(Ink.orange).frame(width: max(5, proxy.size.width * timer.fraction(at: date)))
                            }
                        }
                    }
                    .frame(height: 5)
                Button("+1 min") { timer.addMinute() }
                    .buttonStyle(PressStyle(scale: 0.93))
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(Ink.secondary)
                    .disabled(timer.isPaused)
            }
        }
    }

    private var caption: String {
        if app.timer.isPaused { return "Paused" }
        let end = (staticTime == nil ? .now : app.today.now).addingTimeInterval(TimeInterval(app.timer.secondsLeft))
        return "Ends at " + end.formatted(.dateTime.hour().minute())
    }
}
