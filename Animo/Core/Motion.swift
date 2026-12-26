import SwiftUI

/// Animo's vocabulary of motion. Everything goes through here:
/// the app uses the `Animation`s, the film uses the same `Spring`s evaluated frame by frame.
enum Motion {
    static let widthSpring = Spring(duration: 0.50, bounce: 0.24)
    static let heightSpring = Spring(duration: 0.56, bounce: 0.28)
    static let closeSpring = Spring(duration: 0.40, bounce: 0.14)
    static let hoverSpring = Spring(duration: 0.34, bounce: 0.46)
    static let bubbleSpring = Spring(duration: 0.62, bounce: 0.32)
    static let contentSpring = Spring(duration: 0.44, bounce: 0.12)
    static let heroSpring = Spring(duration: 0.38, bounce: 0.16)

    static var reduced: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

    private static func resolve(_ spring: Spring) -> Animation {
        reduced ? .easeInOut(duration: 0.22) : .spring(spring)
    }

    static var width: Animation { resolve(widthSpring) }
    static var height: Animation { resolve(heightSpring) }
    static var close: Animation { resolve(closeSpring) }
    static var hover: Animation { resolve(hoverSpring) }
    static var bubble: Animation { resolve(bubbleSpring) }
    static var content: Animation { resolve(contentSpring) }
    static var hero: Animation { resolve(heroSpring) }
    static let press = Animation.spring(duration: 0.28, bounce: 0.4)
    static let quick = Animation.smooth(duration: 0.22)
}

/// Content emerges from the black: blurred, slightly smaller, then sharp.
struct EmergeTransition: Transition {
    var scale: CGFloat = 0.86
    var blur: CGFloat = 12
    var anchor: UnitPoint = .top
    var offset: CGSize = .zero

    func body(content: Content, phase: TransitionPhase) -> some View {
        content
            .scaleEffect(phase.isIdentity || Motion.reduced ? 1 : scale, anchor: anchor)
            .offset(phase.isIdentity || Motion.reduced ? .zero : offset)
            .blur(radius: phase.isIdentity || Motion.reduced ? 0 : blur)
            .opacity(phase.isIdentity ? 1 : 0)
    }
}

extension Transition where Self == EmergeTransition {
    static var emerge: EmergeTransition { EmergeTransition() }
    static func emerge(from anchor: UnitPoint, scale: CGFloat = 0.6, blur: CGFloat = 8, offset: CGSize = .zero) -> EmergeTransition {
        EmergeTransition(scale: scale, blur: blur, anchor: anchor, offset: offset)
    }
}

extension View {
    /// Animates a value its own way, without slowing down moves decided by the container.
    func paced<Value: Equatable>(_ animation: Animation, by value: Value) -> some View {
        self.animation(animation, value: value).geometryGroup()
    }
}
