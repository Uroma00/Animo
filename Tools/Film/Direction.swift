import simd
import SwiftUI

/// One continuous take: what the island does, where the camera goes, how the set is lit.
struct Shot {
    var start: Double
    var end: Double
    var performance: Performance?
    /// Interface pixels per point: closer shots need more.
    var scale = 6.0
    var camera: (Double) -> Camera
    var set: (Double) -> SetState
}

/// Words over the picture, in the coordinates of a 1920 × 1080 page.
struct Caption {
    var text: String
    var enter: Double
    var exit: Double
    var size = 104.0
    var y = 872.0
    var opacity = 1.0
    var weight = Font.Weight.semibold
    var isQuick = false
    /// How much the picture darkens behind the words.
    var shade = 0.45

    var leave: Double { isQuick ? 0.10 : 0.26 }
}

/// The film, shot by shot.
final class Direction {
    static let cool = Point3(0.86, 0.93, 1.0), warm = Point3(1.0, 0.90, 0.80)

    // The cuts, on the beat.
    static let wake = Beat.at(2), song = Beat.at(3), day = Beat.at(3, 2), split = Beat.at(4), countdown = Beat.at(4, 2)
    static let alerts = Beat.at(5), files = Beat.at(6), controls = Beat.at(7), away = Beat.at(8), dive = Beat.at(9, 3)
    static let name = Beat.at(10), alight = Beat.at(10, 2), duration = Beat.at(12, 2)

    private(set) var shots: [Shot] = []
    let captions: [Caption] = [
        Caption(text: "The notch on your Mac", enter: 0.5, exit: wake - 0.28),
        Caption(text: "comes alive.", enter: wake + 0.02, exit: song - 0.27, size: 132),
        Caption(text: "Music.", enter: song + 0.06, exit: day - 0.08, isQuick: true),
        Caption(text: "Your day.", enter: day + 0.02, exit: split - 0.08, isQuick: true),
        Caption(text: "Timers.", enter: split + 0.06, exit: alerts - 0.08, isQuick: true),
        Caption(text: "Files.", enter: files + 0.06, exit: controls - 0.08, isQuick: true),
        Caption(text: "Controls.", enter: controls + 0.06, exit: away - 0.08, isQuick: true),
        Caption(text: "Always there. Never in the way.", enter: away + 1.25, exit: dive - 0.22, size: 72, y: 968, shade: 0),
        Caption(text: Brand.tagline, enter: name + 2.0, exit: .infinity, size: 60, y: 690, weight: .medium, shade: 0),
        Caption(text: "Free and open source", enter: name + 3.0, exit: .infinity, size: 32, y: 772, opacity: 0.60, weight: .medium, shade: 0),
    ]

    init() {
        shots = [
            notch(), wakeUp(), songPage(), dayPage(), droplet(), timerPage(),
            alert(0, .charging(percent: 82, full: false), yaw: -16, pitch: -20, glint: -0.02),
            alert(1, .device(name: "Studio Headphones", symbol: "headphones", battery: 86), yaw: 30, pitch: -16, glint: 0.18),
            alert(2, .volume(level: 0.25, muted: false), yaw: 38, pitch: -18, glint: -0.10, part: CGRect(x: 0.42, y: 0, width: 0.58, height: 1)),
            alert(3, .unlocked, yaw: -36, pitch: -16, glint: 0.06, part: CGRect(x: 0, y: 0, width: 0.56, height: 1)),
            fileDrop(), controlsPage(), pullBack(), finale(),
        ]
    }

    /// What the music follows.
    static let cues = Cues(
        beat: Beat.length, light: 0.0...3.5, words: 0.5, wake: wake, cuts: [day, split, countdown, files, controls], opens: [song, countdown, files + 0.70],
        droplet: split + 0.14, alerts: (0..<4).map { alerts + Double($0) * Beat.length }, volume: [alerts + 2 * Beat.length + 0.08, alerts + 2 * Beat.length + 0.24],
        files: files, lands: lands, switches: switches, away: away, closes: away + 1.5, dive: dive, name: name, alight: alight, tagline: name + 2, last: name + 3)
    static let lands = (0..<3).map { files + 0.98 + Double($0) * 0.10 }, switches = [0.50, 0.75, 1.00].map { controls + $0 }

