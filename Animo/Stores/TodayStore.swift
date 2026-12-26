import SwiftUI

@Observable
final class TodayStore {
    struct Event: Identifiable, Equatable {
        var id: String
        var title: String
        var start: Date
        var end: Date
        var color: Color
        var isAllDay = false
        var joinURL: URL?
    }

    enum Access { case unknown, granted, denied }

    var access: Access = .unknown
    var events: [Event] = []
    var now = Date.now

    @ObservationIgnored var onRequestAccess: () -> Void = {}

    /// The next timed event, if it's less than fifteen minutes away.
    var imminent: Event? {
        events.first { !$0.isAllDay && $0.start > now && $0.start.timeIntervalSince(now) <= 15 * 60 }
    }

    /// Events that aren't over yet, earliest first.
    var upcoming: [Event] { events.filter { $0.end > now } }

    func minutes(until event: Event) -> Int { max(1, Int((event.start.timeIntervalSince(now) / 60).rounded(.up))) }
}

@Observable
final class WeatherStore {
    struct Report: Equatable {
        var temperature: Int
        var code: Int
        var isDay: Bool

        var symbol: String {
            switch code {
            case 0: isDay ? "sun.max.fill" : "moon.stars.fill"
            case 1, 2: isDay ? "cloud.sun.fill" : "cloud.moon.fill"
            case 3: "cloud.fill"
            case 45, 48: "cloud.fog.fill"
            case 51...57: "cloud.drizzle.fill"
            case 61...67, 80...82: "cloud.rain.fill"
            case 71...77, 85, 86: "cloud.snow.fill"
            case 95...99: "cloud.bolt.rain.fill"
            default: "cloud.fill"
            }
        }
    }

    var city = ""
    var report: Report?
}

@Observable
final class ShelfStore {
    struct Item: Identifiable, Equatable {
        let id: UUID
        var url: URL
        var name: String { url.deletingPathExtension().lastPathComponent }
        var thumbnail: NSImage?

        init(id: UUID = UUID(), url: URL, thumbnail: NSImage? = nil) {
            self.id = id
            self.url = url
            self.thumbnail = thumbnail
        }
    }

    private(set) var items: [Item] = []
    var isTargeted = false
    var isAirDropTargeted = false

    @ObservationIgnored var onChange: ([Item]) -> Void = { _ in }
    @ObservationIgnored var onAirDrop: ([URL]) -> Void = { _ in }
    @ObservationIgnored var onOpen: (URL) -> Void = { _ in }

    func add(_ urls: [URL]) {
        let known = Set(items.map(\.url.standardizedFileURL))
        let fresh = urls.filter { !known.contains($0.standardizedFileURL) }.map { Item(url: $0) }
        guard !fresh.isEmpty else { return }
        withAnimation(Motion.content) { items.insert(contentsOf: fresh, at: 0) }
        onChange(items)
    }

    func remove(_ item: Item) {
        withAnimation(Motion.content) { items.removeAll { $0.id == item.id } }
        onChange(items)
    }

    func clear() {
        withAnimation(Motion.content) { items.removeAll() }
        onChange(items)
    }

    func setThumbnail(_ image: NSImage, for id: UUID) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        withAnimation(Motion.quick) { items[index].thumbnail = image }
    }

    /// Restores without notifying: used at launch and by the previews.
    func restore(_ restored: [Item]) { items = restored }
}
