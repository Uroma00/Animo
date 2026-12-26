import Foundation
import Observation

/// Persistent preferences. Each property saves itself when it changes.
@Observable
final class Preferences {
    @ObservationIgnored private let defaults: UserDefaults

    // Behavior
    var openOnHover: Bool { didSet { defaults.set(openOnHover, forKey: "openOnHover") } }
    var hoverDelay: Double { didSet { defaults.set(hoverDelay, forKey: "hoverDelay") } }
    var haptics: Bool { didSet { defaults.set(haptics, forKey: "haptics") } }
    var sounds: Bool { didSet { defaults.set(sounds, forKey: "sounds") } }
    var gestures: Bool { didSet { defaults.set(gestures, forKey: "gestures") } }
    var hotKey: Bool { didSet { defaults.set(hotKey, forKey: "hotKey") } }
    var quietInFullScreen: Bool { didSet { defaults.set(quietInFullScreen, forKey: "quietInFullScreen") } }
    var followPointer: Bool { didSet { defaults.set(followPointer, forKey: "followPointer") } }
    var showMenuBarIcon: Bool { didSet { defaults.set(showMenuBarIcon, forKey: "showMenuBarIcon") } }

    // Look
    var tintedWaveform: Bool { didSet { defaults.set(tintedWaveform, forKey: "tintedWaveform") } }
    var edgeLight: Bool { didSet { defaults.set(edgeLight, forKey: "edgeLight") } }

    // Activities
    var music: Bool { didSet { defaults.set(music, forKey: "music") } }
    var timer: Bool { didSet { defaults.set(timer, forKey: "timer") } }
    var power: Bool { didSet { defaults.set(power, forKey: "power") } }
    var volume: Bool { didSet { defaults.set(volume, forKey: "volume") } }
    var brightness: Bool { didSet { defaults.set(brightness, forKey: "brightness") } }
    var devices: Bool { didSet { defaults.set(devices, forKey: "devices") } }
    var unlock: Bool { didSet { defaults.set(unlock, forKey: "unlock") } }
    var events: Bool { didSet { defaults.set(events, forKey: "events") } }
    var trayOnDrag: Bool { didSet { defaults.set(trayOnDrag, forKey: "trayOnDrag") } }
    var replaceHUD: Bool { didSet { defaults.set(replaceHUD, forKey: "replaceHUD") } }

    // Weather (off until you choose a city)
    var weatherCity: String { didSet { defaults.set(weatherCity, forKey: "weatherCity") } }
    var weatherLatitude: Double { didSet { defaults.set(weatherLatitude, forKey: "weatherLatitude") } }
    var weatherLongitude: Double { didSet { defaults.set(weatherLongitude, forKey: "weatherLongitude") } }

    // Timer
    var lastTimerMinutes: Int { didSet { defaults.set(lastTimerMinutes, forKey: "lastTimerMinutes") } }

    var hasSeenWelcome: Bool { didSet { defaults.set(hasSeenWelcome, forKey: "hasSeenWelcome") } }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        func flag(_ key: String, _ fallback: Bool) -> Bool { defaults.object(forKey: key) == nil ? fallback : defaults.bool(forKey: key) }

        openOnHover = flag("openOnHover", true)
        hoverDelay = defaults.object(forKey: "hoverDelay") as? Double ?? 0.28
        haptics = flag("haptics", true)
        sounds = flag("sounds", true)
        gestures = flag("gestures", true)
        hotKey = flag("hotKey", true)
        quietInFullScreen = flag("quietInFullScreen", true)
        followPointer = flag("followPointer", false)
        showMenuBarIcon = flag("showMenuBarIcon", true)
        tintedWaveform = flag("tintedWaveform", true)
        edgeLight = flag("edgeLight", true)
        music = flag("music", true)
        timer = flag("timer", true)
        power = flag("power", true)
        volume = flag("volume", true)
        brightness = flag("brightness", true)
        devices = flag("devices", true)
        unlock = flag("unlock", true)
        events = flag("events", true)
        trayOnDrag = flag("trayOnDrag", true)
        replaceHUD = flag("replaceHUD", false)
        weatherCity = defaults.string(forKey: "weatherCity") ?? ""
        weatherLatitude = defaults.double(forKey: "weatherLatitude")
        weatherLongitude = defaults.double(forKey: "weatherLongitude")
        lastTimerMinutes = defaults.object(forKey: "lastTimerMinutes") as? Int ?? 5
        hasSeenWelcome = flag("hasSeenWelcome", false)
    }
}