    func shot(at time: Double) -> Shot { shots.last { time >= $0.start - 0.0001 } ?? shots[0] }

    /// Where the interface stays when there are words under it.
    private static let overWords = CGRect(x: 0.05, y: 0.06, width: 0.90, height: 0.64)

    /// Every cut arrives with momentum, then settles into a slow drift.
    private static func land(_ t: Double, _ start: Double, _ end: Double, kick: Double = 0.55) -> Double {
        kick * (1 - exp(-max(0, t - start) / 0.13)) + (1 - kick) * Ease.ramp(t, start, end)
    }

    private static func music() -> AppState { Performance.state { DemoContent.play(on: $0) } }
    private static func hold(_ app: AppState, since start: Double, at t: Double) {
        app.music.update(track: DemoContent.track, isPlaying: true, elapsed: 82 + t - start, timestamp: .now, rate: 1)
    }

    /// The usual set: glass, a strip of light crossing it, a rim behind.
    private static func light(_ camera: Camera, at spot: Point3, width: Double = 330, roll: Double, color: Point3 = cool * 2.1, time: Double) -> SetState {
        var s = SetState()
        s.lamps = [.reflected(at: spot, from: camera.eye, width: width, height: 1300, roll: roll, color: color), .edge()]
        s.wave.time = time
        return s
    }

    // MARK: 1. The notch

    private func notch() -> Shot {
        let start = 0.0, end = Self.wake
        func eye(_ t: Double) -> Point3 { Ease.mix(Point3(-210, 95, 330), Point3(-120, 62, 300), Ease.ramp(t, start, end)) }
        return Shot(
            start: start, end: end, performance: Performance(), scale: 8,
            camera: { t in Camera(eye: eye(t), target: Point3(4, -34, 0), angle: 25, aperture: 7, sharp: Point3(-20, -20, 0)) },
            set: { t in
                var s = SetState()
                let p = Ease.ramp(t, start - 0.9, end)
                s.lamps = [
                    .reflected(at: Point3(Ease.mix(-300, 300, p), -30, 0), from: eye(t), width: 330, height: 1900, roll: 0.42, color: Self.cool * 6.5),
                    .edge(),
                ]
                s.wave = (time: t, front: 0, rest: 0.02 + 0.13 * Ease.smooth(Ease.ramp(t, 0.6, 3.6)), crest: 0)
                return s
            })
    }

    // MARK: 2. It wakes up

    private func wakeUp() -> Shot {
        let start = Self.wake, end = Self.song, performance = Performance()
        performance.cue(Self.music(), at: start)
        func recoil(_ t: Double) -> Double { 1 - exp(-(t - start) / 0.42) + 0.10 * (t - start) / (end - start) }
        func eye(_ t: Double) -> Point3 { Ease.mix(Point3(0, -70, 330), Point3(0, -150, 830), recoil(t)) }
        return Shot(
            start: start, end: end, performance: performance, scale: 8,
            camera: { t in Camera(eye: eye(t), target: Ease.mix(Point3(0, -26, 0), Point3(0, -108, 0), recoil(t)), angle: 27, aperture: 8, sharp: Point3(0, -16, 0)) },
            set: { t in
                var s = SetState()
                let x = max(0, t - start)
                s.lamps = [.reflected(at: Point3(430, 90, 0), from: eye(t), width: 700, height: 900, roll: -0.4, color: Self.cool * 2.2), .edge()]
                s.wave = (time: t, front: 1500 * pow(x, 0.9), rest: 0.15 + 0.85 * Ease.smooth(Ease.ramp(x, 0.9, 1.6)), crest: 1.1 * exp(-x / 0.45))
                return s
            })
    }

    // MARK: 3. Today

