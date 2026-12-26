#if DEBUG
import AppKit
import SwiftUI

/// Development builds only: lets you drive the island from the terminal to check it.
final class DebugRemote {
    static let shared = DebugRemote()
    var isHotKeyRegistered: () -> Bool = { false }

    func install(app: AppState, window: IslandWindowController, openWindow: @escaping (String) -> Void) {
        DistributedNotificationCenter.default().addObserver(forName: .init("app.animo.debug"), object: nil, queue: .main) { note in
            let command = (note.object as? String ?? "").split(separator: ":", maxSplits: 1).map(String.init)
            MainActor.assumeIsolated {
                if command.first == "window" { openWindow(command.count > 1 ? command[1] : "") } else { Self.run(command, app: app, window: window) }
            }
        }
    }

    private static func run(_ command: [String], app: AppState, window: IslandWindowController) {
        let argument = command.count > 1 ? command[1] : ""
        switch command.first {
        case "open": window.toggle(page: IslandPage(rawValue: argument))
        case "close": app.island.close()
        case "timer": app.timer.start(seconds: TimeInterval(argument) ?? 60)
        case "timer-cancel": app.timer.cancel(); app.island.dismissAlert()
        case "demo": DemoContent.play(on: app)
        case "rest": app.music.isResting = true
        case "charging": app.island.present(.charging(percent: 82, full: false))
        case "device": app.island.present(.device(name: "AirPods Pro", symbol: "airpodspro", battery: 86))
        case "volume": app.island.present(.volume(level: Double(argument) ?? 0.5, muted: false))
        case "unlock": app.island.present(.unlocked)
        case "hello": app.island.present(.hello)
        case "drop": app.island.setDropTarget(argument == "1")
        case "hover": app.island.setHovering(argument == "1")
        case "quiet": app.island.setQuiet(argument == "1")
        case "shelf": app.shelf.add([URL(fileURLWithPath: argument)])
        case "shots": Task { await DebugCapture.shots(to: URL(fileURLWithPath: argument)) }
        case "film": Task { await DebugCapture.film(window.panelForDebug, seconds: 2.2, to: URL(fileURLWithPath: argument)) }
        case "click", "swipe":
            let values = argument.split(separator: ",").compactMap { Double($0) }
            guard values.count == 2 else { return }
            command[0] == "click" ? window.simulateClick(x: values[0], y: values[1]) : window.simulateSwipe(dx: values[0], dy: values[1])
        case "dropfile":
            let parts = argument.split(separator: "|").map(String.init)
            print("delivery", window.simulateDrop([URL(fileURLWithPath: parts[0])], x: parts.count > 1 ? Double(parts[1]) ?? -100 : -100))
        case "state":
            let island = app.island
            let line = "presentation=\(island.presentation) live=\(island.live) size=\(island.layout.size) geometry=\(island.geometry.notch) style=\(island.geometry.style) music=\(app.music.track != nil) playing=\(app.music.isPlaying) artwork=\(app.music.artwork != nil) palette=\(app.music.palette != .neutral) battery=\(app.power.percent) volume=\(app.audio.volume) output=\(app.audio.outputSymbol) mic=\(app.audio.isMicrophoneInUse) camera=\(app.audio.isCameraInUse) cpu=\(app.stats.cpu) mem=\(app.stats.memory) disk=\(app.stats.disk) dark=\(app.controls.isDark) quiet=\(island.isQuiet) shelf=\(app.shelf.items.count) thumbs=\(app.shelf.items.filter { $0.thumbnail != nil }.count) calendar=\(app.today.access) events=\(app.today.events.count) timer=\(app.timer.phase) sel=\(app.timer.selection) awake=\(app.controls.isAwake) clickthrough=\(window.isClickThrough) moves=\(window.moves) hotkey=\(shared.isHotKeyRegistered())\n"
            try? line.write(toFile: argument, atomically: true, encoding: .utf8)
        default: break
        }
    }
}
#endif
