import SwiftUI

/// The pages of the open island.
nonisolated enum IslandPage: String, CaseIterable, Identifiable, Sendable {
    case home, tray, timer, controls, mirror

    var id: String { rawValue }
    static let tabs: [IslandPage] = [.home, .tray, .timer, .controls]

    var symbol: String {
        switch self {
        case .home: "house.fill"
        case .tray: "tray.full.fill"
        case .timer: "timer"
        case .controls: "switch.2"
        case .mirror: "web.camera.fill"
        }
    }

    var title: String {
        switch self {
        case .home: "Today"
        case .tray: "Tray"
        case .timer: "Timer"
        case .controls: "Controls"
        case .mirror: "Mirror"
        }
    }
}

/// Live activities: they stay visible as long as they last. The order is the priority.
nonisolated enum LiveActivity: Int, CaseIterable, Identifiable, Comparable, Sendable {
    case recording, music, timer, event

    var id: Int { rawValue }
    static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }

    var page: IslandPage {
        switch self {
        case .recording: .controls
        case .music, .event: .home
        case .timer: .timer
        }
    }

    /// Width of each side next to the notch, at a height of 32 pt.
    var side: CGFloat {
        switch self {
        case .music: 37
        case .timer: 58
        case .recording: 60
        case .event: 62
        }
    }
}

/// Momentary alerts: they appear, say one thing, and leave.
struct IslandAlert: Equatable {
    enum Kind: Equatable {
        case hello
        case charging(percent: Int, full: Bool)
        case unplugged(percent: Int)
        case lowBattery(percent: Int)
        case volume(level: Double, muted: Bool)
        case brightness(level: Double)
        case device(name: String, symbol: String, battery: Int?)
        case unlocked
        case microphone(muted: Bool)
        case awake(Bool)
        case color(hex: String, red: Double, green: Double, blue: Double)
        case timerDone(minutes: Int)
        case memoSaved(seconds: Int)
        case eventSoon(title: String, minutes: Int)
    }

    enum Form: Equatable {
        case compact(side: CGFloat)
        case expanded(CGSize)
    }

    let kind: Kind

    /// Two alerts of the same group update in place, without making a new entrance.
    var group: String {
        switch kind {
        case .hello: "hello"
        case .charging, .unplugged: "power"
        case .lowBattery: "low"
        case .volume: "volume"
        case .brightness: "brightness"
        case .device: "device"
        case .unlocked: "unlock"
        case .microphone: "microphone"
        case .awake: "awake"
        case .color: "color"
        case .timerDone: "timer"
        case .memoSaved: "memo"
        case .eventSoon: "event"
        }
    }

    /// `nil` means it stays until you close it.
    var duration: TimeInterval? {
        switch kind {
        case .volume, .brightness: 1.3
        case .hello: 2.4
        case .charging, .unplugged, .microphone, .awake, .memoSaved: 2.6
        case .unlocked: 1.5
        case .device, .color: 3.4
        case .lowBattery, .eventSoon: 6
        case .timerDone: nil
        }
    }

    var form: Form {
        switch kind {
        case .hello: .compact(side: 84)
        case .charging: .compact(side: 82)
        case .unplugged: .compact(side: 82)
        case .volume, .brightness: .compact(side: 82)
        case .unlocked: .compact(side: 38)
        case .microphone: .compact(side: 74)
        case .awake: .compact(side: 82)
        case .color: .compact(side: 78)
        case .memoSaved: .compact(side: 82)
        case .device: .expanded(CGSize(width: 372, height: 96))
        case .lowBattery: .expanded(CGSize(width: 372, height: 96))
        case .timerDone: .expanded(CGSize(width: 388, height: 104))
        case .eventSoon: .expanded(CGSize(width: 388, height: 96))
        }
    }
}
