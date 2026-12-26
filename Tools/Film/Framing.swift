import CoreGraphics
import simd

extension Point3 {
    /// A direction seen from the display: degrees to the right and upwards.
    static func toward(_ yaw: Double, _ pitch: Double) -> Point3 {
        let a = yaw * .pi / 180, b = pitch * .pi / 180
        return Point3(sin(a) * cos(b), sin(b), cos(a) * cos(b))
    }
}

extension Camera {
    /// Stands in a direction and steps back until some points fill an area of the frame (0…1 from the top left corner).
    /// The lens shifts instead of turning, as in product photography.
    static func framing(
        _ points: [Point3], around center: Point3, from direction: Point3, up vertical: Point3 = Point3(0, 1, 0), in area: CGRect,
        angle: Double, aperture: Double, sharp: Point3?, lean: Double, aspect: Double = 16.0 / 9
    ) -> Camera {
        let away = normalize(direction), lens = tan(angle * .pi / 360)
        let right = normalize(cross(-away, vertical)), up = cross(right, -away)
        var camera = Camera(eye: center, target: center, up: vertical, angle: angle, aperture: aperture, sharp: sharp, lean: lean)
        var near = 20.0, far = 20_000.0
        for _ in 0..<50 {
            let distance = (near + far) / 2, eye = center + away * distance
            var low = SIMD2(Double.infinity, .infinity), high = -low, isTooClose = false
            for point in points {
                let p = point - eye, depth = dot(p, -away)
                if depth < 1 { isTooClose = true; break }
                let seen = SIMD2(dot(p, right), dot(p, up)) / (depth * lens)
                low = min(low, seen)
                high = max(high, seen)
            }
            if isTooClose || high.x - low.x > area.width * 2 * aspect || high.y - low.y > area.height * 2 { near = distance; continue }
            far = distance
            camera.eye = eye
            camera.shift = (low + high) / 2 - SIMD2((area.midX * 2 - 1) * aspect, 1 - area.midY * 2)
        }
        return camera
    }

    /// The same for a rectangle of the display, in points with y down.
    static func framing(_ subject: CGRect, from direction: Point3, in area: CGRect, angle: Double = 30, aperture: Double = 9, sharp: Point3? = nil, lean: Double = 0.3, aspect: Double = 16.0 / 9) -> Camera {
        let corners = [(subject.minX, subject.minY), (subject.maxX, subject.minY), (subject.minX, subject.maxY), (subject.maxX, subject.maxY)]
        return framing(
            corners.map { Point3($0.0, -$0.1, 0) }, around: Point3(subject.midX, -subject.midY, 0), from: direction, in: area,
            angle: angle, aperture: aperture, sharp: sharp, lean: lean, aspect: aspect)
    }

    static func mix(_ a: Camera, _ b: Camera, _ x: Double) -> Camera {
        Camera(
            eye: Ease.mix(a.eye, b.eye, x), target: Ease.mix(a.target, b.target, x), up: Ease.mix(a.up, b.up, x), angle: Ease.mix(a.angle, b.angle, x),
            aperture: Ease.mix(a.aperture, b.aperture, x), sharp: Ease.mix(a.sharp ?? a.target, b.sharp ?? b.target, x), lean: Ease.mix(a.lean, b.lean, x), shift: a.shift + (b.shift - a.shift) * x)
    }
}

extension Lamp {
    /// A softbox placed where its reflection in the glass shows up at `spot`, as seen from `eye`.
    static func reflected(at spot: Point3, from eye: Point3, distance: Double = 900, width: Double, height: Double, roll: Double = 0, color: Point3, softness: Double = 1) -> Lamp {
        let d = normalize(spot - eye)
        return Lamp(at: spot + Point3(d.x, d.y, -d.z) * distance, aim: spot, width: width, height: height, roll: roll, color: color, softness: softness)
    }

    /// The light behind the lid: it draws its edge.
    static func edge(_ strength: Double = 9, x: Double = 0) -> Lamp {
        Lamp(at: Point3(x, 760, -330), aim: Point3(0, 25, -11), width: 1700, height: 260, color: Direction.cool * strength)
    }
}

/// The laptop's base has its own axes: x, height above the keyboard, distance from the hinge.
enum Desk {
    private static let opening = 1.902
    static let up = Point3(0, sin(opening), -cos(opening))
    static func point(_ x: Double, _ height: Double, _ depth: Double) -> Point3 {
        Point3(x, -1070 + height * sin(opening) + depth * cos(opening), -10 - height * cos(opening) + depth * sin(opening))
    }

    /// The corners of the whole laptop.
    static let outline: [Point3] = [-782.0, 782].flatMap { x in [Point3(x, 25, -11), Point3(x, -1070, -11), point(x, 0, 1092), point(x, -56, 1092)] }

    /// A direction seen from the laptop: degrees to the right and above the table.
    static func toward(_ yaw: Double, _ pitch: Double) -> Point3 {
        let d = Point3.toward(yaw, pitch)
        return point(d.x, d.y, d.z) - point(0, 0, 0)
    }
}