    private func songPage() -> Shot {
        let start = Self.song, end = Self.day
        let music = Self.music(), home = Performance.state { DemoContent.play(on: $0); DemoContent.agenda(on: $0); $0.island.open(.home) }
        let performance = Performance(start: music.island.layout)
        performance.cue(music, at: start - 1)
        performance.cue(home, at: start)
        performance.update = { Self.hold(home, since: start, at: $0) }
        let subject = CGRect(x: -312, y: -6, width: 372, height: 196)
        let a = Camera.framing(subject, from: .toward(-40, -20), in: Self.overWords), b = Camera.framing(subject.insetBy(dx: 6, dy: 3), from: .toward(-29, -23), in: Self.overWords)
        func camera(_ t: Double) -> Camera { .mix(a, b, Self.land(t, start, end)) }
        return Shot(
            start: start, end: end, performance: performance, camera: camera,
            set: { t in Self.light(camera(t), at: Point3(Ease.mix(-190, 235, Self.land(t, start, end)), 30, 0), roll: 0.5, time: t) })
    }

    private func dayPage() -> Shot {
        let start = Self.day, end = Self.split
        let home = Performance.state { DemoContent.play(on: $0); DemoContent.agenda(on: $0); $0.island.open(.home) }
        let performance = Performance(start: home.island.layout)
        performance.cue(home, at: start - 2)
        performance.update = { Self.hold(home, since: start - 1, at: $0) }
        let subject = CGRect(x: 30, y: 6, width: 282, height: 184)
        let a = Camera.framing(subject, from: .toward(40, -14), in: Self.overWords), b = Camera.framing(subject.insetBy(dx: 5, dy: 3), from: .toward(30, -18), in: Self.overWords)
        func camera(_ t: Double) -> Camera { .mix(a, b, Self.land(t, start, end)) }
        return Shot(
            start: start, end: end, performance: performance, camera: camera,
            set: { t in Self.light(camera(t), at: Point3(Ease.mix(200, -135, Self.land(t, start, end)), 30, 0), roll: -0.5, time: t) })
    }

    // MARK: 4. Timers

    private func droplet() -> Shot {
        let start = Self.split, end = Self.countdown
        let music = Self.music(), pair = Performance.state { DemoContent.play(on: $0); $0.timer.freeze(total: 1500, left: 1180) }
        let performance = Performance(start: music.island.layout)
        performance.cue(music, at: start - 1)
        performance.cue(pair, at: start + 0.12)
        performance.update = { t in pair.timer.freeze(total: 1500, left: 1180 - max(0, t - start)) }
        let subject = CGRect(x: 40, y: -26, width: 164, height: 74), area = CGRect(x: 0.05, y: 0.06, width: 0.90, height: 0.60)
        let a = Camera.framing(subject, from: .toward(44, -20), in: area, angle: 24, sharp: Point3(140, -16, 0)), b = Camera.framing(subject, from: .toward(34, -24), in: area, angle: 24, sharp: Point3(140, -16, 0))
        func camera(_ t: Double) -> Camera { .mix(a, b, Self.land(t, start, end)) }
        return Shot(
            start: start, end: end, performance: performance, scale: 8, camera: camera,
            set: { t in Self.light(camera(t), at: Point3(Ease.mix(170, 20, Self.land(t, start, end)), 20, 0), width: 280, roll: -0.5, time: t + 5) })
    }

    private func timerPage() -> Shot {
        let start = Self.countdown, end = Self.alerts
        let running = Performance.state { DemoContent.agenda(on: $0); $0.timer.freeze(total: 1500, left: 1179.5); $0.island.open(.timer) }
        let performance = Performance()
        performance.cue(running, at: start - 0.10)
        performance.update = { t in running.timer.freeze(total: 1500, left: 1179.5 - max(0, t - start)) }
        let subject = CGRect(x: -96, y: 0, width: 342, height: 190)
        let a = Camera.framing(subject, from: .toward(-38, -20), in: Self.overWords, sharp: Point3(130, -100, 0)), b = Camera.framing(subject.insetBy(dx: 6, dy: 3), from: .toward(-28, -24), in: Self.overWords, sharp: Point3(130, -100, 0))
        func camera(_ t: Double) -> Camera { .mix(a, b, Self.land(t, start, end)) }
        return Shot(
            start: start, end: end, performance: performance, camera: camera,
            set: { t in Self.light(camera(t), at: Point3(Ease.mix(-260, -5, Self.land(t, start, end)), 40, 0), roll: 0.5, color: Self.warm * 2.1, time: t + 8) })
    }

