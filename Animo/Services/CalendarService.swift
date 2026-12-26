import AppKit
import EventKit
import SwiftUI

/// Today's events, from Calendar on your Mac.
final class CalendarService {
    private let store: TodayStore
    private let events = EKEventStore()
    private var clock: Task<Void, Never>?
    private var announced: Set<String> = []

    var onAlert: (IslandAlert.Kind) -> Void = { _ in }

    init(store: TodayStore) {
        self.store = store
        store.onRequestAccess = { [weak self] in self?.requestAccess() }
    }

    func start() {
        refresh()
        NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: events, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
        clock = Task { [weak self] in
            while !Task.isCancelled {
                self?.tick()
                // Wakes up at the turn of every minute.
                let seconds = 60 - Date.now.timeIntervalSince1970.truncatingRemainder(dividingBy: 60)
                try? await Task.sleep(for: .seconds(seconds + 0.05))
            }
        }
    }

    func requestAccess() {
        switch EKEventStore.authorizationStatus(for: .event) {
        case .denied, .restricted, .writeOnly:
            SystemSettings.open(.calendars)
        default:
            Task {
                _ = try? await events.requestFullAccessToEvents()
                refresh()
            }
        }
    }

    /// Permission can be given or taken back in System Settings at any time.
    private func refresh() {
        let access: TodayStore.Access = switch EKEventStore.authorizationStatus(for: .event) {
        case .fullAccess: .granted
        case .denied, .restricted, .writeOnly: .denied
        default: .unknown
        }
        if access != store.access { store.access = access }
        let found = access == .granted ? today() : []
        if found != store.events { store.events = found }
    }

    private func tick() {
        store.now = .now
        refresh()
        guard let event = store.imminent else { return }
        let minutes = store.minutes(until: event)
        if [10, 1].contains(minutes), announced.insert("\(event.id) \(minutes)").inserted {
            onAlert(.eventSoon(title: event.title, minutes: minutes))
        }
    }

    private func today() -> [TodayStore.Event] {
        let start = Calendar.current.startOfDay(for: .now)
        guard let end = Calendar.current.date(byAdding: .day, value: 1, to: start) else { return [] }
        return events.events(matching: events.predicateForEvents(withStart: start, end: end, calendars: nil))
            .filter { $0.status != .canceled }
            .map { event in
                TodayStore.Event(
                    // An event that repeats has one identifier for all its days: the start tells them apart.
                    id: "\(event.eventIdentifier ?? event.title ?? "") \(event.startDate.timeIntervalSinceReferenceDate)",
                    title: event.title ?? "Event",
                    start: event.startDate, end: event.endDate,
                    color: Color(nsColor: event.calendar.color), isAllDay: event.isAllDay,
                    joinURL: Self.joinURL(in: event))
            }
            .sorted { ($0.isAllDay ? 1 : 0, $0.start) < ($1.isAllDay ? 1 : 0, $1.start) }
    }

    /// Finds the video call link among URL, location and notes.
    private static func joinURL(in event: EKEvent) -> URL? {
        let hosts = ["zoom.us", "meet.google.com", "teams.microsoft.com", "teams.live.com", "facetime.apple.com", "webex.com", "whereby.com"]
        let text = [event.url?.absoluteString, event.location, event.notes].compactMap { $0 }.joined(separator: " ")
        guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else { return nil }
        return detector.matches(in: text, range: NSRange(text.startIndex..., in: text))
            .compactMap(\.url)
            .first { url in url.scheme == "https" && hosts.contains { url.host() == $0 || url.host()?.hasSuffix("." + $0) == true } }
    }
}
