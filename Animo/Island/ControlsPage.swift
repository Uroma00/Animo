import SwiftUI

struct ControlsPage: View {
    @Environment(AppState.self) private var app

    var body: some View {
        let controls = app.controls
        VStack(spacing: 14) {
            HStack(alignment: .top, spacing: 0) {
                ControlTile(symbol: "cup.and.heat.waves.fill", title: "Keep Awake", tint: Ink.orange, isOn: controls.isAwake) { controls.onAwake() }
                ControlTile(symbol: app.audio.isInputMuted ? "mic.slash.fill" : "mic.fill", title: "Microphone", tint: Ink.red, isOn: app.audio.isInputMuted) {
                    app.audio.onToggleInput()
                }
                ControlTile(symbol: "circle.lefthalf.filled", title: "Appearance", tint: Ink.indigo, isOn: controls.isDark) { controls.onAppearance() }
                ControlTile(symbol: app.recorder.isRecording ? "stop.fill" : "waveform", title: "Memo", tint: Ink.red, isOn: app.recorder.isRecording) {
                    app.recorder.onToggle()
                }
                ControlTile(symbol: "web.camera.fill", title: "Mirror", tint: Ink.green, isOn: false) { app.island.show(.mirror) }
                ControlTile(symbol: "eyedropper.halffull", title: "Color", tint: Ink.pink, isOn: false) { controls.onPickColor() }
                ControlTile(symbol: "camera.viewfinder", title: "Screenshot", tint: Ink.blue, isOn: false) { controls.onScreenshot() }
                ControlTile(symbol: "lock.fill", title: "Lock", tint: Ink.blue, isOn: false) { controls.onLock() }
            }
            Rectangle().fill(Ink.hairline).frame(height: 1).padding(.horizontal, 6)
            HStack(spacing: 0) {
                StatGauge(symbol: "cpu", title: "CPU", value: percent(app.stats.cpu), level: app.stats.cpu, tint: Ink.cyan)
                StatGauge(symbol: "memorychip", title: "Memory", value: percent(app.stats.memory), level: app.stats.memory, tint: Ink.green)
                StatGauge(symbol: "internaldrive", title: "Disk", value: percent(app.stats.disk), level: app.stats.disk, tint: Ink.yellow)
                NetworkReadout(download: app.stats.download, upload: app.stats.upload)
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 11)
        .onAppear { app.stats.onVisibility(true) }
        .onDisappear { app.stats.onVisibility(false) }
    }

    private func percent(_ value: Double) -> String { "\(Int((value * 100).rounded()))%" }
}

/// A round Control Center button: white when it's on.
struct ControlTile: View {
    var symbol: String
    var title: String
    var tint: Color
    var isOn: Bool
    var action: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Image(systemName: symbol)
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(isOn ? tint : .white)
                    .contentTransition(.symbolEffect(.replace.downUp))
                    .frame(width: 46, height: 46)
                    .background(Circle().fill(isOn ? Color.white : Color.white.opacity(isHovering ? 0.20 : 0.13)))
                Text(title)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(isHovering ? .white : Ink.secondary)
                    .lineLimit(1)
                    .fixedSize()
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle(scale: 0.92))
        .onHover { isHovering = $0 }
        .animation(Motion.quick, value: isHovering)
        .animation(Motion.quick, value: isOn)
        .accessibilityLabel(title)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

struct StatGauge: View {
    var symbol: String
    var title: String
    var value: String
    var level: Double
    var tint: Color

    var body: some View {
        HStack(spacing: 9) {
            RingGauge(progress: level, tint: tint, lineWidth: 3.2) {
                Image(systemName: symbol).font(.system(size: 10.5, weight: .semibold)).foregroundStyle(.white.opacity(0.85))
            }
            .frame(width: 32, height: 32)
            .paced(.smooth(duration: 0.5), by: level)
            VStack(alignment: .leading, spacing: 0) {
                Text(title).font(.system(size: 10.5, weight: .medium)).foregroundStyle(Ink.secondary)
                Text(value)
                    .font(.system(size: 13, weight: .semibold))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .paced(Motion.quick, by: value)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.leading, 8)
        .accessibilityElement(children: .combine)
    }
}

struct NetworkReadout: View {
    var download: Double
    var upload: Double

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            line("arrow.down", download)
            line("arrow.up", upload)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.leading, 8)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Network")
    }

    private func line(_ symbol: String, _ value: Double) -> some View {
        HStack(spacing: 5) {
            Image(systemName: symbol).font(.system(size: 9, weight: .bold)).foregroundStyle(Ink.secondary)
            Text(StatsStore.rate(value))
                .font(.system(size: 12, weight: .semibold))
                .monospacedDigit()
                .contentTransition(.numericText())
                .paced(Motion.quick, by: value)
        }
        .lineLimit(1)
        .fixedSize()
    }
}
