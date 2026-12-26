import SwiftUI

struct AlertContent: View {
    @Environment(AppState.self) private var app
    var alert: IslandAlert

    var body: some View {
        switch alert.form {
        case .compact(let side): compact(side: side)
        case .expanded(let size):
            expanded
                .padding(.top, app.island.geometry.style == .floating ? 0 : app.island.geometry.row - 6)
                .frame(width: size.width, height: size.height)
                .modifier(GrowsWithIsland(width: size.width))
        }
    }

    @ViewBuilder
    private func compact(side: CGFloat) -> some View {
        switch alert.kind {
        case .hello:
            SideRow(side: side, inset: 13) {
                HelloMark()
            } trailing: {
                Text(Brand.name)
            }

        case .charging(let percent, let full):
            SideRow(side: side) {
                Text(full ? "Charged" : "Charging")
            } trailing: {
                PowerReadout(percent: percent, tint: Ink.green, isCharging: true)
            }

        case .unplugged(let percent):
            SideRow(side: side) {
                Text("Battery")
            } trailing: {
                PowerReadout(percent: percent, tint: percent <= 20 ? Ink.red : .white, isCharging: false)
            }

        case .volume(let level, let muted):
            SideRow(side: side, inset: 12) {
                Image(systemName: AudioStore.symbol(level: level, muted: muted), variableValue: muted ? 0 : level)
                    .font(.system(size: 14, weight: .semibold))
                    .contentTransition(.symbolEffect(.replace))
                    .frame(width: 24, alignment: .leading)
            } trailing: {
                LevelBar(level: muted ? 0 : level, width: 56)
            }

        case .brightness(let level):
            SideRow(side: side, inset: 12) {
                Image(systemName: level > 0.5 ? "sun.max.fill" : "sun.min.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .contentTransition(.symbolEffect(.replace))
            } trailing: {
                LevelBar(level: level, width: 56)
            }

        case .unlocked:
            SideRow(side: side, inset: 13) {
                UnlockGlyph()
            } trailing: {
                Color.clear
            }

        case .microphone(let muted):
            SideRow(side: side) {
                Image(systemName: muted ? "mic.slash.fill" : "mic.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(muted ? Ink.red : Ink.green)
                    .contentTransition(.symbolEffect(.replace))
            } trailing: {
                Text(muted ? "Muted" : "On").foregroundStyle(muted ? Ink.red : Ink.green)
            }

        case .awake(let on):
            SideRow(side: side) {
                Image(systemName: on ? "cup.and.heat.waves.fill" : "moon.zzz.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(on ? Ink.orange : Ink.indigo)
            } trailing: {
                Text(on ? "Awake" : "Can sleep").foregroundStyle(on ? Ink.orange : .white)
            }

        case .color(let hex, let red, let green, let blue):
            SideRow(side: side) {
                Circle()
                    .fill(Color(.sRGB, red: red, green: green, blue: blue))
                    .overlay(Circle().strokeBorder(.white.opacity(0.35), lineWidth: 1))
                    .frame(width: 18, height: 18)
            } trailing: {
                Text(hex).font(.system(size: 12, weight: .semibold, design: .monospaced))
            }

        case .memoSaved(let seconds):
            SideRow(side: side) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Ink.green)
            } trailing: {
                Text("Memo \(TimerStore.clock(seconds))").monospacedDigit().minimumScaleFactor(0.8)
            }

        default:
            EmptyView()
        }
    }

    @ViewBuilder
    private var expanded: some View {
        switch alert.kind {
        case .device(let name, let symbol, let battery):
            AlertCard(eyebrow: "Connected", title: name) {
                SpinInGlyph(symbol: symbol)
            } trailing: {
                if let battery {
                    RingGauge(progress: Double(battery) / 100, tint: battery <= 20 ? Ink.red : Ink.green, lineWidth: 3.4) {
                        Text("\(battery)").font(.system(size: 13, weight: .semibold, design: .rounded)).monospacedDigit()
                    }
                    .frame(width: 40, height: 40)
                } else {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 26, weight: .medium))
                        .foregroundStyle(Ink.green)
                }
            }

        case .lowBattery(let percent):
            AlertCard(eyebrow: "Low battery", title: "\(percent)% remaining") {
                BatteryGlyph(level: Double(percent) / 100, tint: Ink.red, width: 38)
            } trailing: {
                Button {
                    if let url = URL(string: "x-apple.systempreferences:com.apple.Battery-Settings.extension") { NSWorkspace.shared.open(url) }
                    app.island.dismissAlert()
                } label: {
                    Text("Save power")
                        .font(.system(size: 13, weight: .semibold))
                        .padding(.horizontal, 14)
                        .frame(height: 32)
                        .background(Capsule().fill(Ink.yellow))
                        .foregroundStyle(.black)
                }
                .buttonStyle(PressStyle(scale: 0.93))
                .help("Open Battery settings")
            }

        case .timerDone(let minutes):
            AlertCard(eyebrow: "\(minutes) min timer", title: "Time’s up", tint: Ink.orange) {
                RingingGlyph()
            } trailing: {
                HStack(spacing: 10) {
                    DiscButton(symbol: "arrow.clockwise", tint: Ink.orange, background: Ink.orange.opacity(0.26), diameter: 42, help: "Repeat") {
                        app.island.dismissAlert()
                        app.timer.start(minutes: Double(minutes))
                    }
                    DiscButton(symbol: "xmark", tint: .white, background: Ink.fill, diameter: 42, help: "Dismiss") {
                        app.timer.cancel()
                        app.island.dismissAlert()
                    }
                }
            }

        case .eventSoon(let title, let minutes):
            AlertCard(eyebrow: "In \(minutes) min", title: title) {
                Image(systemName: "calendar")
                    .font(.system(size: 26, weight: .medium))
                    .foregroundStyle(app.today.imminent?.color ?? Ink.red)
            } trailing: {
                if let url = app.today.imminent?.joinURL {
                    Button {
                        NSWorkspace.shared.open(url)
                        app.island.dismissAlert()
                    } label: {
                        Text("Join")
                            .font(.system(size: 13, weight: .semibold))
                            .padding(.horizontal, 14)
                            .frame(height: 32)
                            .background(Capsule().fill(Ink.green))
                            .foregroundStyle(.black)
                    }
                    .buttonStyle(PressStyle(scale: 0.93))
                }
            }

        default:
            EmptyView()
        }
    }
}

