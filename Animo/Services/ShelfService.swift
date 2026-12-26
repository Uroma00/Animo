import AppKit
import QuickLookThumbnailing

enum ShelfFiles {
    /// The app's folder for things that aren't files yet (images from the browser, voice memos).
    static let incoming: URL = {
        let folder = URL.applicationSupportDirectory.appending(path: "\(Brand.name)/Tray", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }()

    /// A place for something new, named after this moment.
    static func new(_ kind: String, _ type: String) -> URL {
        let stamp = Date.now.formatted(.verbatim(
            "\(year: .defaultDigits)-\(month: .twoDigits)-\(day: .twoDigits) \(hour: .twoDigits(clock: .twentyFourHour, hourCycle: .zeroBased)).\(minute: .twoDigits).\(second: .twoDigits)",
            locale: .current, timeZone: .current, calendar: .current))
        return incoming.appending(path: "\(kind) \(stamp).\(type)")
    }
}

/// Keeps the tray between launches. It stores references: files stay where they are.
final class ShelfService {
    private let store: ShelfStore
    private let defaults = UserDefaults.standard
    private let key = "shelf"
    private var thumbnailed: Set<UUID> = []

    init(store: ShelfStore) {
        self.store = store
        store.onChange = { [weak self] items in self?.changed(items) }
        store.onOpen = { NSWorkspace.shared.open($0) }
        store.onAirDrop = { urls in
            guard let service = NSSharingService(named: .sendViaAirDrop), service.canPerform(withItems: urls) else { return NSSound.beep() }
            NSApp.activate()
            service.perform(withItems: urls)
        }
    }

    func start() {
        let bookmarks = defaults.array(forKey: key) as? [Data] ?? []
        let items = bookmarks.compactMap { data -> ShelfStore.Item? in
            var isStale = false
            guard let url = try? URL(resolvingBookmarkData: data, options: .withoutUI, bookmarkDataIsStale: &isStale),
                  FileManager.default.fileExists(atPath: url.path)
            else { return nil }
            return .init(url: url)
        }
        store.restore(items)
        thumbnails(for: items)
    }

    private func changed(_ items: [ShelfStore.Item]) {
        defaults.set(items.compactMap { try? $0.url.bookmarkData() }, forKey: key)
        thumbnails(for: items)
    }

    private func thumbnails(for items: [ShelfStore.Item]) {
        for item in items where thumbnailed.insert(item.id).inserted {
            let request = QLThumbnailGenerator.Request(
                fileAt: item.url, size: CGSize(width: 124, height: 112), scale: 2, representationTypes: [.thumbnail])
            Task { [weak self] in
                guard let result = try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: request) else { return }
                self?.store.setThumbnail(result.nsImage, for: item.id)
            }
        }
    }
}