    // MARK: 5. Alerts, one per beat

    /// `part` is the piece of the island to look at and `glint` where the light rests on the glass, as fractions of its size.
    private func alert(_ index: Int, _ kind: IslandAlert.Kind, yaw: Double, pitch: Double, glint: Double, part: CGRect = CGRect(x: 0, y: 0, width: 1, height: 1)) -> Shot {
        let start = Self.alerts + Double(index) * Beat.length, end = start + Beat.length
        let app = Performance.state { $0.island.present(kind) }, performance = Performance(), size = app.island.layout.size
        performance.cue(app, at: start - 0.15)
        performance.update = { t in
            guard case .volume = kind else { return }
            var level = SpringTrack(0.25)
            level.go(to: 0.50, at: start + 0.08, Spring(duration: 0.2, bounce: 0))
            level.go(to: 0.75, at: start + 0.24, Spring(duration: 0.2, bounce: 0))
            app.island.present(.volume(level: level.value(at: t), muted: false))
        }
        let subject = CGRect(x: (part.minX - 0.5) * size.width, y: part.minY * size.height, width: part.width * size.width, height: part.height * size.height).insetBy(dx: -8, dy: -4)
        let area = CGRect(x: 0.08, y: 0.20, width: 0.84, height: 0.56), side = yaw < 0 ? -1.0 : 1.0
        let a = Camera.framing(subject, from: .toward(yaw, pitch), in: area, angle: 26), b = Camera.framing(subject.insetBy(dx: 5, dy: 2), from: .toward(yaw - side * 7, pitch - 2), in: area, angle: 26)
        func camera(_ t: Double) -> Camera { .mix(a, b, Self.land(t, start, end)) }
        return Shot(
            start: start, end: end, performance: performance, scale: 7, camera: camera,
            set: { t in Self.light(camera(t), at: Point3((glint + side * 0.35 * (1 - Self.land(t, start, end))) * size.width, 30, 0), width: 280, roll: -side * 0.5, time: t + 14 + Double(index) * 7) })
    }

    // MARK: 6. Files

    private func fileDrop() -> Shot {
        let start = Self.files, end = Self.controls, ids = Props.files.map { _ in UUID() }
        func items(_ landed: Int) -> [ShelfStore.Item] {
            Props.files.enumerated().map { index, file in
                ShelfStore.Item(id: ids[index], url: URL(fileURLWithPath: "/" + file.name), thumbnail: index < landed ? file.image : Props.blank)
            }
        }
        let prompt = Performance.state { $0.shelf.isTargeted = true; $0.island.setDropTarget(true) }
        let tray = Performance.state { $0.shelf.restore(items(0)); $0.island.open(.tray) }
        let lands = Self.lands
        let performance = Performance()
        performance.cue(prompt, at: start - 0.05)
        performance.cue(tray, at: start + 0.70)
        performance.update = { t in tray.shelf.restore(items(lands.filter { t >= $0 }.count)) }
        let a = Camera.framing(CGRect(x: -228, y: -10, width: 456, height: 190), from: .toward(-22, -34), in: Self.overWords, aperture: 13)
        let b = Camera.framing(CGRect(x: -232, y: 0, width: 372, height: 178), from: .toward(8, -24), in: Self.overWords, aperture: 13)
        func camera(_ t: Double) -> Camera { .mix(a, b, Ease.smooth(Ease.ramp(t, start - 0.2, end + 0.1))) }
        return Shot(
            start: start, end: end, performance: performance, camera: camera,
            set: { t in
                var s = Self.light(camera(t), at: Point3(-250, 60, 0), width: 420, roll: 0.5, time: t + 28)
                s.cards = Props.files.indices.compactMap { index in Self.flight(index, from: start - 0.25 + Double(index) * 0.10, to: lands[index], at: t) }
                return s
            })
    }

    /// Where a file lands in the tray, in points from the top center of the display.
    private static func slot(_ index: Int) -> Point3 { Point3(-123 + Double(index) * 82, -91.5, 0.4) }

