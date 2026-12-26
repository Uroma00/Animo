import SwiftUI

/// What the island does during a shot. It's the real one: the app's own views, measurements and springs,
/// evaluated at an exact instant instead of being animated.
final class Performance {
    static let geometry = NotchGeometry.preview

    /// A piece of content with its entrance and its exit.
    private struct Layer {
        enum Kind { case content, page(IslandPage), strip }
        var app: AppState
        var kind: Kind
        var enter: Double
        var exit = Double.infinity

        func presence(at time: Double) -> Double {
            var track = SpringTrack(0)
            track.go(to: 1, at: enter, Motion.contentSpring)
            if exit < .infinity { track.go(to: 0, at: exit, Motion.closeSpring) }
            return track.value(at: time)
        }
    }

    /// Refreshes the states before every frame: clocks, levels, lists.
    var update: (Double) -> Void = { _ in }
    /// States that light up one after the other on the Controls page.
    var steps: [(app: AppState, at: Double)] = []

    private var layers: [Layer] = []
    private var width, height, top, bottom, light, elevation, bubble: SpringTrack
    private var heroPresence = SpringTrack(0), heroHome = SpringTrack(0)
    private var heroApp: AppState?
    private var bubbleApp: AppState?

    /// `start` is how the island is when the shot begins.
    init(start: IslandLayout = Performance.state().island.layout) {
        width = SpringTrack(start.size.width)
        height = SpringTrack(start.size.height)
        top = SpringTrack(start.top)
        bottom = SpringTrack(start.bottom)
        light = SpringTrack(start.elevation >= 1 ? 1 : 0)
        elevation = SpringTrack(start.elevation)
        bubble = SpringTrack(start.bubble ? 1 : 0)
    }

    /// An app in a given situation, never connected to the system.
    static func state(_ configure: (AppState) -> Void = { _ in }) -> AppState {
        let app = DemoContent.state(geometry: geometry)
        app.audio.outputSymbol = "headphones"
        app.audio.outputName = "Studio Headphones"
        configure(app)
        app.island.setLive(app.liveActivities)
        return app
    }

    /// The island takes the shape of a new state, with the same springs the app would choose.
    func cue(_ app: AppState, at time: Double) {
        let layout = app.island.layout, isLarge = layout.elevation >= 1
        let sideways = isLarge || layout.size.width > width.target ? Motion.widthSpring : Motion.closeSpring
        let down = isLarge ? Motion.heightSpring : Motion.closeSpring
        width.go(to: layout.size.width, at: time, sideways)
        height.go(to: layout.size.height, at: time, down)
        top.go(to: layout.top, at: time, down)
        bottom.go(to: layout.bottom, at: time, down)
        light.go(to: isLarge ? 1 : 0, at: time, down)
        elevation.go(to: layout.elevation, at: time, down)
        bubble.go(to: layout.bubble ? 1 : 0, at: time, Motion.bubbleSpring)
        if layout.bubble { bubbleApp = app }

        for index in layers.indices where layers[index].exit == .infinity { layers[index].exit = time - 0.02 }
        var showsMusic = false
        switch app.island.presentation {
        case .open(let page):
            layers.append(Layer(app: app, kind: .page(page), enter: time + 0.05))
            layers.append(Layer(app: app, kind: .strip, enter: time + 0.05))
            showsMusic = page == .home
            if showsMusic { heroHome.go(to: 1, at: time, Motion.heroSpring) }
        case .idle:
            break
        case .live(let activity):
            layers.append(Layer(app: app, kind: .content, enter: time + 0.05))
            showsMusic = activity == .music
            if showsMusic { heroHome.go(to: 0, at: time, Motion.heroSpring) }
        default:
            layers.append(Layer(app: app, kind: .content, enter: time + 0.05))
        }
        if showsMusic { heroApp = app }
        heroPresence.go(to: showsMusic ? 1 : 0, at: time + (showsMusic ? 0.05 : -0.02), showsMusic ? Motion.contentSpring : Spring(duration: 0.28, bounce: 0))
    }

    /// How far the outline travels between two instants, in points: tells how many slices the shutter needs.
    func travel(from a: Double, to b: Double) -> Double {
        max(abs(width.value(at: b) - width.value(at: a)) / 2, abs(height.value(at: b) - height.value(at: a)), 14 * abs(bubble.value(at: b) - bubble.value(at: a)))
    }

