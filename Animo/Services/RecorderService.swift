@preconcurrency import AVFoundation
import AppKit
import SwiftUI

/// Voice memos on the fly: record from the notch, find the file in the tray.
final class RecorderService {
    private let store: RecorderStore
    private var recorder: AVAudioRecorder?
    private var meter: Task<Void, Never>?

    var onSaved: (URL, Int) -> Void = { _, _ in }

    init(store: RecorderStore) {
        self.store = store
        store.onToggle = { [weak self] in
            guard let self else { return }
            self.store.isRecording ? self.stop() : self.start()
        }
    }

    private func start() {
        Task { [weak self] in
            guard let self else { return }
            await self.begin()
        }
    }

    private func begin() async {
        guard await AVCaptureDevice.requestAccess(for: .audio) else {
            store.isDenied = true
            SystemSettings.open(.microphone)
            return
        }
        let url = ShelfFiles.new("Memo", "m4a")
        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 48_000, AVNumberOfChannelsKey: 1,
            AVEncoderAudioQualityKey: AVAudioQuality.max.rawValue,
        ]
        guard let recorder = try? AVAudioRecorder(url: url, settings: settings) else { return NSSound.beep() }
        recorder.isMeteringEnabled = true
        guard recorder.record() else { return NSSound.beep() }
        self.recorder = recorder
        withAnimation(Motion.content) { store.begin() }
        meter = Task { [weak self] in
            while !Task.isCancelled, let self, let recorder = self.recorder {
                recorder.updateMeters()
                let decibels = CGFloat(recorder.averagePower(forChannel: 0))
                self.store.push(min(1, max(0.06, (decibels + 48) / 42)))
                try? await Task.sleep(for: .milliseconds(70))
            }
        }
    }

    func stop() {
        guard let recorder else { return }
        let seconds = max(1, Int(recorder.currentTime.rounded()))
        meter?.cancel()
        recorder.stop()
        self.recorder = nil
        withAnimation(Motion.content) { store.end() }
        onSaved(recorder.url, seconds)
    }
}
