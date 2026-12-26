@preconcurrency import AVFoundation
import SwiftUI

/// A quick mirror before a call.
struct MirrorPage: View {
    @Environment(\.staticTime) private var staticTime
    @State private var camera = CameraSession()

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 25, style: .continuous).fill(Color(white: 0.09))
            switch camera.state {
            case .running:
                CameraPreview(session: camera.session)
                    .clipShape(RoundedRectangle(cornerRadius: 25, style: .continuous))
                    .transition(.opacity)
            case .starting:
                if staticTime == nil { ProgressView().controlSize(.small) }
            case .denied:
                message("Camera access is off", "Turn it on in System Settings › Privacy & Security")
            case .unavailable:
                message("No camera", "Connect one to use the mirror")
            }
        }
        .overlay {
            RoundedRectangle(cornerRadius: 25, style: .continuous).strokeBorder(.white.opacity(0.10), lineWidth: 0.75)
        }
        .padding(.horizontal, 14)
        .padding(.top, 7)
        .padding(.bottom, 14)
        .animation(Motion.quick, value: camera.state)
        .task { if staticTime == nil { await camera.start() } }
        .onDisappear { camera.stop() }
    }

    private func message(_ title: String, _ detail: String) -> some View {
        VStack(spacing: 5) {
            Image(systemName: "web.camera.fill").font(.system(size: 24)).foregroundStyle(Ink.tertiary).padding(.bottom, 4)
            Text(title).font(.system(size: 13, weight: .semibold))
            Text(detail).font(.system(size: 11.5)).foregroundStyle(Ink.secondary).multilineTextAlignment(.center)
        }
        .padding(30)
    }
}

@Observable
final class CameraSession {
    enum State { case starting, running, denied, unavailable }

    private(set) var state: State = .starting
    @ObservationIgnored nonisolated(unsafe) let session = AVCaptureSession()
    @ObservationIgnored private let queue = DispatchQueue(label: "app.animo.camera")

    func start() async {
        guard await AVCaptureDevice.requestAccess(for: .video) else {
            state = .denied
            return
        }
        guard let device = AVCaptureDevice.default(for: .video), let input = try? AVCaptureDeviceInput(device: device) else {
            state = .unavailable
            return
        }
        let session = session
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
            queue.async {
                session.beginConfiguration()
                session.sessionPreset = .high
                if session.inputs.isEmpty, session.canAddInput(input) { session.addInput(input) }
                session.commitConfiguration()
                session.startRunning()
                done.resume()
            }
        }
        state = .running
    }

    func stop() {
        let session = session
        queue.async { if session.isRunning { session.stopRunning() } }
        state = .starting
    }
}

private struct CameraPreview: NSViewRepresentable {
    let session: AVCaptureSession

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        view.wantsLayer = true
        let preview = AVCaptureVideoPreviewLayer(session: session)
        preview.videoGravity = .resizeAspectFill
        if let connection = preview.connection {
            connection.automaticallyAdjustsVideoMirroring = false
            connection.isVideoMirrored = true
        }
        view.layer = preview
        return view
    }

    func updateNSView(_ view: NSView, context: Context) {}
}
