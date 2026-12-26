import AppKit

extension NSImage {
    /// The icon the Finder shows for a file. The system hands it over at 32 points: asking for more keeps it sharp when it's drawn larger.
    static func finderIcon(for path: String) -> NSImage {
        let icon = NSWorkspace.shared.icon(forFile: path)
        icon.size = NSSize(width: 128, height: 128)
        return icon
    }
}
