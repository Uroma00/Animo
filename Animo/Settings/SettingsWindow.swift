import AppKit
import SwiftUI

final class SettingsWindow: NSObject, NSWindowDelegate {
    private let window: NSWindow
    private var onClose: (() -> Void)?

    init(app: AppState, weather: WeatherService, calendar: CalendarService, pane: SettingsView.Pane = SettingsView.recentPane, onClose: (() -> Void)? = nil) {
        self.onClose = onClose
        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 740, height: 560),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
        super.init()
        window.title = "\(Brand.name) Settings"
        window.titlebarAppearsTransparent = true
        window.toolbarStyle = .unified
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.minSize = NSSize(width: 680, height: 460)
        window.contentViewController = NSHostingController(
            rootView: SettingsView(weather: weather, calendar: calendar, pane: pane).environment(app))
        window.setContentSize(NSSize(width: 740, height: 560))
        window.center()
        window.setFrameAutosaveName("SettingsWindow")
    }

    func show() {
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
        // Even if macOS keeps another app active, the window you just asked for goes in front.
        window.orderFrontRegardless()
    }

    /// Nothing keeps running once closed: the preview in "About" would otherwise go on moving.
    func windowWillClose(_ notification: Notification) {
        let window = window, onClose = onClose
        self.onClose = nil
        DispatchQueue.main.async {
            window.contentViewController = nil
            onClose?()
        }
    }
}

struct SettingsView: View {
    /// The last pane you used, to find it again next time.
    static var recentPane = Pane.general

    enum Pane: String, CaseIterable, Identifiable {
        case general, activities, today, permissions, about
        var id: String { rawValue }

        var title: String {
            switch self {
            case .general: "General"
            case .activities: "Activities"
            case .today: "Today"
            case .permissions: "Permissions"
            case .about: "About"
            }
        }

        var symbol: String {
            switch self {
            case .general: "gearshape.fill"
            case .activities: "waveform"
            case .today: "calendar"
            case .permissions: "hand.raised.fill"
            case .about: "info"
            }
        }

        var tint: Color {
            switch self {
            case .general: .gray
            case .activities: .orange
            case .today: .red
            case .permissions: .blue
            case .about: .black
            }
        }
    }

    let weather: WeatherService
    let calendar: CalendarService
    @State var pane: Pane = .general

    var body: some View {
        NavigationSplitView {
            List(Pane.allCases, selection: Binding(get: { pane }, set: { pane = $0 ?? pane })) { pane in
                HStack(spacing: 8) {
                    SettingsBadge(symbol: pane.symbol, tint: pane.tint)
                    Text(pane.title)
                }
                .tag(pane)
            }
            .toolbar(removing: .sidebarToggle)
            .frame(minWidth: 212)
            .navigationSplitViewColumnWidth(min: 212, ideal: 216, max: 250)
        } detail: {
            Group {
                switch pane {
                case .general: GeneralPane()
                case .activities: ActivitiesPane()
                case .today: TodayPane(weather: weather, calendar: calendar)
                case .permissions: PermissionsPane(calendar: calendar)
                case .about: AboutPane()
                }
            }
            .navigationTitle(pane == .about ? "" : pane.title)
        }
        .onChange(of: pane) { Self.recentPane = pane }
    }
}

/// The colored tile from System Settings.
struct SettingsBadge: View {
    var symbol: String
    var tint: Color
    var size: CGFloat = 22

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.56, weight: .medium))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(RoundedRectangle(cornerRadius: size * 0.27, style: .continuous).fill(tint.gradient))
    }
}

private struct SettingToggle: View {
    var symbol: String?
    var tint: Color = .gray
    var title: String
    var detail: String?
    @Binding var isOn: Bool

    var body: some View {
        Toggle(isOn: $isOn) {
            HStack(spacing: 10) {
                if let symbol { SettingsBadge(symbol: symbol, tint: tint) }
                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                    if let detail { Text(detail).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
                }
            }
        }
    }
}

struct GeneralPane: View {
    @Environment(AppState.self) private var app
    @State private var opensAtLogin = LoginItem.isEnabled

