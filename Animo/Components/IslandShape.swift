import SwiftUI

// MARK: - Continuous corners

extension Path {
    /// Adds a corner with continuous curvature, the same "squircle" iOS uses.
    /// When space runs out the smoothing eases down on its own to a perfect circle,
    /// so a capsule stays a capsule.
    mutating func addSmoothCorner(
        at corner: CGPoint,
        entering u: CGVector,
        leaving v: CGVector,
        radius: CGFloat,
        budget: CGFloat,
        smoothing: CGFloat = 0.6
    ) {
        let r = min(radius, budget)
        guard r > 0.01 else {
            addLine(to: corner)
            return
        }

        let xi = min(smoothing, max(0, budget / r - 1))
        let p = min((1 + xi) * r, budget)
        let theta = CGFloat.pi / 2 * (1 - xi)
        let arc = sin(theta / 2) * r * CGFloat(2).squareRoot()
        let alpha = (CGFloat.pi / 2 - theta) / 2
        let beta = CGFloat.pi / 4 * xi
        let c = r * tan(alpha / 2) * cos(beta)
        let d = c * tan(beta)
        let b = (p - arc - c - d) / 3
        let a = 2 * b

        let origin = CGPoint(x: corner.x - u.dx * p, y: corner.y - u.dy * p)
        func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: origin.x + u.dx * x + v.dx * y, y: origin.y + u.dy * x + v.dy * y)
        }

        addLine(to: origin)
        let sx = a + b + c, sy = d
        addCurve(to: point(sx, sy), control1: point(a, 0), control2: point(a + b, 0))

        let ex = sx + arc, ey = sy + arc
        let h = 4 / 3 * tan(theta / 4) * r
        addCurve(
            to: point(ex, ey),
            control1: point(sx + cos(beta) * h, sy + sin(beta) * h),
            control2: point(ex - sin(beta) * h, ey - cos(beta) * h)
        )
        addCurve(to: point(ex + d, ey + a + b + c), control1: point(ex + d, ey + c), control2: point(ex + d, ey + b + c))
    }
}

// MARK: - The island's silhouette

/// The black shape of the island: the main body, the fillets that join it to the screen edge,
/// and the droplet that breaks away when two activities run together.
struct IslandSilhouette: Shape, Equatable {
    enum Style: Equatable {
        /// Attached to the top edge, around the physical notch.
        case notch
        /// A floating pill, for displays without a notch.
        case floating
    }

    var style: Style = .notch
    var topRadius: CGFloat
    var bottomRadius: CGFloat
    /// 0 = droplet merged into the body, 1 = droplet detached.
    var bubble: CGFloat = 0
    var bubbleDiameter: CGFloat = 26
    var bubbleGap: CGFloat = 9
    /// Height of the compact row: the droplet always stays centered there.
    var rowHeight: CGFloat = 32

    var animatableData: AnimatablePair<CGFloat, AnimatablePair<CGFloat, CGFloat>> {
        get { .init(topRadius, .init(bottomRadius, bubble)) }
        set {
            topRadius = newValue.first
            bottomRadius = newValue.second.first
            bubble = newValue.second.second
        }
    }

    func path(in rect: CGRect) -> Path {
        var path = body(in: rect)
        if bubble > 0.002 {
            path.addPath(
                LiquidBridge.path(
                    body: rect,
                    topRadius: style == .notch ? 0 : min(topRadius, rect.height / 2),
                    bottomRadius: min(bottomRadius, rect.height / 2),
                    center: bubbleCenter(in: rect),
                    radius: bubbleDiameter / 2 * min(1, 0.55 + bubble * 0.45),
                    blend: 20 * Self.smoothstep(0, 0.2, bubble) * (1 - Self.smoothstep(0.72, 1.0, bubble))
                )
            )
        }
        return path
    }