    /// A file flies in from beside the camera, turning, and lies down in its place.
    private static func flight(_ index: Int, from start: Double, to end: Double, at t: Double) -> Card? {
        guard t < end else { return nil }
        let origin = [Point3(-330, -420, 330), Point3(60, -520, 380), Point3(390, -360, 300)][index]
        func center(_ t: Double) -> Point3 {
            let p = Ease.ramp(t, start, end)
            return Ease.mix(origin, slot(index), Ease.smooth(p)) + Point3(0, -40, 90) * sin(p * .pi)
        }
        let glide = Ease.smooth(Ease.ramp(t, start, end))
        let turn = (1 - glide) * [0.9, -0.7, -1.0][index], tilt = (1 - glide) * [0.6, 0.8, 0.5][index]
        let size = Props.files[index].size
        let u = Point3(cos(turn), sin(turn) * 0.4, sin(turn) * 0.9), n = normalize(Point3(-u.z, sin(tilt), cos(tilt) * u.x))
        let x = normalize(u), y = normalize(cross(n, x))
        return Card(
            center: center(t), u: x * size.width / 2, v: y * size.height / 2, picture: index, corner: 6,
            drift: center(t + Film.shutter / 2) - center(t - Film.shutter / 2), shine: Ease.smooth(Ease.ramp(t, end - 0.25, end)))
    }

    // MARK: 7. Controls

    private func controlsPage() -> Shot {
        let start = Self.controls, end = Self.away
        func state(awake: Bool, muted: Bool, dark: Bool) -> AppState {
            Performance.state { $0.controls.isAwake = awake; $0.audio.isInputMuted = muted; $0.controls.isDark = dark; $0.island.open(.controls) }
        }
        let base = state(awake: false, muted: false, dark: false)
        let performance = Performance()
        performance.cue(base, at: start - 0.10)
        performance.steps = [
            (state(awake: true, muted: false, dark: false), Self.switches[0]),
            (state(awake: true, muted: true, dark: false), Self.switches[1]),
            (state(awake: true, muted: true, dark: true), Self.switches[2]),
        ]
        performance.update = { t in
            let fill = Ease.out(Ease.ramp(t, start + 0.15, start + 1.3))
            for app in [base] + performance.steps.map(\.app) {
                app.stats.cpu = 0.23 * fill
                app.stats.memory = 0.58 * fill
                app.stats.disk = 0.41 * fill
                app.stats.download = 4_200_000 * (0.8 + 0.2 * fill)
                app.stats.upload = 320_000
            }
        }
        let subject = CGRect(x: -298, y: 8, width: 372, height: 200)
        let a = Camera.framing(subject, from: .toward(-42, -18), in: Self.overWords, sharp: Point3(-150, -90, 0)), b = Camera.framing(subject.insetBy(dx: 8, dy: 4), from: .toward(-24, -24), in: Self.overWords, sharp: Point3(-130, -90, 0))
        func camera(_ t: Double) -> Camera { .mix(a, b, Self.land(t, start, end, kick: 0.35)) }
        return Shot(
            start: start, end: end, performance: performance, camera: camera,
            set: { t in Self.light(camera(t), at: Point3(Ease.mix(-330, 215, Self.land(t, start, end)), 60, 0), roll: 0.5, time: t + 40) })
    }

    // MARK: 8. The whole Mac

