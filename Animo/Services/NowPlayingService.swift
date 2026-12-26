import AppKit

/// Listens to the system's Now Playing through the JXA bridge and sends commands to players.
final class NowPlayingService {
    private let store: MusicStore
    private var process: Process?
    private var buffer = Data()
    private var restTask: Task<Void, Never>?
    private var restarts = 0
    private var artworkTrack = ""

    private struct Message: Decodable, Sendable {
        var empty: Bool?
        var playing: Bool?
        var title: String?
        var artist: String?
        var album: String?
        var duration: Double?
        var elapsed: Double?
        var rate: Double?
        var timestamp: Double?
        var bundle: String?
        var name: String?
        var artwork: String?
    }

    init(store: MusicStore) {
        self.store = store
        store.onCommand = { MediaRemote.send($0) }
        store.onSeek = { MediaRemote.seek(to: $0) }
        store.onOpenApp = { [weak store] in
            guard let id = store?.bundleID, let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) else { return }
            NSWorkspace.shared.openApplication(at: url, configuration: .init())
        }
    }

    func start() {
        guard process == nil, let script = Bundle.main.url(forResource: "NowPlaying", withExtension: "jxa") else { return }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        process.arguments = ["-l", "JavaScript", script.path]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        process.standardInput = FileHandle.nullDevice
        pipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            guard !data.isEmpty else {
                handle.readabilityHandler = nil
                return
            }
            Task { @MainActor in self?.receive(data) }
        }
        process.terminationHandler = { [weak self] _ in
            Task { @MainActor in self?.restart() }
        }
        do {
            try process.run()
            self.process = process
        } catch {
            NSLog("\(Brand.name): could not start the music bridge: \(error.localizedDescription)")
        }
    }

    func stop() {
        process?.terminationHandler = nil
        process?.terminate()
        process = nil
        restTask?.cancel()
        store.update(track: nil, isPlaying: false, elapsed: 0, timestamp: .now, rate: 0)
    }

    private func restart() {
        process = nil
        buffer.removeAll()
        guard restarts < 5 else { return }
        restarts += 1
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(2))
            self?.start()
        }
    }

    private func receive(_ data: Data) {
        buffer.append(data)
        while let newline = buffer.firstIndex(of: 0x0A) {
            let line = buffer[buffer.startIndex..<newline]
            if let message = try? JSONDecoder().decode(Message.self, from: line) { apply(message) }
            buffer.removeSubrange(buffer.startIndex...newline)
        }
    }

    private func apply(_ message: Message) {
        restarts = 0
        guard message.empty != true, let title = message.title, !title.isEmpty else {
            store.update(track: nil, isPlaying: false, elapsed: 0, timestamp: .now, rate: 0)
            store.artwork = nil
            store.palette = .neutral
            artworkTrack = ""
            return
        }

        let track = MusicStore.Track(title: title, artist: message.artist ?? "", album: message.album ?? "", duration: message.duration ?? 0)
        if store.bundleID != message.bundle, let bundle = message.bundle {
            store.bundleID = bundle
            let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundle)
            store.appIcon = url.map { .finderIcon(for: $0.path) }
            store.appName = url.map { FileManager.default.displayName(atPath: $0.path).replacingOccurrences(of: ".app", with: "") } ?? message.name ?? ""
        }

        let playing = message.playing ?? false
        store.update(
            track: track, isPlaying: playing, elapsed: message.elapsed ?? 0,
            timestamp: message.timestamp.flatMap { $0 > 0 ? Date(timeIntervalSince1970: $0) : nil } ?? .now, rate: message.rate ?? 1)
        scheduleRest(playing: playing)

        if let encoded = message.artwork {
            let key = "\(track.title)|\(track.artist)|\(track.album)"
            if encoded.isEmpty {
                // The cover often arrives a moment after the title: don't flicker in the meantime.
                let isNewTrack = key != artworkTrack
                artworkTrack = key
                if isNewTrack {
                    Task { [weak self] in
                        try? await Task.sleep(for: .milliseconds(900))
                        guard let self, self.artworkTrack == key, self.artworkSource != key else { return }
                        self.store.artwork = self.store.appIcon
                        self.store.palette = .neutral
                    }
                }
            } else {
                artworkTrack = key
                decodeArtwork(encoded, for: key)
            }
        }
    }

    private var artworkSource = ""

    private func decodeArtwork(_ encoded: String, for key: String) {
        Task.detached(priority: .userInitiated) {
            guard let data = Data(base64Encoded: encoded),
                  let source = CGImageSourceCreateWithData(data as CFData, nil),
                  let image = CGImageSourceCreateImageAtIndex(source, 0, nil)
            else { return }
            let palette = ArtworkPalette(image: image)
            await MainActor.run { [weak self] in
                guard let self, self.artworkTrack == key else { return }
                self.artworkSource = key
                self.store.artwork = NSImage(cgImage: image, size: NSSize(width: image.width, height: image.height))
                self.store.palette = palette
            }
        }
    }

    /// After twenty seconds of pause the music leaves the island, but stays on the Today page.
    private func scheduleRest(playing: Bool) {
        restTask?.cancel()
        guard !playing, !store.isResting else { return }
        restTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(20))
            guard !Task.isCancelled else { return }
            self?.store.isResting = true
        }
    }
}

/// System media commands, valid for whichever player is active.
enum MediaRemote {
    private typealias SendCommand = @convention(c) (UInt32, CFDictionary?) -> Bool
    private typealias SetElapsed = @convention(c) (Double) -> Void

    private static let handle = dlopen("/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote", RTLD_NOW)

    static func send(_ command: MediaCommand) {
        guard let symbol = dlsym(handle, "MRMediaRemoteSendCommand") else { return }
        let code: UInt32 = switch command {
        case .togglePlay: 2
        case .next: 4
        case .previous: 5
        }
        _ = unsafeBitCast(symbol, to: SendCommand.self)(code, nil)
    }

    static func seek(to seconds: Double) {
        guard let symbol = dlsym(handle, "MRMediaRemoteSetElapsedTime") else { return }
        unsafeBitCast(symbol, to: SetElapsed.self)(seconds)
    }
}
