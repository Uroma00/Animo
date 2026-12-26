import SwiftUI

/// The app's shared state. Views read from here, services write here.
@Observable
final class AppState {
    let prefs: Preferences
    let island = IslandModel()
    let music = MusicStore()
    let timer = TimerStore()
    let power = PowerStore()
    let audio = AudioStore()
    let today = TodayStore()
    let weather = WeatherStore()
    let shelf = ShelfStore()
    let stats = StatsStore()
    let recorder = RecorderStore()
    let controls = ControlsStore()

    init(prefs: Preferences = Preferences()) { self.prefs = prefs }

    /// The live activities, already sorted by importance.
    var liveActivities: [LiveActivity] {
        var result: [LiveActivity] = []
        if recorder.isRecording { result.append(.recording) }
        if prefs.music, music.isActive { result.append(.music) }
        if prefs.timer, timer.isActive { result.append(.timer) }
        if prefs.events, today.imminent != nil { result.append(.event) }
        return result
    }
}