    var body: some View {
        @Bindable var prefs = app.prefs
        Form {
            Section {
                Toggle("Open at login", isOn: $opensAtLogin)
                    .onChange(of: opensAtLogin) { _, enabled in opensAtLogin = LoginItem.set(enabled) }
                Toggle("Show in the menu bar", isOn: $prefs.showMenuBarIcon)
            }
            Section("Opening") {
                Picker("Open the island", selection: $prefs.openOnHover) {
                    Text("On hover").tag(true)
                    Text("On click").tag(false)
                }
                if prefs.openOnHover {
                    LabeledContent("Delay") {
                        HStack {
                            Slider(value: $prefs.hoverDelay, in: 0.05...0.8)
                                .frame(width: 180)
                            Text(prefs.hoverDelay.formatted(.number.precision(.fractionLength(2))) + " s")
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                                .frame(width: 48, alignment: .trailing)
                        }
                    }
                }
                SettingToggle(title: "Two-finger gestures", detail: "Down opens, up closes, sideways changes page.", isOn: $prefs.gestures)
                SettingToggle(title: "Keyboard shortcut", detail: "⌃⌥I opens and closes the island from any app.", isOn: $prefs.hotKey)
            }
            Section("Feel") {
                Toggle("Trackpad haptics", isOn: $prefs.haptics)
                Toggle("Timer sound", isOn: $prefs.sounds)
            }
            Section("Look") {
                SettingToggle(title: "Waveform in the cover’s colors", detail: "Otherwise it stays white.", isOn: $prefs.tintedWaveform)
                SettingToggle(title: "Edge light", detail: "A fine line that lifts the island off dark backgrounds.", isOn: $prefs.edgeLight)
            }
            Section("Display") {
                SettingToggle(title: "Quiet in full screen", detail: "Activities retreat into the notch, which still responds to the pointer.", isOn: $prefs.quietInFullScreen)
                SettingToggle(title: "Follow the pointer", detail: "With several displays, the island moves to the one you’re using.", isOn: $prefs.followPointer)
            }
        }
        .formStyle(.grouped)
        .onAppear { opensAtLogin = LoginItem.isEnabled }
    }
}

struct ActivitiesPane: View {
    @Environment(AppState.self) private var app
    @State private var isTrusted = MediaKeyService.isTrusted

    var body: some View {
        @Bindable var prefs = app.prefs
        Form {
            Section("Live") {
                SettingToggle(symbol: "music.note", tint: .pink, title: "Music", detail: "Cover and waveform from Music, Spotify, browsers and other players.", isOn: $prefs.music)
                SettingToggle(symbol: "timer", tint: .orange, title: "Timer", detail: "The countdown beside the notch.", isOn: $prefs.timer)
                SettingToggle(symbol: "calendar", tint: .red, title: "Upcoming events", detail: "They appear fifteen minutes before.", isOn: $prefs.events)
            }
            Section("Alerts") {
                SettingToggle(symbol: "bolt.fill", tint: .green, title: "Power", detail: "Plugged in, unplugged and low battery.", isOn: $prefs.power)
                SettingToggle(symbol: "airpodspro", tint: .gray, title: "Headphones and speakers", detail: "When the audio output changes, with battery level if available.", isOn: $prefs.devices)
                SettingToggle(symbol: "speaker.wave.2.fill", tint: .blue, title: "Volume", isOn: $prefs.volume)
                SettingToggle(symbol: "sun.max.fill", tint: .yellow, title: "Brightness", isOn: $prefs.brightness)
                SettingToggle(symbol: "lock.open.fill", tint: .indigo, title: "Mac unlocked", isOn: $prefs.unlock)
            }
            Section("Tray") {
                SettingToggle(symbol: "tray.and.arrow.down.fill", tint: .teal, title: "Open when you drag a file", isOn: $prefs.trayOnDrag)
            }
            Section {
                SettingToggle(
                    symbol: "rectangle.inset.filled", tint: .purple, title: "Replace the macOS indicators",
                    detail: "\(Brand.name) handles the volume and brightness keys instead of the system. Needs the Accessibility permission.",
                    isOn: $prefs.replaceHUD)
                .onChange(of: prefs.replaceHUD) { _, enabled in
                    if enabled, !MediaKeyService.isTrusted { MediaKeyService.requestTrust() }
                }
                if prefs.replaceHUD, !isTrusted {
                    LabeledContent {
                        Button("Open Settings…") { SystemSettings.open(.accessibility) }
                    } label: {
                        Label("Waiting for permission", systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                    }
                }
            }
        }
        .formStyle(.grouped)
        .task {
            while !Task.isCancelled {
                isTrusted = MediaKeyService.isTrusted
                try? await Task.sleep(for: .seconds(1.5))
            }
        }
    }
}

struct TodayPane: View {
    @Environment(AppState.self) private var app
    let weather: WeatherService
    let calendar: CalendarService

