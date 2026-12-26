#if DEBUG
import AppKit
import ScreenCaptureKit

/// Development builds only: photographs and films Animo's own windows (never anyone else's) to check them.
final class DebugCapture: NSObject, SCStreamOutput {
    static func shots(to folder: URL) async {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        guard let content = try? await SCShareableContent.currentProcess else { return print("capture unavailable") }
        for window in NSApp.windows where window.isVisible {
            guard let id = CGWindowID(exactly: window.windowNumber), let target = content.windows.first(where: { $0.windowID == id }) else { continue }
            let setup = configuration(for: window, scale: 2)
            guard let image = try? await SCScreenshotManager.captureImage(contentFilter: SCContentFilter(desktopIndependentWindow: target), configuration: setup) else { continue }
            let name = "\(type(of: window))-\(Int(window.frame.width))x\(Int(window.frame.height)).png"
            write(image, to: folder.appending(path: name))
        }
    }

    static func film(_ window: NSWindow, seconds: Double, to folder: URL) async {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        guard let content = try? await SCShareableContent.currentProcess,
              let id = CGWindowID(exactly: window.windowNumber), let target = content.windows.first(where: { $0.windowID == id }) else { return }
        let output = DebugCapture()
        let setup = configuration(for: window, scale: 1)
        setup.minimumFrameInterval = CMTime(value: 1, timescale: 120)
        setup.queueDepth = 8
        let stream = SCStream(filter: SCContentFilter(desktopIndependentWindow: target), configuration: setup, delegate: nil)
        do {
            try stream.addStreamOutput(output, type: .screen, sampleHandlerQueue: output.queue)
            try await stream.startCapture()
            try await Task.sleep(for: .seconds(seconds))
            try await stream.stopCapture()
        } catch { return print("recording failed: \(error)") }
        let frames = output.queue.sync { output.frames }
        guard let start = frames.first?.time else { return }
        for (index, frame) in frames.enumerated() {
            write(frame.image, to: folder.appending(path: String(format: "%03d-%04dms.png", index, Int((frame.time - start) * 1000))))
        }
    }

    private static func configuration(for window: NSWindow, scale: CGFloat) -> SCStreamConfiguration {
        let setup = SCStreamConfiguration()
        setup.width = Int(window.frame.width * scale)
        setup.height = Int(window.frame.height * scale)
        setup.showsCursor = false
        setup.ignoreShadowsSingleWindow = true
        setup.backgroundColor = .clear
        setup.pixelFormat = kCVPixelFormatType_32BGRA
        setup.colorSpaceName = CGColorSpace.sRGB
        return setup
    }

    private static func write(_ image: CGImage, to url: URL) {
        try? NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])?.write(to: url)
    }

    nonisolated let queue = DispatchQueue(label: "app.animo.debug.film")
    nonisolated(unsafe) private var frames: [(time: Double, image: CGImage)] = []

    nonisolated func stream(_ stream: SCStream, didOutputSampleBuffer buffer: CMSampleBuffer, of type: SCStreamOutputType) {
        guard let pixels = buffer.imageBuffer else { return }
        CVPixelBufferLockBaseAddress(pixels, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(pixels, .readOnly) }
        // makeImage() copies: the stream can reuse its buffer right away.
        let context = CGContext(
            data: CVPixelBufferGetBaseAddress(pixels), width: CVPixelBufferGetWidth(pixels), height: CVPixelBufferGetHeight(pixels),
            bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(pixels), space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
        if let image = context?.makeImage() { frames.append((buffer.presentationTimeStamp.seconds, image)) }
    }
}
#endif
