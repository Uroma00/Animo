import SwiftUI

/// The island: black silhouette, content clipped inside it, shadow and edge light.
struct IslandView: View {
    @Environment(AppState.self) private var app
    /// The last activity in the droplet: it stays visible while the droplet flows back.
    @State private var lastSecondary: LiveActivity?

    var body: some View {
        let island = app.island

        IslandContent()
            .modifier(
                IslandBody(
                    layout: island.layout, geometry: island.geometry,
                    secondary: island.secondary ?? lastSecondary, edgeLight: app.prefs.edgeLight))
            .onChange(of: island.secondary, initial: true) { _, secondary in if let secondary { lastSecondary = secondary } }
            .padding(.top, island.geometry.topInset)
            .opacity(island.isHidden ? 0 : 1)
            .offset(y: island.isHidden ? -island.geometry.row * 1.4 : 0)
            .animation(Motion.close, value: island.isHidden)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .environment(\.colorScheme, .dark)
            .tint(.white)
    }
}

/// The measurements that describe the island's figure at a given instant.
struct IslandFigure: Equatable {
    var width: CGFloat = 0
    var height: CGFloat = 0
    var topRadius: CGFloat = 0
    var bottomRadius: CGFloat = 0
    /// 0 = droplet merged into the body, 1 = detached.
    var bubble: CGFloat = 0
    /// Strength of the edge light.
    var light: CGFloat = 0
    /// Strength of the shadow.
    var elevation: CGFloat = 0
}

extension IslandFigure {
    init(_ layout: IslandLayout, edgeLight: Bool) {
        width = layout.size.width
        height = layout.size.height
        topRadius = layout.top
        bottomRadius = layout.bottom
        bubble = layout.bubble ? 1 : 0
        light = edgeLight && layout.elevation >= 1 ? 1 : 0
        elevation = layout.elevation
    }
}

/// Animates the figure. Width, height and droplet have different springs:
/// that small lag between them is what makes it feel alive.
struct IslandBody: ViewModifier {
    var layout: IslandLayout
    var geometry: NotchGeometry
    var secondary: LiveActivity?
    var edgeLight = true

    // SwiftUI would move the layout to its final size at once and animate only the drawing.
    // Here the measurements are real animated values: everything inside reads
    // the same width in the same frame.
    @State private var width: CGFloat?
    @State private var height: CGFloat?
    @State private var bubble: CGFloat?
    @State private var look: Look?

    private typealias Look = AnimatablePair<AnimatablePair<CGFloat, CGFloat>, AnimatablePair<CGFloat, CGFloat>>

    func body(content: Content) -> some View {
        let target = IslandFigure(layout, edgeLight: edgeLight)

        Tween(width ?? target.width) { width in
            Tween(height ?? target.height) { height in
                Tween(bubble ?? target.bubble) { bubble in
                    Tween(look ?? Self.look(target)) { look in
                        content.modifier(
                            IslandDrawing(
                                figure: figure(target, width: width, height: height, bubble: bubble, look: look),
                                geometry: geometry, secondary: secondary))
                    }
                }
            }
        }
        .onChange(of: target, initial: true) { old, new in
            guard width != nil else {
                (width, height, bubble, look) = (new.width, new.height, new.bubble, Self.look(new))
                return
            }
            let isHover = old.elevation < 1 && new.elevation < 1 && old.elevation != new.elevation
            let isLarge = new.elevation >= 1
            let sideways = isHover ? Motion.hover : isLarge || new.width > old.width ? Motion.width : Motion.close
            let down = isHover ? Motion.hover : isLarge ? Motion.height : Motion.close
            withAnimation(sideways) { width = new.width }
            withAnimation(down) { height = new.height; look = Self.look(new) }
            withAnimation(Motion.bubble) { bubble = new.bubble }
        }
    }

    private static func look(_ figure: IslandFigure) -> Look {
        Look(.init(figure.topRadius, figure.bottomRadius), .init(figure.light, figure.elevation))
    }

    private func figure(_ base: IslandFigure, width: CGFloat, height: CGFloat, bubble: CGFloat, look: Look) -> IslandFigure {
        var figure = base
        (figure.width, figure.height, figure.bubble) = (width, height, bubble)
        (figure.topRadius, figure.bottomRadius) = (max(0, look.first.first), max(0, look.first.second))
        (figure.light, figure.elevation) = (min(1, max(0, look.second.first)), min(1, max(0, look.second.second)))
        return figure
    }
}

