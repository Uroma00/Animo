import AppKit

/// Force Touch trackpad feedback.
enum Haptics {
    enum Kind { case touch, open, tick, success }

    static func play(_ kind: Kind) {
        let performer = NSHapticFeedbackManager.defaultPerformer
        switch kind {
        case .touch: performer.perform(.alignment, performanceTime: .now)
        case .open: performer.perform(.levelChange, performanceTime: .now)
        case .tick: performer.perform(.alignment, performanceTime: .now)
        case .success: performer.perform(.levelChange, performanceTime: .now)
        }
    }
}
