import AppKit
import AVFoundation
import CoreVideo
import Metal
import SwiftUI

/// Shoots Animo's film. `Tools/film.sh` on its own lists what it can do.
@main
enum Film {
    static let fps = 24
    /// How long the shutter stays open: half a frame, as in cinema.
    static let shutter = 0.5 / Double(fps)

    static let usage = """
        Usage:
          Tools/film.sh render <folder> [samples]                    the whole film, in 4K, 1080p and 720p
          Tools/film.sh draft <file.mp4> [height] [samples]          the whole film, rough and quick
          Tools/film.sh still <seconds> <file.png> [height] [samples]
          Tools/film.sh sheet <file.png> <columns> <height> <samples> <seconds>…
          Tools/film.sh pictures <folder> [samples]                  the pictures in the README
          Tools/film.sh wallpaper <seconds> <file.png> [height]
          Tools/film.sh score <file.wav>
        """

    /// The command is missing something, or has a word where a number should be.
    struct Misunderstanding: Error {}

    static func main() {
        _ = NSApplication.shared
        setlinebuf(stdout)
        // What starts with a dash is for macOS, such as the language of the interface.
        let words = Array(CommandLine.arguments.dropFirst().prefix { !$0.hasPrefix("-") })

        func text(_ index: Int) throws -> String {
            guard words.indices.contains(index) else { throw Misunderstanding() }
            return words[index]
        }
        func number(_ index: Int, or fallback: Int? = nil) throws -> Int {
            if let fallback, index >= words.count { return fallback }
            guard let value = Int(try text(index)), value > 0 else { throw Misunderstanding() }
            return value
        }
        func seconds(_ index: Int) throws -> Double {
            guard let value = Double(try text(index)) else { throw Misunderstanding() }
            return value
        }

        do {
            switch words.first {
            case "render":
                let folder = try text(1), samples = try number(2, or: 512)
                try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
                try render([
                    Copy(path: folder + "/Animo-4K.mp4", height: 2160, codec: .hevc, bitrate: 50),
                    Copy(path: folder + "/Animo.mp4", height: 1080, codec: .h264, bitrate: 20),
                    Copy(path: folder + "/Animo-web.mp4", height: 1080, codec: .h264, bitrate: 8.6),
                    Copy(path: folder + "/Animo-small.mp4", height: 720, codec: .h264, bitrate: 2.7),
                ], height: 2160, samples: samples)
            case "draft":
                let height = try number(2, or: 540)
                try render([Copy(path: text(1), height: height, codec: .h264, bitrate: 12)], height: height, samples: number(3, or: 32))
            case "still":
                let height = try number(3, or: 1080)
                try write(Crew(width: height * 16 / 9, height: height).picture(at: seconds(1), samples: number(4, or: 64)), to: text(2))
            case "sheet":
                try sheet(to: text(1), columns: number(2), height: number(3), samples: number(4), times: words.indices.dropFirst(5).map(seconds))
            case "pictures":
                try pictures(to: text(1), samples: number(2, or: 512))
            case "wallpaper":
                let height = try number(3, or: 2234)
                try write(Crew(width: height * 3456 / 2234, height: height).wallpaper(at: seconds(1)), to: text(2))
            case "score":
                try Score(duration: Direction.duration, cues: Direction.cues).write(to: URL(fileURLWithPath: text(1)))
            default:
                throw Misunderstanding()
            }
        } catch is Misunderstanding {
            print(usage)
            exit(64)
        } catch {
            print("error: \(error)")
            exit(1)
        }
    }

    /// One of the files a take is printed on.
    struct Copy {
        var path: String
        var height: Int
        var codec: AVVideoCodecType
        var bitrate: Double
    }

