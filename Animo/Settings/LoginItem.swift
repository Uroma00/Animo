import ServiceManagement

/// Opening at login, managed by macOS and visible in System Settings › General › Login Items.
enum LoginItem {
    static var isEnabled: Bool { SMAppService.mainApp.status == .enabled }

    /// Returns the actual state after the request.
    static func set(_ enabled: Bool) -> Bool {
        do {
            if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            NSLog("\(Brand.name): login item not updated: \(error.localizedDescription)")
        }
        return isEnabled
    }
}