    private func pullBack() -> Shot {
        let start = Self.away, end = Self.name
        let music = Self.music(), home = Performance.state { DemoContent.play(on: $0); DemoContent.agenda(on: $0); $0.island.open(.home) }
        let pair = Performance.state { DemoContent.play(on: $0); $0.timer.freeze(total: 1500, left: 1140) }
        let performance = Performance(start: home.island.layout)
        performance.cue(home, at: start - 1)
        performance.cue(pair, at: start + 1.5)
        performance.cue(music, at: end - 0.5)
        performance.update = { t in Self.hold(home, since: start, at: t); pair.timer.freeze(total: 1500, left: 1140 - max(0, t - start)) }
        let close = Camera.framing(CGRect(x: -312, y: -20, width: 624, height: 230), from: .toward(-14, -14), in: CGRect(x: 0.03, y: 0.05, width: 0.94, height: 0.75), angle: 27, aperture: 11, lean: 0)
        let frame = CGRect(x: 0.16, y: 0.09, width: 0.68, height: 0.67)
        func wide(_ yaw: Double, _ pitch: Double) -> Camera {
            .framing(Desk.outline, around: Desk.point(0, 300, 300), from: Desk.toward(yaw, pitch), up: Desk.up, in: frame, angle: 24, aperture: 14, sharp: Point3(0, -200, 0), lean: 0)
        }
        let far = [wide(-24, 15), wide(-15, 12)]
        let inside = Camera(eye: Point3(-45, -16, 50), target: Point3(-45, -16, 0), up: Desk.up, angle: 24, aperture: 1, sharp: Point3(-45, -16, 0))
        func camera(_ t: Double) -> Camera {
            let whole = Camera.mix(far[0], far[1], Ease.ramp(t, start, Self.dive + 0.4))
            // Distance grows by the same factor at every instant: that's how a pull-back feels even.
            let out = Ease.smooth(pow(Ease.ramp(t, start - 0.15, start + 2.5), 0.75)), near = length(close.eye - close.target), away = length(whole.eye - whole.target)
            let p = (near * pow(away / near, out) - near) / (away - near)
            var result = Camera.mix(close, whole, p)
            guard t > Self.dive - 0.1 else { return result }
            // Then a dive into the black of the notch, even too: first it's centered, then it's everything.
            let deep = length(inside.eye - inside.target), depth = away * pow(deep / away, pow(Ease.ramp(t, Self.dive - 0.05, end - 0.05), 1.7))
            let aim = Ease.smooth(Ease.ramp(t, Self.dive - 0.1, Self.dive + 0.34)), before = result
            result = .mix(before, inside, (away - depth) / (away - deep))
            result.target = Ease.mix(before.target, inside.target, aim)
            result.shift = before.shift * (1 - aim)
            return result
        }
        return Shot(
            start: start, end: end, performance: performance, scale: 5, camera: camera,
            set: { t in
                var s = SetState()
                s.objects = [.lid, .base, .floor]
                s.lamps = Self.stage
                s.floorDiffuse = 0.022
                s.wallpaper = 1.2
                s.backlight = 0.55 * Ease.smooth(Ease.ramp(t, start + 0.5, start + 1.9))
                s.bounces = 4
                s.wave.time = t + 21
                return s
            })
    }

    /// Two walls of light beside the laptop, one above and behind: its edges come out of the dark.
    private static let stage = [
        Lamp(at: Desk.point(-1900, 500, -700), aim: Desk.point(-700, 300, 200), width: 700, height: 1500, color: cool * 24, lightsFloor: false),
        Lamp(at: Desk.point(2000, 700, -1300), aim: Desk.point(700, 400, 100), width: 700, height: 1500, color: cool * 13, lightsFloor: false),
        Lamp(at: Desk.point(0, 3000, -1200), aim: Desk.point(0, 0, 700), width: 2800, height: 1600, color: cool * 14),
    ]

    // MARK: 9. The name

