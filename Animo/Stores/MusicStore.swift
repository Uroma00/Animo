import SwiftUI

enum MediaCommand { case togglePlay, next, previous }

/// Two tints taken from the cover, always readable on black.
nonisolated struct ArtworkPalette: Equatable, Sendable {
    var primary: Color
    var secondary: Color

    static let neutral = ArtworkPalette(primary: .white, secondary: Color(white: 0.72))
}

@Observable
final class MusicStore {
    struct Track: Equatable {
        var title: String
        var artist: String
        var album: String = ""
        var duration: Double
    }

    private(set) var track: Track?
    private(set) var isPlaying = false
    var artwork: NSImage?
    var palette = ArtworkPalette.neutral
    var appName = ""
    var appIcon: NSImage?
    var bundleID: String?
    /// Changes with every song: triggers the cover's animation.
    private(set) var changeCount = 0
    /// When music has been still for a while, the island goes back to rest.
    var isResting = true

    private var baseElapsed = 0.0
    private var baseDate = Date.now
    private var rate = 0.0

    @ObservationIgnored var onCommand: (MediaCommand) -> Void = { _ in }
    @ObservationIgnored var onSeek: (Double) -> Void = { _ in }
    @ObservationIgnored var onOpenApp: () -> Void = {}

    var isActive: Bool { track != nil && !isResting }

    func elapsed(at date: Date = .now) -> Double {
        let value = baseElapsed + (isPlaying ? date.timeIntervalSince(baseDate) * max(rate, 0) : 0)
        let duration = track?.duration ?? 0
        return duration > 0 ? min(max(0, value), duration) : max(0, value)
    }

    func update(track new: Track?, isPlaying playing: Bool, elapsed: Double, timestamp: Date, rate newRate: Double) {
        if let new, let old = track, new.title != old.title || new.artist != old.artist { changeCount += 1 }
        if track != new { track = new }
        if isPlaying != playing { isPlaying = playing }
        baseElapsed = elapsed
        baseDate = timestamp
        rate = playing ? (newRate > 0 ? newRate : 1) : 0
        if playing { isResting = false }
        if new == nil { isResting = true }
    }

    func send(_ command: MediaCommand) {
        if command == .togglePlay {
            // Immediate response: the player will confirm the state a moment later.
            let now = Date.now
            baseElapsed = elapsed(at: now)
            baseDate = now
            isPlaying.toggle()
            rate = isPlaying ? 1 : 0
            if isPlaying { isResting = false }
        }
        onCommand(command)
    }

    func seek(to seconds: Double) {
        baseElapsed = seconds
        baseDate = .now
        onSeek(seconds)
    }
}