    @State private var query = ""
    @State private var results: [WeatherService.Place]?
    @State private var isSearching = false

    var body: some View {
        Form {
            Section("Calendar") {
                LabeledContent {
                    if app.today.access == .granted {
                        Text("On").foregroundStyle(.secondary)
                    } else {
                        Button(app.today.access == .denied ? "Open Settings…" : "Allow…") { calendar.requestAccess() }
                    }
                } label: {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Today’s events")
                        Text("Read from Calendar on your Mac. They never leave it.").font(.callout).foregroundStyle(.secondary)
                    }
                }
            }
            Section {
                if !app.prefs.weatherCity.isEmpty {
                    LabeledContent("City") {
                        HStack {
                            Text(app.prefs.weatherCity)
                            if let report = app.weather.report { Text("\(report.temperature)°").foregroundStyle(.secondary) }
                            Button("Remove") { weather.choose(nil) }
                        }
                    }
                }
                TextField(app.prefs.weatherCity.isEmpty ? "Choose a city" : "Change city", text: $query, prompt: Text("Search"))
                    .onSubmit(search)
                if isSearching { ProgressView().controlSize(.small) }
                if results?.isEmpty == true { Text("Nothing found. Check the name, or your connection.").foregroundStyle(.secondary) }
                ForEach(results ?? []) { place in
                    Button {
                        weather.choose(place)
                        results = nil
                        query = ""
                    } label: {
                        HStack {
                            Text(place.name)
                            Text(place.detail).foregroundStyle(.secondary)
                            Spacer()
                            Image(systemName: "plus.circle").foregroundStyle(.tint)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            } header: {
                Text("Weather")
            } footer: {
                Text("Weather data by [Open-Meteo](https://open-meteo.com), under [CC BY 4.0](https://open-meteo.com/en/licence). Only the city you choose is sent, never your location.")
            }
        }
        .formStyle(.grouped)
    }

    private func search() {
        let text = query.trimmingCharacters(in: .whitespaces)
        guard text.count > 1 else { return }
        isSearching = true
        results = nil
        Task {
            results = await WeatherService.search(text)
            isSearching = false
        }
    }
}

struct PermissionsPane: View {
    @Environment(AppState.self) private var app
    let calendar: CalendarService
    @State private var isTrusted = MediaKeyService.isTrusted

    var body: some View {
        Form {
            Section {
                row("calendar", .red, "Calendar", "Shows today’s events.", app.today.access == .granted, .calendars)
                row("web.camera.fill", .green, "Camera", "Only for the mirror, while it’s open.", MediaAccess.isGranted(.video), .camera)
                row("mic.fill", .orange, "Microphone", "Only to record voice memos.", MediaAccess.isGranted(.audio), .microphone)
                row("accessibility", .blue, "Accessibility", "Only if you replace the macOS indicators.", isTrusted, .accessibility)
            } footer: {
                Text("All of them are optional: each feature asks for its own the first time you use it. Music, timer, tray, battery and volume need none.")
            }
        }
        .formStyle(.grouped)
        .onAppear { isTrusted = MediaKeyService.isTrusted }
    }

    private func row(_ symbol: String, _ tint: Color, _ title: String, _ detail: String, _ granted: Bool, _ pane: SystemSettings.Pane) -> some View {
        LabeledContent {
            if granted {
                Label("Allowed", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
            } else {
                Button("Manage…") { SystemSettings.open(pane) }
            }
        } label: {
            HStack(spacing: 10) {
                SettingsBadge(symbol: symbol, tint: tint)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                    Text(detail).font(.callout).foregroundStyle(.secondary)
                }
            }
        }
    }
}

struct AboutPane: View {
    var body: some View {
        VStack(spacing: 0) {
            DemoStage(scale: 0.74).frame(height: 236)
            VStack(spacing: 14) {
                VStack(spacing: 6) {
                    Wordmark(size: 58)
                    Text(Brand.tagline).font(.system(size: 16)).foregroundStyle(.secondary)
                }
                Text("Version \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0")")
                    .font(.callout).foregroundStyle(.tertiary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            Text("An independent project, not affiliated with Apple. Mac and Dynamic Island are trademarks of Apple Inc.")
                .font(.caption).foregroundStyle(.tertiary).multilineTextAlignment(.center)
                .padding(.horizontal, 30).padding(.bottom, 18)
        }
        .ignoresSafeArea(edges: .top)
    }
}
