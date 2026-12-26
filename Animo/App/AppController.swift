import AppKit
import Observation
import SwiftUI

/// Creates the services, wires them to the state, and holds the window, menu and shortcut together.
final class AppController {
    let app = AppState()

    private let window: IslandWindowController
    private let nowPlaying: NowPlayingService
    private let power: PowerService
    private let audio: AudioService
    private let brightness = BrightnessService()
    private let keys = MediaKeyService()
    private let calendar: CalendarService
    private let weather: WeatherService
    private let shelf: ShelfService
    private let stats: StatsService
    private let recorder: RecorderService
    private let controls: ControlsService
    private let session: SessionService
    private let chime = Chime()

    private var menu: StatusMenu?
    private var hotKey: HotKey?
    private var settings: SettingsWindow?
    private var welcome: WelcomeWindow?
    private var tasks: [Task<Void, Never>] = []
    private var keysWait: Task<Void, Never>?

    init() {
        window = IslandWindowController(app: app)
        nowPlaying = NowPlayingService(store: app.music)
        power = PowerService(store: app.power)
        audio = AudioService(store: app.audio)
        calendar = CalendarService(store: app.today)
        weather = WeatherService(store: app.weather, prefs: app.prefs)
        shelf = ShelfService(store: app.shelf)
        stats = StatsService(store: app.stats)
        recorder = RecorderService(store: app.recorder)
        controls = ControlsService(store: app.controls)
        session = SessionService(store: app.audio)
    }

    func start() {
        connect()
        window.start()

        power.start()
        audio.start()
        brightness.start()
        calendar.start()
        weather.start()
        shelf.start()
        controls.start()
        session.start()

        menu = StatusMenu(app: app, onOpen: { [weak self] in self?.window.toggle(page: $0) }, onSettings: { [weak self] in self?.showSettings() })
        hotKey = HotKey { [weak self] in self?.window.toggle() }
        observe()

        if app.prefs.hasSeenWelcome {
            app.island.present(.hello)
        } else {
            showWelcome()
        }
        #if DEBUG
        DebugRemote.shared.isHotKeyRegistered = { [weak self] in self?.hotKey?.isRegistered ?? false }
        DebugRemote.shared.install(app: app, window: window) { [weak self] name in
            guard let self else { return }
            if name == "list" { return NSApp.windows.forEach { print(type(of: $0), $0.title, "visible", $0.isVisible, "content", $0.contentView.map { "\(type(of: $0))".prefix(40) } ?? "none", "occluded", !$0.occlusionState.contains(.visible)) } }
            if name == "hide" { return NSApp.windows.filter { $0.isVisible && $0.styleMask.contains(.closable) }.forEach { $0.orderOut(nil) } }
            if name == "close" { return NSApp.windows.filter { $0.isVisible && $0.styleMask.contains(.closable) }.forEach { $0.performClose(nil) } }
            guard let pane = SettingsView.Pane(rawValue: name) else { return self.showWelcome() }
            self.settings = SettingsWindow(app: self.app, weather: self.weather, calendar: self.calendar, pane: pane)
            self.settings?.show()
        }
        #endif
    }

    func stop() {
        nowPlaying.stop()
        keys.stop()
        audio.stop()
        controls.stop()
        recorder.stop()
        chime.stop()
    }

    func showSettings() {
        app.island.close()
        if settings == nil {
            settings = SettingsWindow(app: app, weather: weather, calendar: calendar) { [weak self] in self?.settings = nil }
        }
        settings?.show()
    }

    private func showWelcome() {
        welcome = WelcomeWindow(app: app) { [weak self] in
            guard let self else { return }
            self.app.prefs.hasSeenWelcome = true
            self.welcome = nil
            self.app.island.present(.hello)
        }
        welcome?.show()
    }

    // MARK: Wiring

    private func connect() {
        let app = app
        power.onAlert = { kind in if app.prefs.power { app.island.present(kind) } }
        audio.onAlert = { kind in
            switch kind {
            case .volume where !app.prefs.volume, .device where !app.prefs.devices: return
            default: app.island.present(kind)
            }
        }
        brightness.onAlert = { kind in if app.prefs.brightness { app.island.present(kind) } }
        calendar.onAlert = { kind in if app.prefs.events { app.island.present(kind) } }
        controls.onAlert = { app.island.present($0) }
        controls.onNeedsScreen = { app.island.close() }
        session.onUnlock = { if app.prefs.unlock { app.island.present(.unlocked) } }
        app.controls.onSettings = { [weak self] in self?.showSettings() }

        app.timer.onStart = { app.prefs.lastTimerMinutes = $0 }
        app.timer.selection = Double(app.prefs.lastTimerMinutes)
        app.timer.onFinish = { [weak self] minutes in
            app.island.present(.timerDone(minutes: minutes))
            if app.prefs.haptics { Haptics.play(.success) }
            if app.prefs.sounds { self?.chime.ring() }
        }
        recorder.onSaved = { url, seconds in
            app.shelf.add([url])
            app.island.present(.memoSaved(seconds: seconds))
        }

        keys.onVolume = { [weak self] in self?.audio.stepVolume($0, fine: $1) }
        keys.onMute = { [weak self] in self?.audio.toggleMute() }
        keys.onBrightness = { [weak self] in self?.brightness.step($0, fine: $1) }
    }

    private func observe() {
        let app = app
        watch({ app.liveActivities }) { app.island.setLive($0) }
        watch({ app.timer.phase }) { [weak self] phase in if phase != .ringing { self?.chime.stop() } }
        watch({ app.prefs.music }) { [weak self] on in on ? self?.nowPlaying.start() : self?.nowPlaying.stop() }
        watch({ app.prefs.hotKey }) { [weak self] in self?.hotKey?.isEnabled = $0 }
        watch({ app.prefs.showMenuBarIcon }) { [weak self] in self?.menu?.isVisible = $0 }
        watch({ app.prefs.followPointer }) { [weak self] _ in self?.window.reposition() }
        watch({ app.prefs.replaceHUD }) { [weak self] in self?.setReplacesHUD($0) }
    }

    private func setReplacesHUD(_ enabled: Bool) {
        keysWait?.cancel()
        guard enabled else { return keys.stop() }
        keys.start()
        // If permission arrives after the option was turned on, start as soon as it does.
        keysWait = Task { [weak self] in
            while !Task.isCancelled, let self, !self.keys.isRunning {
                if MediaKeyService.isTrusted { self.keys.start() }
                try? await Task.sleep(for: .seconds(2))
            }
        }
    }

    /// Reacts to changes of an observable value, starting from the current one.
    private func watch<Value: Equatable & Sendable>(_ value: @escaping @MainActor () -> Value, _ action: @escaping @MainActor (Value) -> Void) {
        tasks.append(Task { @MainActor in
            var previous: Value?
            for await next in Observations(value) where next != previous {
                previous = next
                action(next)
            }
        })
    }
}