/// Hands the content an animated value, frame by frame.
private struct Tween<Value: VectorArithmetic & Sendable, Content: View>: View, Animatable {
    var animatableData: Value
    @ViewBuilder var content: (Value) -> Content

    init(_ value: Value, @ViewBuilder content: @escaping (Value) -> Content) {
        animatableData = value
        self.content = content
    }

    var body: some View { content(animatableData) }
}

/// Draws the island at a precise size: the app animates it, the film samples it.
struct IslandDrawing: ViewModifier {
    /// The silhouette's coordinate space: content reads the current width from it.
    nonisolated static let space = "island"

    var figure: IslandFigure
    var geometry: NotchGeometry
    var secondary: LiveActivity?

    func body(content: Content) -> some View {
        let floating = geometry.style == .floating
        let silhouette = IslandSilhouette(
            style: geometry.style, topRadius: figure.topRadius, bottomRadius: figure.bottomRadius, bubble: figure.bubble,
            bubbleDiameter: floating ? geometry.row : 26 * geometry.unit, bubbleGap: floating ? 7 : 9, rowHeight: geometry.row)
        let presence = IslandSilhouette.smoothstep(0.45, 0.95, figure.bubble)

        // The measurements arrive already animated: no other spring may chase them in here.
        content.transaction { $0.animation = nil } body: { content in
            content
                .frame(width: max(0, figure.width), height: max(0, figure.height), alignment: .top)
                .coordinateSpace(.named(Self.space))
                .background { Rectangle().fill(.black).padding(-90) }
                .overlay {
                    if let secondary, figure.bubble > 0.02 {
                        BubbleContent(activity: secondary)
                            .foregroundStyle(.white)
                            .scaleEffect(0.5 + 0.5 * presence)
                            .blur(radius: 5 * (1 - presence))
                            .opacity(presence)
                            .position(silhouette.bubbleCenter(in: CGRect(x: 0, y: 0, width: figure.width, height: figure.height)))
                    }
                }
                .clipShape(silhouette)
                .overlay {
                    silhouette.merged
                        .stroke(
                            LinearGradient(
                                stops: [.init(color: .clear, location: 0.25), .init(color: .white.opacity(0.16), location: 1)],
                                startPoint: .top, endPoint: .bottom),
                            lineWidth: 0.75)
                        .opacity(figure.light)
                }
                .compositingGroup()
                .shadow(color: .black.opacity(0.42 * figure.elevation), radius: 26, y: 12)
        }
    }
}

/// Content grows with the silhouette: its scale follows the island's real width, instant by instant.
struct GrowsWithIsland: ViewModifier, Animatable {
    /// The island width at which content is at its natural size.
    var width: CGFloat
    /// How much it counts: 0 = stays as it is, 1 = follows all the way.
    var weight: CGFloat = 1
    /// A second reference width, for what moves from the compact row to the panel.
    var compactWidth: CGFloat = 1
    var compactWeight: CGFloat = 0
    var anchor: UnitPoint = .top

    var animatableData: AnimatablePair<CGFloat, AnimatablePair<CGFloat, CGFloat>> {
        get { .init(width, .init(weight, compactWeight)) }
        set {
            width = newValue.first
            weight = newValue.second.first
            compactWeight = newValue.second.second
        }
    }

    func body(content: Content) -> some View {
        content.visualEffect { [width, weight, compactWidth, compactWeight, anchor] view, proxy in
            let current = proxy.bounds(of: .named(IslandDrawing.space))?.width ?? max(width, compactWidth)
            func shortfall(_ reference: CGFloat) -> CGFloat { min(1, max(0.2, current / reference)) - 1 }
            return view.scaleEffect(1 + weight * shortfall(width) + compactWeight * shortfall(compactWidth), anchor: anchor)
        }
    }
}

/// What's inside the island right now.
struct IslandContent: View {
    @Environment(AppState.self) private var app
    /// The film draws cover and waveform itself, to follow them from scene to scene.
    var showsHero = true

    var body: some View {
        let island = app.island

        ZStack(alignment: .top) {
            Color.clear

            switch island.presentation {
            case .idle:
                EmptyView()
            case .live(let activity):
                CompactRow(activity: activity)
                    .id(activity)
                    .transition(.emerge)
            case .alert(let group):
                if let alert = island.alert {
                    AlertContent(alert: alert)
                        .id(group)
                        .transition(.emerge)
                }
            case .dropTarget:
                DropPrompt()
                    .frame(width: IslandModel.dropSize.width, height: IslandModel.dropSize.height)
                    .modifier(GrowsWithIsland(width: IslandModel.dropSize.width))
                    .transition(.emerge)
            case .open:
                OpenPanel()
                    .transition(.emerge)
            }

            if showsHero { HeroLayer() }
        }
        .foregroundStyle(.white)
    }
}