    /// The same silhouette without the droplet: used to draw the edge without inner seams.
    var merged: IslandSilhouette {
        var copy = self
        copy.bubble = 0
        return copy
    }

    func bubbleCenter(in rect: CGRect) -> CGPoint {
        let r = bubbleDiameter / 2
        let travel = -r + (bubbleGap + 2 * r) * bubble
        return CGPoint(x: rect.maxX + travel, y: rect.minY + rowHeight / 2)
    }

    private func body(in rect: CGRect) -> Path {
        var path = Path()
        let right = CGVector(dx: 1, dy: 0), left = CGVector(dx: -1, dy: 0)
        let down = CGVector(dx: 0, dy: 1), up = CGVector(dx: 0, dy: -1)

        switch style {
        case .notch:
            let t = min(max(0, topRadius), rect.height / 2)
            let budget = min(rect.width / 2, rect.height - t)
            // Concave fillet: the tangent is horizontal at the edge and vertical on the side.
            let k: CGFloat = 0.38
            path.move(to: CGPoint(x: rect.minX - t, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX + t, y: rect.minY))
            path.addCurve(
                to: CGPoint(x: rect.maxX, y: rect.minY + t),
                control1: CGPoint(x: rect.maxX + t * k, y: rect.minY),
                control2: CGPoint(x: rect.maxX, y: rect.minY + t * k)
            )
            path.addSmoothCorner(at: CGPoint(x: rect.maxX, y: rect.maxY), entering: down, leaving: left, radius: bottomRadius, budget: budget)
            path.addSmoothCorner(at: CGPoint(x: rect.minX, y: rect.maxY), entering: left, leaving: up, radius: bottomRadius, budget: budget)
            path.addLine(to: CGPoint(x: rect.minX, y: rect.minY + t))
            path.addCurve(
                to: CGPoint(x: rect.minX - t, y: rect.minY),
                control1: CGPoint(x: rect.minX, y: rect.minY + t * k),
                control2: CGPoint(x: rect.minX - t * k, y: rect.minY)
            )
            path.closeSubpath()

        case .floating:
            let budget = min(rect.width, rect.height) / 2
            path.move(to: CGPoint(x: rect.midX, y: rect.minY))
            path.addSmoothCorner(at: CGPoint(x: rect.maxX, y: rect.minY), entering: right, leaving: down, radius: topRadius, budget: budget)
            path.addSmoothCorner(at: CGPoint(x: rect.maxX, y: rect.maxY), entering: down, leaving: left, radius: bottomRadius, budget: budget)
            path.addSmoothCorner(at: CGPoint(x: rect.minX, y: rect.maxY), entering: left, leaving: up, radius: bottomRadius, budget: budget)
            path.addSmoothCorner(at: CGPoint(x: rect.minX, y: rect.minY), entering: up, leaving: right, radius: topRadius, budget: budget)
            path.closeSubpath()
        }
        return path
    }

    static func smoothstep(_ a: CGFloat, _ b: CGFloat, _ x: CGFloat) -> CGFloat {
        let t = min(1, max(0, (x - a) / (b - a)))
        return t * t * (3 - 2 * t)
    }
}

// MARK: - Liquid bridge

