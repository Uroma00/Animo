import SwiftUI

/// Invented content for the welcome window, the previews and the film.
enum DemoContent {
    static let track = MusicStore.Track(title: "The Last Ferry", artist: "Slow Harbor", duration: 224)

    static let artwork: NSImage = {
        let renderer = ImageRenderer(content: DemoCover().frame(width: 300, height: 300))
        renderer.scale = 2
        guard let image = renderer.cgImage else { return NSImage(size: NSSize(width: 300, height: 300)) }
        return NSImage(cgImage: image, size: NSSize(width: 300, height: 300))
    }()

    static let palette: ArtworkPalette = {
        artwork.cgImage(forProposedRect: nil, context: nil, hints: nil).map { ArtworkPalette(image: $0) } ?? .neutral
    }()

    static func state(geometry: NotchGeometry) -> AppState {
        let defaults = UserDefaults(suiteName: "app.animo.demo") ?? .standard
        let app = AppState(prefs: Preferences(defaults: defaults))
        app.island.geometry = geometry
        app.power.percent = 82
        app.audio.outputSymbol = "airpodspro"
        app.audio.outputName = "AirPods Pro"
        return app
    }

    static func play(on app: AppState, elapsed: Double = 82, isPlaying: Bool = true) {
        app.music.artwork = artwork
        app.music.palette = palette
        app.music.appName = "Music"
        app.music.update(track: track, isPlaying: isPlaying, elapsed: elapsed, timestamp: .now, rate: 1)
        app.music.isResting = false
    }

    static func agenda(on app: AppState) {
        let calendar = Calendar.current, today = calendar.startOfDay(for: .now)
        func at(_ hour: Int, _ minute: Int) -> Date { calendar.date(bySettingHour: hour, minute: minute, second: 0, of: today) ?? .now }
        app.today.access = .granted
        app.today.now = at(9, 41)
        app.today.events = [
            .init(id: "1", title: "Mix review", start: at(10, 30), end: at(11, 30), color: Ink.blue, joinURL: URL(string: "https://example.com")),
            .init(id: "2", title: "Dinner at Julia’s", start: at(18, 30), end: at(20, 0), color: Ink.orange),
        ]
        app.weather.city = "Lisbon"
        app.weather.report = .init(temperature: 16, code: 1, isDay: true)
    }
}

/// Original cover art: the sun touching the water.
struct DemoCover: View {
    var body: some View {
        GeometryReader { proxy in
            let side = proxy.size.width
            ZStack {
                LinearGradient(
                    colors: [Color(red: 0.98, green: 0.52, blue: 0.42), Color(red: 0.99, green: 0.72, blue: 0.50), Color(red: 0.93, green: 0.45, blue: 0.62)],
                    startPoint: .top, endPoint: .bottom)
                Circle()
                    .fill(LinearGradient(colors: [Color(red: 1, green: 0.96, blue: 0.86), Color(red: 1, green: 0.84, blue: 0.62)], startPoint: .top, endPoint: .bottom))
                    .frame(width: side * 0.46)
                    .offset(y: -side * 0.03)
                Rectangle()
                    .fill(LinearGradient(colors: [Color(red: 0.46, green: 0.22, blue: 0.56), Color(red: 0.17, green: 0.12, blue: 0.36)], startPoint: .top, endPoint: .bottom))
                    .frame(height: side * 0.42)
                    .frame(maxHeight: .infinity, alignment: .bottom)
                VStack(spacing: side * 0.045) {
                    ForEach(0..<4) { index in
                        Capsule()
                            .fill(Color(red: 1, green: 0.80, blue: 0.62).opacity(0.92 - Double(index) * 0.18))
                            .frame(width: side * (0.40 - CGFloat(index) * 0.085), height: side * 0.022)
                    }
                }
                .offset(y: side * 0.24)
            }
        }
    }
}