/// Where cover and waveform sit: distances from the island's top center.
struct HeroPlacement: Equatable {
    var size: CGFloat
    var radius: CGFloat
    var x: CGFloat
    var y: CGFloat
    var wave: CGSize
    var waveX: CGFloat
    var waveY: CGFloat

    static func compactWidth(_ geometry: NotchGeometry) -> CGFloat {
        geometry.notch.width + 2 * LiveActivity.music.side * geometry.unit
    }

    static func compact(_ geometry: NotchGeometry, swell: CGFloat = 0) -> HeroPlacement {
        let unit = geometry.unit, edge = geometry.notch.width / 2, height = geometry.row + 5 * swell
        let size = (21 + 2 * swell) * unit, wave = CGSize(width: 18.5 * unit, height: 15 * unit)
        return HeroPlacement(
            size: size, radius: (5.5 + swell * 0.5) * unit,
            x: -(edge + (LiveActivity.music.side - 16.5) * unit + 3.5 * swell), y: (height - size) / 2,
            wave: wave, waveX: edge + (LiveActivity.music.side - 17.5) * unit + 3.5 * swell, waveY: (height - wave.height) / 2)
    }

    static func home(_ geometry: NotchGeometry) -> HeroPlacement {
        let left = -(IslandModel.pageSize(.home).width / 2) + HomePage.inset
        let top = geometry.row + IslandModel.stripInset(geometry) + 1 + HomePage.top
        let wave = CGSize(width: 24, height: 19)
        return HeroPlacement(
            size: 54, radius: 12.5, x: left + 27, y: top,
            wave: wave, waveX: left + HomePage.musicWidth - 13, waveY: top + (54 - wave.height) / 2)
    }
}

/// There's one cover and one waveform in the whole island: they move, they're never swapped.
struct HeroLayer: View {
    @Environment(AppState.self) private var app

    private enum Slot { case compact, home }

    private var slot: Slot? {
        let island = app.island
        switch island.presentation {
        case .live(.music): return .compact
        case .open(.home): return .home
        default: return nil
        }
    }

    var body: some View {
        let island = app.island
        let music = app.music
        let geometry = island.geometry
        let swell: CGFloat = island.isHovering && !island.isOpen ? 1 : 0
        let growth = GrowsWithIsland(
            width: IslandModel.pageSize(.home).width, weight: slot == .home ? 1 : 0,
            compactWidth: HeroPlacement.compactWidth(geometry), compactWeight: slot == .compact ? 1 : 0)

        if let slot {
            let place = slot == .home ? HeroPlacement.home(geometry) : HeroPlacement.compact(geometry, swell: swell)

            ArtworkTile(image: music.artwork, size: place.size, radius: place.radius)
                .scaleEffect(slot == .home && !music.isPlaying && music.track != nil ? 0.9 : 1)
                .opacity(slot == .home && !music.isPlaying && music.track != nil ? 0.8 : 1)
                .keyframeAnimator(initialValue: 1.0, trigger: music.changeCount) { view, scale in
                    view.scaleEffect(scale)
                } keyframes: { _ in
                    SpringKeyframe(0.82, duration: 0.14, spring: .snappy)
                    SpringKeyframe(1.0, duration: 0.5, spring: .bouncy)
                }
                .animation(Motion.content, value: music.isPlaying)
                .shadow(color: .black.opacity(slot == .home ? 0.5 : 0), radius: 10, y: 5)
                .offset(x: place.x, y: place.y)
                .modifier(growth)
                .animation(Motion.hero, value: slot)
                .transition(.emerge(from: .center))
                .zIndex(2)

            if music.track != nil {
                MusicWaveform(
                    isPlaying: music.isPlaying,
                    palette: app.prefs.tintedWaveform ? music.palette : .neutral,
                    size: place.wave
                )
                    .offset(x: place.waveX, y: place.waveY)
                    .modifier(growth)
                    .animation(Motion.hero, value: slot)
                    .transition(.emerge(from: .center))
                    .zIndex(1)
            }
        }
    }
}
