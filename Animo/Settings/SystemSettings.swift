import AppKit
import AVFoundation

enum SystemSettings {
    enum Pane: String {
        case accessibility = "Privacy_Accessibility"
        case calendars = "Privacy_Calendars"
        case camera = "Privacy_Camera"
        case microphone = "Privacy_Microphone"
    }

    static func open(_ pane: Pane) {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?\(pane.rawValue)") else { return }
        NSWorkspace.shared.open(url)
    }
}

enum MediaAccess {
    static func isGranted(_ type: AVMediaType) -> Bool { AVCaptureDevice.authorizationStatus(for: type) == .authorized }
}
