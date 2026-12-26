import SwiftUI

@Observable
final class PowerStore {
    var hasBattery = true
    var percent = 100
    var isCharging = false
    var isPluggedIn = false
    var isLowPower = false
    var minutesToFull: Int?
    var minutesToEmpty: Int?

    var tint: Color {
        if isPluggedIn { return Ink.green }
        if isLowPower { return Ink.yellow }
        return percent <= 20 ? Ink.red : .white
    }
}

@Observable
final class AudioStore {
    var volume = 0.5
    var isMuted = false
    var outputName = ""
    var outputSymbol = "laptopcomputer"
    var isInputMuted = false
    var isMicrophoneInUse = false
    var isCameraInUse = false

    @ObservationIgnored var onToggleInput: () -> Void = {}

    static func symbol(level: Double, muted: Bool) -> String {
        muted || level <= 0.001 ? "speaker.slash.fill" : "speaker.wave.3.fill"
    }
}

@Observable
final class StatsStore {
    var cpu = 0.0
    var memory = 0.0
    var disk = 0.0
    var download = 0.0
    var upload = 0.0

    @ObservationIgnored var onVisibility: (Bool) -> Void = { _ in }

    static func rate(_ bytes: Double) -> String {
        switch bytes {
        case ..<1_000: "0 KB/s"
        case ..<1_000_000: String(format: "%.0f KB/s", bytes / 1_000)
        default: (bytes / 1_000_000).formatted(.number.precision(.fractionLength(1))) + " MB/s"
        }
    }
}

@Observable
final class ControlsStore {
    var isAwake = false
    var isDark = true

    @ObservationIgnored var onAwake: () -> Void = {}
    @ObservationIgnored var onAppearance: () -> Void = {}
    @ObservationIgnored var onPickColor: () -> Void = {}
    @ObservationIgnored var onScreenshot: () -> Void = {}
    @ObservationIgnored var onLock: () -> Void = {}
    @ObservationIgnored var onSettings: () -> Void = {}
}

@Observable
final class RecorderStore {
    private(set) var startDate: Date?
    /// The latest microphone levels, from 0 to 1, most recent last.
    private(set) var levels = [CGFloat](repeating: 0, count: 28)
    private(set) var seconds = 0
    var isDenied = false

    @ObservationIgnored var onToggle: () -> Void = {}

    var isRecording: Bool { startDate != nil }

    func begin() {
        levels = levels.map { _ in 0 }
        seconds = 0
        startDate = .now
    }

    func push(_ level: CGFloat) {
        levels.removeFirst()
        levels.append(level)
        if let startDate { seconds = Int(Date.now.timeIntervalSince(startDate)) }
    }

    func end() { startDate = nil }

    func freeze(seconds: Int, levels: [CGFloat]) {
        startDate = .now.addingTimeInterval(TimeInterval(-seconds))
        self.seconds = seconds
        self.levels = levels
    }
}