/// The meniscus that joins the island's body and its droplet.
/// It's a distance field with a smooth minimum, whose outline is extracted with marching squares:
/// the result is a vector path, crisp at any scale and identical in the app and in the film.
enum LiquidBridge {
    static func path(
        body: CGRect,
        topRadius: CGFloat,
        bottomRadius: CGFloat,
        center: CGPoint,
        radius: CGFloat,
        blend k: CGFloat
    ) -> Path {
        guard radius > 0.5 else { return Path() }

        // At rest the droplet is an exact circle.
        if k < 0.05 {
            return Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
        }

        func distance(_ x: CGFloat, _ y: CGFloat) -> CGFloat {
            let px = x - body.midX, py = y - body.midY
            let r = py < 0 ? topRadius : bottomRadius
            let qx = abs(px) - body.width / 2 + r, qy = abs(py) - body.height / 2 + r
            let box = min(max(qx, qy), 0) + hypot(max(qx, 0), max(qy, 0)) - r
            let circle = hypot(x - center.x, y - center.y) - radius
            let h = max(k - abs(box - circle), 0) / k
            let union = min(box, circle) - h * h * k * 0.25
            // The meniscus never rises above the island's height.
            return max(union, body.minY - y, y - body.maxY)
        }

        // A grid around the right side of the body.
        let step = max(0.5, body.height / 40)
        let reach = min(body.width / 2, max(bottomRadius, topRadius, radius) + k / 2)
        let origin = CGPoint(x: body.maxX - reach, y: body.minY - step * 1.5)
        let columns = Int(((center.x + radius + k / 4 + step * 2) - origin.x) / step) + 2
        let rows = Int((body.height + step * 3) / step) + 2
        guard columns > 2, rows > 2, columns < 600, rows < 600 else { return Path() }

        var field = [CGFloat](repeating: 1, count: columns * rows)
        for j in 0..<rows {
            // The first column stays "outside": it closes the outline within the body, which is already black.
            for i in 1..<columns {
                field[j * columns + i] = distance(origin.x + CGFloat(i) * step, origin.y + CGFloat(j) * step)
            }
        }

        var next = [Int32](repeating: -1, count: columns * rows * 2)
        var points = [CGPoint](repeating: .zero, count: columns * rows * 2)

        func crossing(_ i: Int, _ j: Int, vertical: Bool) -> Int {
            let key = (j * columns + i) * 2 + (vertical ? 1 : 0)
            let a = field[j * columns + i]
            let b = vertical ? field[(j + 1) * columns + i] : field[j * columns + i + 1]
            let t = a == b ? 0.5 : min(1, max(0, a / (a - b)))
            points[key] = CGPoint(
                x: origin.x + (CGFloat(i) + (vertical ? 0 : t)) * step,
                y: origin.y + (CGFloat(j) + (vertical ? t : 0)) * step
            )
            return key
        }

        for j in 0..<(rows - 1) {
            for i in 0..<(columns - 1) {
                var code = 0
                if field[j * columns + i] < 0 { code |= 1 }
                if field[j * columns + i + 1] < 0 { code |= 2 }
                if field[(j + 1) * columns + i + 1] < 0 { code |= 4 }
                if field[(j + 1) * columns + i] < 0 { code |= 8 }
                guard code != 0, code != 15 else { continue }

                func top() -> Int { crossing(i, j, vertical: false) }
                func bottom() -> Int { crossing(i, j + 1, vertical: false) }
                func left() -> Int { crossing(i, j, vertical: true) }
                func right() -> Int { crossing(i + 1, j, vertical: true) }
                func link(_ a: Int, _ b: Int) { next[a] = Int32(b) }

                // The inside always stays on the right: same winding as the body, no holes.
                switch code {
                case 1: link(top(), left())
                case 2: link(right(), top())
                case 3: link(right(), left())
                case 4: link(bottom(), right())
                case 5: link(top(), left()); link(bottom(), right())
                case 6: link(bottom(), top())
                case 7: link(bottom(), left())
                case 8: link(left(), bottom())
                case 9: link(top(), bottom())
                case 10: link(right(), top()); link(left(), bottom())
                case 11: link(right(), bottom())
                case 12: link(left(), right())
                case 13: link(top(), right())
                default: link(left(), top())
                }
            }
        }

        var path = Path()
        for first in next.indices where next[first] >= 0 {
            var loop: [CGPoint] = []
            var current = first
            while next[current] >= 0 {
                loop.append(points[current])
                let following = Int(next[current])
                next[current] = -1
                current = following
            }
            if loop.count > 2 {
                path.addLines(loop)
                path.closeSubpath()
            }
        }
        return path
    }
}
