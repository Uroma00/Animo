import SwiftUI

/// The open panel: a strip on either side of the notch and, below it, one page at a time.
struct OpenPanel: View {
    @Environment(AppState.self) private var app

    var body: some View {
        let island = app.island
        let width = IslandModel.pageSize(island.page).width

        ZStack(alignment: .top) {
            PageSlot(page: island.page)
                .id(island.page)
                .transition(
                    AsymmetricTransition(
                        insertion: EmergeTransition(scale: 0.94, blur: 10, anchor: .center, offset: CGSize(width: 34 * island.pageDirection, height: 0)),
                        removal: EmergeTransition(scale: 0.94, blur: 10, anchor: .center, offset: CGSize(width: -34 * island.pageDirection, height: 0))
                    )
                )
            StripSlot(width: width)
                .animation(Motion.width, value: width)
        }
    }
}

/// A page in its place, below the strip.
struct PageSlot: View {
    @Environment(AppState.self) private var app
    var page: IslandPage

    var body: some View {
        let size = IslandModel.pageSize(page)
        let row = app.island.geometry.row

        Group {
            switch page {
            case .home: HomePage()
            case .tray: TrayPage()
            case .timer: TimerPage()
            case .controls: ControlsPage()
            case .mirror: MirrorPage()
            }
        }
        .frame(width: size.width, height: size.height - row - 1, alignment: .top)
        .padding(.top, row + 1 + IslandModel.stripInset(app.island.geometry))
        .modifier(GrowsWithIsland(width: size.width))
    }
}

/// The strip follows the edges: tabs on the left and status on the right slide with the width.
struct StripSlot: View {
    @Environment(AppState.self) private var app
    var width: CGFloat

    var body: some View {
        let inset = IslandModel.stripInset(app.island.geometry)

        PanelStrip()
            .frame(height: app.island.geometry.row)
            .padding(.horizontal, inset * 0.7)
            .padding(.top, 1 + inset)
            .frame(width: width)
            .modifier(GrowsWithIsland(width: width))
    }
}

/// The tabs to the left of the notch, the Mac's status to the right.
struct PanelStrip: View {
    @Environment(AppState.self) private var app
    @Namespace private var selection

    var body: some View {
        let island = app.island
        HStack(spacing: 2) {
            ForEach(IslandPage.tabs) { page in
                let isSelected = page == island.page || (page == .controls && island.page == .mirror)
                Button { island.show(page) } label: {
                    Image(systemName: page.symbol)
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(isSelected ? .white : .white.opacity(0.42))
                        .frame(width: 32, height: 21)
                        .background {
                            if isSelected {
                                Capsule().fill(.white.opacity(0.16)).matchedGeometryEffect(id: "tab", in: selection)
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(PressStyle(scale: 0.9))
                .help(page.title)
                .accessibilityLabel(page.title)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }

            Spacer(minLength: 0)

            if app.audio.isCameraInUse { Circle().fill(Ink.green).frame(width: 6, height: 6).help("The camera is in use") }
            if app.audio.isMicrophoneInUse { Circle().fill(Ink.orange).frame(width: 6, height: 6).help("The microphone is in use") }

            if app.power.hasBattery {
                HStack(spacing: 5) {
                    Text("\(app.power.percent)%")
                        .font(.system(size: 11, weight: .semibold))
                        .monospacedDigit()
                        .contentTransition(.numericText())
                        .foregroundStyle(Ink.secondary)
                    BatteryGlyph(
                        level: Double(app.power.percent) / 100, tint: app.power.tint,
                        isCharging: app.power.isPluggedIn, width: 21)
                }
                .padding(.horizontal, 6)
                .help(batteryHelp)
            }
            GlyphButton(symbol: "gearshape.fill", size: 12, box: 24, tint: .white.opacity(0.42), help: "Settings") {
                app.controls.onSettings()
            }
        }
        .padding(.leading, 13)
        .padding(.trailing, 12)
    }

    private var batteryHelp: String {
        let power = app.power
        func span(_ minutes: Int) -> String { minutes >= 60 ? "\(minutes / 60) h \(minutes % 60) min" : "\(minutes) min" }
        if power.isPluggedIn {
            if let minutes = power.minutesToFull, power.isCharging { return "Fully charged in \(span(minutes))" }
            return "Connected to power"
        }
        if let minutes = power.minutesToEmpty { return "\(span(minutes)) remaining" }
        return "Battery"
    }
}

/// The invitation that appears when you drag a file towards the notch.
struct DropPrompt: View {
    @Environment(AppState.self) private var app

    var body: some View {
        VStack(spacing: 0) {
            Color.clear.frame(height: app.island.geometry.row - 4)
            HStack(spacing: 12) {
                DropZone(symbol: "tray.and.arrow.down.fill", title: "Tray", isActive: app.shelf.isTargeted)
                DropZone(symbol: "dot.radiowaves.left.and.right", title: "AirDrop", isActive: app.shelf.isAirDropTargeted)
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 14)
        }
    }
}

struct DropZone: View {
    var symbol: String
    var title: String
    var isActive: Bool

    var body: some View {
        VStack(spacing: 7) {
            Image(systemName: symbol)
                .font(.system(size: 22, weight: .medium))
                .symbolEffect(.bounce, value: isActive)
            Text(title).font(.system(size: 12, weight: .semibold))
        }
        .foregroundStyle(isActive ? .white : Ink.secondary)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            RoundedRectangle(cornerRadius: 23, style: .continuous).fill(isActive ? Ink.blue.opacity(0.85) : Ink.faint)
        }
        .overlay {
            RoundedRectangle(cornerRadius: 23, style: .continuous)
                .strokeBorder(.white.opacity(isActive ? 0 : 0.16), style: StrokeStyle(lineWidth: 1.2, dash: [5, 4]))
        }
        .scaleEffect(isActive ? 1.02 : 1)
        .animation(Motion.press, value: isActive)
    }
}