    private func finale() -> Shot {
        let start = Self.name, end = Self.duration + 1
        let font = NSFont.systemFont(ofSize: 200, weight: .semibold), size = Props.letteringSize, dot = Wordmark.dot(size: 200)
        let top = 42 + font.ascender, word = CGRect(x: -size.width / 2, y: top, width: size.width, height: size.height)
        let fly = Spring(duration: 0.70, bounce: 0.22)
        func track(_ from: Double, _ to: Double) -> SpringTrack {
            var track = SpringTrack(from)
            track.go(to: to, at: Self.alight, fly)
            return track
        }
        let x = track(0, word.minX + dot.midX), y = track(118, top - dot.midY), width = track(150, dot.width / 2), height = track(50, dot.height / 2)
        return Shot(
            start: start, end: end, performance: nil,
            camera: { t in
                let p = Ease.smooth(Ease.ramp(t, Self.alight - 0.2, Self.alight + 1.6)), drift = Ease.ramp(t, start, end)
                return Camera(
                    eye: Ease.mix(Point3(-120, 150, 820), Point3(0, 118, 1540), p) + Point3(40, 0, -60) * drift, target: Ease.mix(Point3(0, 92, 0), Point3(0, 44, 0), p),
                    angle: 26, aperture: 8, sharp: Point3(0, 100, 0))
            },
            set: { t in
                var s = SetState()
                s.objects = [.pill, .word, .water]
                let on = Ease.smooth(Ease.ramp(t, Self.alight - 0.05, Self.alight + 0.35)), sweep = Ease.smooth(Ease.ramp(t, start - 0.3, Self.alight + 0.2))
                s.lamps = [
                    Lamp(at: Point3(Ease.mix(-900, 500, sweep), 620, -260), aim: Point3(0, 120, 0), width: 900, height: 240, color: Self.cool * 11 * (1 - on)),
                    Lamp(at: Point3(700, 300, 500), aim: Point3(0, 110, 0), width: 260, height: 700, color: Self.cool * 1.6 * (1 - on)),
                    // The same strip of light that crossed the notch at the beginning.
                    .reflected(at: Point3(Ease.mix(-260, 200, sweep), 118, 34), from: Point3(-110, 145, 830), width: 190, height: 1300, roll: 0.42, color: Self.cool * 4.5 * (1 - on)),
                ]
                let spread = 1.9 * Ease.out(Ease.ramp(t, Self.alight - 0.04, Self.alight + 0.26))
                s.pill = (x.value(at: t), y.value(at: t), width.value(at: t), height.value(at: t), 0, min(height.value(at: t), 34), 1.35, spread)
                s.word = word
                s.wordGlow = 1.35
                s.wordOrigin = dot.midX / size.width
                s.wordSpread = 0.85 * Ease.out(Ease.ramp(t, Self.alight + 0.26, Self.alight + 1.10))
                s.floorRoughness = 0.11
                s.floorReflectance = 0.06
                s.floorDiffuse = 0
                s.rippleHeight = 0.020
                s.ripples = [Ripple(x: 0, z: 0, age: t - start, strength: 1), Ripple(x: x.value(at: t), z: 0, age: t - Self.alight - 0.12, strength: 0.9)]
                // The water calms down and lets the words speak.
                s.mirror = 0.40 * (1 - Ease.smooth(Ease.ramp(t, Self.alight + 0.5, start + 2.4)))
                s.ambient = Point3(0.0010, 0.0011, 0.0016)
                s.bounces = 4
                s.fade = 1 - Ease.smooth(Ease.ramp(t, Self.duration - 0.45, Self.duration - 0.04))
                return s
            })
    }

    // MARK: Stills

    /// The pictures of the README: same set, no words, and the camera holds its breath. Two by one.
    static let stills = ["hero", "music", "today", "timer", "files", "controls", "alerts"]

    func still(_ name: String) -> (shot: Shot, time: Double)? {
        switch name {
        case "hero": (poster(), 0)
        case "music": (songPage(), Self.song + 0.80)
        case "today": (dayPage(), Self.day + 0.80)
        case "timer": (timerPage(), Self.countdown + 0.75)
        case "files": (fileDrop(), Self.files + 1.75)
        case "controls": (controlsPage(), Self.controls + 1.60)
        case "alerts": (shot(at: Self.alerts + 0.92), Self.alerts + 0.92)
        default: nil
        }
    }

    private func poster() -> Shot {
        let home = Performance.state { DemoContent.play(on: $0); DemoContent.agenda(on: $0); $0.island.open(.home) }
        let camera = Camera.framing(
            CGRect(x: -790, y: -26, width: 1580, height: 560), from: .toward(-20, -5), in: CGRect(x: 0.05, y: 0.10, width: 0.90, height: 0.95),
            angle: 24, aperture: 12, sharp: Point3(0, -110, 0), lean: 0.6, aspect: 2)
        let performance = Performance(start: home.island.layout)
        performance.cue(home, at: -3)
        return Shot(
            start: 0, end: 1, performance: performance, scale: 5, camera: { _ in camera },
            set: { _ in
                var s = SetState()
                s.objects = [.lid, .base, .floor]
                s.lamps = Self.stage
                s.wallpaper = 1.2
                s.backlight = 0.55
                s.bounces = 4
                s.wave.time = 38
                return s
            })
    }
}
