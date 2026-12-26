import AppKit
import SwiftUI

/// Draws every state of the island on a few boards, without opening a window.
/// Usage: snapshots <folder>
@main
enum Snapshots {
    static func main() {
        _ = NSApplication.shared
        let folder = URL(fileURLWithPath: CommandLine.arguments.dropFirst().first ?? ".")
        save(Board(scenes: compactScenes(), columns: 2, cell: CGSize(width: 470, height: 70)), to: folder.appending(path: "01-compact.png"))
        save(Board(scenes: expandedScenes(), columns: 2, cell: CGSize(width: 470, height: 140)), to: folder.appending(path: "02-alerts.png"))
        save(Board(scenes: pageScenes(), columns: 2, cell: CGSize(width: 680, height: 236)), to: folder.appending(path: "03-pages.png"))
        save(Board(scenes: floatingScenes(), columns: 2, cell: CGSize(width: 680, height: 236)), to: folder.appending(path: "04-no-notch.png"))
    }

    struct Scene: Identifiable {
        let id = UUID()
        var label: String
        var app: AppState
    }

    static func save(_ view: some View, to url: URL) {
        let renderer = ImageRenderer(content: view)
        var image: CGImage?
        // Drawn straight into sRGB: app icons can carry HDR content and would turn the whole board into PQ.
        renderer.render(rasterizationScale: 2) { size, draw in
            guard let context = CGContext(
                data: nil, width: Int(size.width * 2), height: Int(size.height * 2), bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            else { return }
            context.scaleBy(x: 2, y: 2)
            draw(context)
            image = context.makeImage()
        }
        guard let image else { return print("empty: \(url.lastPathComponent)") }
        try? NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])?.write(to: url)
        print(url.lastPathComponent, image.width, image.height)
    }

    struct Board: View {
        var scenes: [Scene]
        var columns: Int
        var cell: CGSize

        var body: some View {
            let rows = stride(from: 0, to: scenes.count, by: columns).map { Array(scenes[$0..<min($0 + columns, scenes.count)]) }
            VStack(spacing: 14) {
                ForEach(rows.indices, id: \.self) { row in
                    HStack(spacing: 14) {
                        ForEach(rows[row]) { scene in
                            ZStack(alignment: .top) {
                                LinearGradient(colors: [Color(red: 0.42, green: 0.55, blue: 0.78), Color(red: 0.80, green: 0.70, blue: 0.78)], startPoint: .topLeading, endPoint: .bottomTrailing)
                                Rectangle().fill(.black.opacity(0.10)).frame(height: scene.app.island.geometry.style == .notch ? 32 : 38)
                                IslandView().environment(scene.app).environment(\.staticTime, 1.37)
                                Text(scene.label).font(.system(size: 9, weight: .medium)).foregroundStyle(.white.opacity(0.8))
                                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading).padding(6)
                            }
                            .frame(width: cell.width, height: cell.height)
                            .clipped()
                        }
                    }
                }
            }
            .padding(14)
            .background(Color(white: 0.2))
        }
    }

    // MARK: Sample data

    static func cover(_ colors: [Color]) -> NSImage {
        let art = ZStack {
            MeshGradient(width: 2, height: 2, points: [[0, 0], [1, 0], [0, 1], [1, 1]], colors: colors)
            Circle().fill(.white.opacity(0.85)).frame(width: 90, height: 90).offset(x: 30, y: -34).blur(radius: 2)
            Rectangle().fill(.black.opacity(0.35)).frame(height: 70).offset(y: 85)
        }
        .frame(width: 240, height: 240)
        let renderer = ImageRenderer(content: art)
        renderer.scale = 2
        return NSImage(cgImage: renderer.cgImage!, size: NSSize(width: 240, height: 240))
    }

    static let art = cover([Color(red: 1, green: 0.45, blue: 0.35), Color(red: 1, green: 0.72, blue: 0.40), Color(red: 0.55, green: 0.2, blue: 0.75), Color(red: 0.2, green: 0.25, blue: 0.7)])

    static func make(floating: Bool = false, _ configure: (AppState) -> Void) -> AppState {
        let defaults = UserDefaults(suiteName: "app.animo.snapshots")!
        defaults.removePersistentDomain(forName: "app.animo.snapshots")
        let app = AppState(prefs: Preferences(defaults: defaults))
        app.island.geometry = floating ? .floatingPreview : .preview
        app.power.percent = 82
        app.audio.outputSymbol = "airpodspro"
        app.stats.cpu = 0.23; app.stats.memory = 0.58; app.stats.disk = 0.41; app.stats.download = 4_200_000; app.stats.upload = 320_000
        configure(app)
        app.island.setLive(app.liveActivities)
        return app
    }

    static func play(_ app: AppState, playing: Bool = true) {
        app.music.update(track: .init(title: "The Last Ferry", artist: "Slow Harbor", duration: 224), isPlaying: playing, elapsed: 82, timestamp: .now, rate: 1)
        app.music.isResting = false
        app.music.artwork = art
        if let cg = art.cgImage(forProposedRect: nil, context: nil, hints: nil) { app.music.palette = ArtworkPalette(image: cg) }
        app.music.appName = "Music"
        app.music.appIcon = .finderIcon(for: "/System/Applications/Music.app")
    }

    static func agenda(_ app: AppState) {
        app.today.access = .granted
        let base = Date.now
        app.today.now = base
        app.today.events = [
            .init(id: "1", title: "Mix review", start: base.addingTimeInterval(3600), end: base.addingTimeInterval(7200), color: Ink.blue, joinURL: URL(string: "https://example.com")),
            .init(id: "2", title: "Dinner at Julia’s", start: base.addingTimeInterval(14400), end: base.addingTimeInterval(21600), color: Ink.orange),
        ]
        app.weather.city = "Lisbon"
        app.weather.report = .init(temperature: 16, code: 1, isDay: true)
    }

    static func compactScenes() -> [Scene] {
        [
            Scene(label: "rest", app: make { _ in }),
            Scene(label: "launch", app: make { $0.island.present(.hello) }),
            Scene(label: "rest + pointer", app: make { $0.island.setHovering(true) }),
            Scene(label: "music", app: make { play($0) }),
            Scene(label: "music + pointer", app: make { play($0); $0.island.setHovering(true) }),
            Scene(label: "timer", app: make { $0.timer.freeze(total: 900, left: 522) }),
            Scene(label: "music + timer", app: make { play($0); $0.timer.freeze(total: 900, left: 522) }),
            Scene(label: "voice memo", app: make { $0.recorder.freeze(seconds: 47, levels: WaveformBars.pulse(count: 28, at: 2.2)) }),
            Scene(label: "memo + music", app: make { play($0); $0.recorder.freeze(seconds: 47, levels: WaveformBars.pulse(count: 28, at: 2.2)) }),
            Scene(label: "charging", app: make { $0.island.present(.charging(percent: 82, full: false)) }),
            Scene(label: "unplugged", app: make { $0.island.present(.unplugged(percent: 64)) }),
            Scene(label: "volume", app: make { $0.island.present(.volume(level: 0.62, muted: false)) }),
            Scene(label: "brightness", app: make { $0.island.present(.brightness(level: 0.45)) }),
            Scene(label: "unlocked", app: make { $0.island.present(.unlocked) }),
            Scene(label: "microphone", app: make { $0.island.present(.microphone(muted: true)) }),
            Scene(label: "color", app: make { $0.island.present(.color(hex: "#FF7A59", red: 1, green: 0.48, blue: 0.35)) }),
            Scene(label: "keep awake", app: make { $0.island.present(.awake(true)) }),
            Scene(label: "memo saved", app: make { $0.island.present(.memoSaved(seconds: 47)) }),
            Scene(label: "upcoming event", app: make {
                $0.today.events = [.init(id: "x", title: "Call", start: .now.addingTimeInterval(540), end: .now.addingTimeInterval(3000), color: Ink.blue)]
            }),
        ]
    }

    static func expandedScenes() -> [Scene] {
        [
            Scene(label: "headphones", app: make { $0.island.present(.device(name: "AirPods Pro", symbol: "airpodspro", battery: 86)) }),
            Scene(label: "low battery", app: make { $0.island.present(.lowBattery(percent: 20)) }),
            Scene(label: "timer done", app: make { $0.island.present(.timerDone(minutes: 15)) }),
            Scene(label: "event", app: make {
                $0.today.events = [.init(id: "x", title: "Mix review", start: .now.addingTimeInterval(540), end: .now.addingTimeInterval(3000), color: Ink.blue, joinURL: URL(string: "https://example.com"))]
                $0.island.present(.eventSoon(title: "Mix review", minutes: 9))
            }),
            Scene(label: "drag and drop", app: make { $0.shelf.isTargeted = true; $0.island.setDropTarget(true) }),
        ]
    }

    static func pageScenes(floating: Bool = false) -> [Scene] {
        let desktop = ["/System/Applications/Music.app", "/System/Applications/Notes.app", "/System/Applications/Calendar.app", "/System/Applications/Photos.app"]
        return [
            Scene(label: "today", app: make(floating: floating) { play($0); agenda($0); $0.island.open(.home) }),
            Scene(label: "today, empty", app: make(floating: floating) { $0.island.open(.home) }),
            Scene(label: "timer, choosing", app: make(floating: floating) { $0.timer.selection = 25; $0.island.open(.timer) }),
            Scene(label: "timer, running", app: make(floating: floating) { $0.timer.freeze(total: 900, left: 522); $0.island.open(.timer) }),
            Scene(label: "tray", app: make(floating: floating) { $0.shelf.restore(desktop.map { .init(url: URL(fileURLWithPath: $0)) }); $0.island.open(.tray) }),
            Scene(label: "tray, empty", app: make(floating: floating) { $0.island.open(.tray) }),
            Scene(label: "controls", app: make(floating: floating) { $0.controls.isAwake = true; $0.island.open(.controls) }),
            Scene(label: "today, paused", app: make(floating: floating) { play($0, playing: false); agenda($0); $0.weather.report = nil; $0.island.open(.home) }),
        ]
    }

    static func floatingScenes() -> [Scene] {
        [
            Scene(label: "pill", app: make(floating: true) { _ in }),
            Scene(label: "music + timer", app: make(floating: true) { play($0); $0.timer.freeze(total: 900, left: 522) }),
            Scene(label: "charging", app: make(floating: true) { $0.island.present(.charging(percent: 82, full: false)) }),
            Scene(label: "headphones", app: make(floating: true) { $0.island.present(.device(name: "AirPods Pro", symbol: "airpodspro", battery: 86)) }),
            Scene(label: "today", app: make(floating: true) { play($0); agenda($0); $0.island.open(.home) }),
            Scene(label: "timer", app: make(floating: true) { $0.timer.freeze(total: 900, left: 522); $0.island.open(.timer) }),
        ]
    }
}