    static func render(_ copies: [Copy], height: Int, samples: Int) throws {
        let began = Date.now, score = Score(duration: Direction.duration, cues: Direction.cues), crew = try Crew(width: height * 16 / 9, height: height)
        // Files grow somewhere else and take their place only when they're finished.
        let work = FileManager.default.temporaryDirectory.appending(path: "animo-film-\(ProcessInfo.processInfo.processIdentifier)")
        try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: work) }
        let files = copies.map { work.appending(path: URL(fileURLWithPath: $0.path).lastPathComponent) }
        let movies = try zip(copies, files).map { copy, file in
            try Movie(url: file, height: copy.height, codec: copy.codec, bitrate: copy.bitrate, fps: fps, title: "\(Brand.name) — \(Brand.tagline)", score: score, device: crew.studio.device)
        }
        let frames = Int((Direction.duration * Double(fps)).rounded())
        for frame in 0..<frames {
            try autoreleasepool {
                try crew.shoot(at: Double(frame) / Double(fps), samples: samples, seed: frame)
                for movie in movies { try movie.append(frame: frame) { try crew.studio.press(into: $0, frame: frame) } }
            }
            if (frame + 1) % fps == 0 { print("\((frame + 1) / fps) s of \(frames / fps), after \(Int(Date.now.timeIntervalSince(began))) s") }
        }
        for movie in movies { try movie.finish() }
        for (copy, file) in zip(copies, files) {
            let place = URL(fileURLWithPath: copy.path)
            _ = try? FileManager.default.removeItem(at: place)
            try FileManager.default.moveItem(at: file, to: place)
            print("done: \(place.lastPathComponent)")
        }
    }

    static func write(_ image: CGImage, to path: String) throws {
        let picture = NSBitmapImageRep(cgImage: image)
        let data = path.hasSuffix(".jpg") ? picture.representation(using: .jpeg, properties: [.compressionFactor: 0.88]) : picture.representation(using: .png, properties: [:])
        guard let data else { throw FilmError("can't write \(path)") }
        try data.write(to: URL(fileURLWithPath: path))
    }

    /// The stills of the README, two by one.
    static func pictures(to folder: String, samples: Int) throws {
        try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
        let wide = try Crew(width: 2400, height: 1200), film = try Crew(width: 1600, height: 900)
        for name in Direction.stills {
            let crew = name == "hero" ? wide : film
            guard let (shot, time) = crew.direction.still(name) else { continue }
            let picture = try crew.picture(of: shot, at: time, samples: samples)
            try write(picture.cropping(to: CGRect(x: 0, y: 0, width: picture.width, height: picture.width / 2))!, to: "\(folder)/\(name).jpg")
        }
    }

    static func sheet(to path: String, columns: Int, height: Int, samples: Int, times: [Double]) throws {
        let width = height * 16 / 9, crew = try Crew(width: width, height: height), rows = (times.count + columns - 1) / columns, gap = 6
        let context = CGContext(
            data: nil, width: columns * (width + gap) + gap, height: rows * (height + gap) + gap, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        context.setFillColor(CGColor(gray: 0.35, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: context.width, height: context.height))
        for (index, time) in times.enumerated() {
            let picture = try crew.picture(at: time, samples: samples)
            let frame = CGRect(x: gap + index % columns * (width + gap), y: gap + (rows - 1 - index / columns) * (height + gap), width: width, height: height)
            context.draw(picture, in: frame)
            let label = CTLineCreateWithAttributedString(NSAttributedString(
                string: String(format: "%.2f", time), attributes: [.font: NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .bold), .foregroundColor: NSColor.white]))
            context.textPosition = CGPoint(x: frame.minX + 6, y: frame.maxY - 16)
            CTLineDraw(label, context)
        }
        try write(context.makeImage()!, to: path)
    }
}

/// Studio and direction working together: ask for an instant, get the finished frame.
final class Crew {
    let studio: Studio
    let direction = Direction()

    init(width: Int, height: Int) throws {
        guard let shaders = ProcessInfo.processInfo.environment["FILM_SHADERS"] else { throw FilmError("FILM_SHADERS is not set") }
        studio = try Studio(
            width: width, height: height, shaders: URL(fileURLWithPath: shaders), deck: Props.deck, lettering: Props.lettering,
            cards: Props.files.compactMap { $0.image.cgImage(forProposedRect: nil, context: nil, hints: nil) })
    }

    func shoot(at time: Double, samples: Int, seed: Int) throws {
        let shot = direction.shot(at: time), close = min(time + Film.shutter, shot.end)
        var slices = 0
        if let performance = shot.performance {
            // As many slices as the outline needs not to leave separate ghosts behind.
            slices = min(Studio.maxSlices, max(2, Int((performance.travel(from: time, to: close) / 0.8).rounded(.up))))
            for slice in 0..<slices {
                let instant = time + (close - time) * (Double(slice) + 0.5) / Double(slices)
                autoreleasepool { studio.load(performance.view(at: instant), slice: slice, scale: shot.scale) }
            }
        }
        let state = shot.set(time + Film.shutter / 2)
        try studio.shoot(state, from: shot.camera(time), to: shot.camera(close), slices: slices, scale: shot.scale, samples: samples, seed: seed)
        let hasTitles = direction.captions.contains { Titles.isVisible($0, at: time) }
        if hasTitles { autoreleasepool { studio.loadTitle(Titles(captions: direction.captions, time: time)) } }
        try studio.develop(state, title: hasTitles ? 1 : 0, shade: Titles.shade(direction.captions, at: time))
    }

    /// A photograph: one instant, nothing moves, no words.
    func picture(of shot: Shot, at time: Double, samples: Int) throws -> CGImage {
        if let performance = shot.performance { autoreleasepool { studio.load(performance.view(at: time), slice: 0, scale: shot.scale) } }
        let state = shot.set(time), camera = shot.camera(time)
        try studio.shoot(state, from: camera, to: camera, slices: shot.performance == nil ? 0 : 1, scale: shot.scale, samples: samples, seed: 0)
        try studio.develop(state, title: 0, shade: 0)
        return try print(frame: 0)
    }

    func picture(at time: Double, samples: Int) throws -> CGImage {
        try shoot(at: time, samples: samples, seed: Int(time * 24))
        return try print(frame: Int(time * 24))
    }

    func wallpaper(at time: Double) throws -> CGImage {
        var state = SetState()
        state.wave.time = time
        try studio.paintWallpaper(state)
        return try print(frame: 0)
    }

    private func print(frame: Int) throws -> CGImage {
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: studio.width, height: studio.height, mipmapped: false)
        descriptor.usage = .renderTarget
        descriptor.storageMode = .shared
        guard let target = studio.device.makeTexture(descriptor: descriptor) else { throw FilmError("no texture") }
        try studio.press(into: target, frame: frame)
        let context = CGContext(
            data: nil, width: studio.width, height: studio.height, bitsPerComponent: 8, bytesPerRow: studio.width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)!
        target.getBytes(context.data!, bytesPerRow: studio.width * 4, from: MTLRegionMake2D(0, 0, studio.width, studio.height), mipmapLevel: 0)
        return context.makeImage()!
    }
}