/// The structure shared by expanded alerts: glyph, two lines, one action.
struct AlertCard<Leading: View, Trailing: View>: View {
    var eyebrow: String
    var title: String
    var tint: Color = Ink.secondary
    @ViewBuilder var leading: Leading
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(spacing: 14) {
            leading.frame(width: 42, height: 42)
            VStack(alignment: .leading, spacing: 1) {
                Text(eyebrow).font(.system(size: 12, weight: .medium)).foregroundStyle(tint)
                Text(title).font(.system(size: 16, weight: .semibold)).foregroundStyle(.white)
            }
            .lineLimit(1)
            Spacer(minLength: 8)
            trailing
        }
        .padding(.leading, 20)
        .padding(.trailing, 22)
    }
}

struct PowerReadout: View {
    var percent: Int
    var tint: Color
    var isCharging: Bool

    var body: some View {
        HStack(spacing: 5) {
            Text("\(percent)%")
                .monospacedDigit()
                .contentTransition(.numericText())
                .foregroundStyle(tint)
            BatteryGlyph(level: Double(percent) / 100, tint: tint, isCharging: isCharging, width: 23)
        }
        .fixedSize()
    }
}

/// The mark, with ripples opening under the capsule.
struct HelloMark: View {
    @Environment(\.staticTime) private var staticTime
    @State private var reflection: CGFloat = 0
    private let spring = Spring(duration: 0.9, bounce: 0.3)

    var body: some View {
        BrandMark(reflection: staticTime.map { spring.value(target: 1, time: max(0, $0 - 0.25)) } ?? reflection)
            .fill(.white)
            .frame(width: 24, height: 24 / BrandMark.aspect)
            .onAppear {
                withAnimation(.spring(spring).delay(0.25)) { reflection = 1 }
            }
    }
}

/// The padlock that opens after unlocking.
struct UnlockGlyph: View {
    @Environment(\.staticTime) private var staticTime
    @State private var isOpen = false

    var body: some View {
        Image(systemName: staticTime.map { $0 > 0.32 } ?? isOpen ? "lock.open.fill" : "lock.fill")
            .font(.system(size: 14, weight: .semibold))
            .contentTransition(.symbolEffect(.replace.downUp))
            .onAppear {
                withAnimation(.spring(duration: 0.45, bounce: 0.35).delay(0.32)) { isOpen = true }
            }
    }
}

/// The headphones turn as they enter, like when you open the case.
struct SpinInGlyph: View {
    var symbol: String
    @Environment(\.staticTime) private var staticTime
    @State private var angle = -110.0
    private let spring = Spring(duration: 1.1, bounce: 0.36)

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: 30, weight: .regular))
            .foregroundStyle(LinearGradient(colors: [.white, Color(white: 0.72)], startPoint: .top, endPoint: .bottom))
            .rotation3DEffect(.degrees(shownAngle), axis: (x: 0, y: 1, z: 0), perspective: 0.5)
            .onAppear {
                withAnimation(.spring(spring).delay(0.12)) { angle = 0 }
            }
    }

    private var shownAngle: Double {
        staticTime.map { -110 + spring.value(target: 110, time: max(0, $0 - 0.12)) } ?? angle
    }
}

struct RingingGlyph: View {
    @State private var isRinging = false

    var body: some View {
        Image(systemName: "alarm.waves.left.and.right.fill")
            .font(.system(size: 26, weight: .medium))
            .foregroundStyle(Ink.orange)
            .symbolEffect(.wiggle, options: .repeat(.continuous), isActive: isRinging)
            .onAppear { isRinging = true }
    }
}