    func view(at t: Double) -> some View {
        update(t)
        let figure = IslandFigure(
            width: max(6, width.value(at: t)), height: max(6, height.value(at: t)), topRadius: max(0, top.value(at: t)), bottomRadius: max(0, bottom.value(at: t)),
            bubble: max(0, bubble.value(at: t)), light: Ease.clamp(light.value(at: t)), elevation: Ease.clamp(elevation.value(at: t)))
        return ZStack(alignment: .top) {
            Color.clear
            ForEach(layers.indices, id: \.self) { self.show(self.layers[$0], at: t) }
            if let app = self.heroApp { self.hero(app, at: t) }
        }
        .foregroundStyle(.white)
        .modifier(IslandDrawing(figure: figure, geometry: Self.geometry, secondary: figure.bubble > 0 ? bubbleApp?.island.secondary : nil))
        .environment(bubbleApp ?? layers.first?.app ?? Self.state())
        .environment(\.colorScheme, .dark)
        .environment(\.staticTime, t)
    }

    @ViewBuilder
    private func show(_ layer: Layer, at t: Double) -> some View {
        let p = layer.presence(at: t), away = 1 - p, style = EmergeTransition()
        if t >= layer.enter, p > 0.004 {
            ZStack(alignment: .top) {
                switch layer.kind {
                case .content: IslandContent(showsHero: false)
                case .page(.controls): controls(layer.app, at: t)
                case .page(let page): PageSlot(page: page)
                case .strip: StripSlot(width: layer.app.island.layout.size.width)
                }
            }
            .environment(layer.app)
            .environment(\.staticTime, t - layer.enter)
            .scaleEffect(1 + (style.scale - 1) * away, anchor: style.anchor)
            .blur(radius: max(0, style.blur * away))
            .opacity(Ease.clamp(p))
        }
    }

    /// Buttons lighting up: an additive cross-fade between states, exact on black.
    private func controls(_ app: AppState, at t: Double) -> some View {
        let lit = steps.map { Ease.smooth(Ease.ramp(t, $0.at, $0.at + 0.16)) }
        let states = [(app: app, weight: 1 - (lit.first ?? 0))] + steps.indices.map { (app: steps[$0].app, weight: lit[$0] - ($0 + 1 < lit.count ? lit[$0 + 1] : 0)) }
        return ZStack(alignment: .top) {
            ForEach(states.indices, id: \.self) { index in
                if states[index].weight > 0.001 {
                    PageSlot(page: .controls).environment(states[index].app).compositingGroup().opacity(states[index].weight).blendMode(.plusLighter)
                }
            }
        }
        .compositingGroup()
    }

    /// One cover and one waveform, travelling between the compact row and the panel.
    @ViewBuilder
    private func hero(_ app: AppState, at t: Double) -> some View {
        let presence = heroPresence.value(at: t), p = heroHome.value(at: t)
        if presence > 0.004 {
            let a = HeroPlacement.compact(Self.geometry, swell: 0), b = HeroPlacement.home(Self.geometry)
            let mix = { (from: CGFloat, to: CGFloat) -> CGFloat in Ease.mix(from, to, p) }
            let away = 1 - presence
            let growth = GrowsWithIsland(
                width: IslandModel.pageSize(.home).width, weight: Ease.clamp(p),
                compactWidth: HeroPlacement.compactWidth(Self.geometry), compactWeight: 1 - Ease.clamp(p))
            ArtworkTile(image: DemoContent.artwork, size: mix(a.size, b.size), radius: mix(a.radius, b.radius))
                .shadow(color: .black.opacity(0.5 * Ease.clamp(p)), radius: 10, y: 5)
                .scaleEffect(1 - 0.4 * away)
                .blur(radius: max(0, 8 * away))
                .opacity(Ease.clamp(presence))
                .offset(x: mix(a.x, b.x), y: mix(a.y, b.y))
                .modifier(growth)
            MusicWaveform(isPlaying: true, palette: DemoContent.palette, size: CGSize(width: mix(a.wave.width, b.wave.width), height: mix(a.wave.height, b.wave.height)))
                .scaleEffect(1 - 0.4 * away)
                .blur(radius: max(0, 8 * away))
                .opacity(Ease.clamp(presence))
                .offset(x: mix(a.waveX, b.waveX), y: mix(a.waveY, b.waveY))
                .modifier(growth)
        }
    }
}
