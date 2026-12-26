import AppKit
import Metal
import simd
import SwiftUI

typealias Point3 = SIMD3<Double>

struct FilmError: Error, CustomStringConvertible {
    var description: String
    init(_ description: String) { self.description = description }
}

/// Where the camera is, what it looks at and through which lens.
struct Camera {
    var eye: Point3
    var target: Point3
    var up = Point3(0, 1, 0)
    /// Vertical field of view, in degrees.
    var angle = 20.0
    /// Radius of the aperture, in points: the larger, the shallower the focus.
    var aperture = 0.0
    /// The point that has to be sharp; the target when missing.
    var sharp: Point3?
    /// How much the plane of focus follows the display, like a tilt-shift lens.
    var lean = 0.0
    /// Moves the picture inside the frame without changing perspective, in half heights.
    var shift = SIMD2<Double>(0, 0)
}

/// A softbox: a rectangle that shines towards cross(u, v), fading at its edges.
struct Lamp {
    var center: Point3
    var u: Point3
    var v: Point3
    var color: Point3
    var softness = 1.0
    var lightsFloor = true

    /// A panel aimed at a point.
    init(at center: Point3, aim: Point3, width: Double, height: Double, roll: Double = 0, color: Point3, softness: Double = 1, lightsFloor: Bool = true) {
        let n = normalize(aim - center), side = abs(n.y) > 0.95 ? Point3(1, 0, 0) : Point3(0, 1, 0)
        let x = normalize(cross(side, n)), y = cross(n, x), c = cos(roll), s = sin(roll)
        self.center = center
        u = (x * c + y * s) * width / 2
        v = (y * c - x * s) * height / 2
        self.color = color
        self.softness = softness
        self.lightsFloor = lightsFloor
    }
}

/// A picture hanging in the air in front of the display.
struct Card {
    var center: Point3
    var u: Point3
    var v: Point3
    var picture: Int
    var corner = 0.0
    var opacity = 1.0
    /// How far it moves while the shutter is open.
    var drift = Point3(0, 0, 0)
    /// 0 is a print lit by the lamps, 1 is part of the display.
    var shine = 0.0
}

struct Ripple {
    var x: Double
    var z: Double
    var age: Double
    var strength: Double
}

/// Everything on the set at one instant.
struct SetState {
    struct Objects: OptionSet {
        var rawValue: UInt32
        static let lid = Objects(rawValue: 1), base = Objects(rawValue: 2), floor = Objects(rawValue: 4)
        static let pill = Objects(rawValue: 8), word = Objects(rawValue: 16), water = Objects(rawValue: 32)
    }

    var objects: Objects = [.lid]
    var lamps: [Lamp] = []
    var cards: [Card] = []
    var wallpaper = 1.0
    var interface = 1.45
    var lensGlint = 1.0
    var unlitGlass = 0.0025
    var floorRoughness = 0.16, floorReflectance = 0.05, floorDiffuse = 0.004, rippleHeight = 0.0
    var ripples: [Ripple] = []
    /// Center, half width, half height, height above the display, half thickness, glow and how far it has spread (1 = to the ends).
    var pill = (x: 0.0, y: 0.0, width: 1.0, height: 1.0, z: 0.0, thickness: 1.0, glow: 0.0, spread: 2.0)
    var word = CGRect.zero
    /// How bright the lettering is, how far the light has spread and from where (fractions of the width).
    var wordGlow = 0.0, wordSpread = 0.0, wordOrigin = 0.5
    var ambient = Point3(0.0022, 0.0024, 0.0034)
    var backlight = 0.0
    var bounces = 3

    var exposure = 1.0, bloom = 0.075, vignette = 0.35, fade = 1.0
    /// The ripples of the wallpaper: their clock, how far their light has gone, how much glows beyond, its crest.
    var wave = (time: 0.0, front: 6000.0, rest: 1.0, crest: 0.0)
    /// What's left of the reflections on the floor.
    var mirror = 1.0
}

/// The GPU side of the set: textures in, frames out.
final class Studio {
    static let interfaceSize = (width: 4096, height: 1792)
    static let maxSlices = 20

    let device: MTLDevice
    let width: Int, height: Int
    private let queue: MTLCommandQueue
    private let tracing, painting, developing: MTLComputePipelineState
    private let grading: MTLRenderPipelineState
    private var presses: [UInt: MTLRenderPipelineState] = [:]
    private let library: MTLLibrary

    private let film: MTLBuffer
    private let image, graded, wallpaper, interface, title: MTLTexture
    private let deck, lettering, cards: MTLTexture
    private let canvas: CGContext, titleCanvas: CGContext

    init(width: Int, height: Int, shaders: URL, deck: CGImage, lettering: CGImage, cards: [CGImage]) throws {
        guard let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue() else { throw FilmError("no GPU") }
        self.device = device
        self.queue = queue
        self.width = width
        self.height = height
        let source = try ["Set.metal", "Look.metal"].map { try String(contentsOf: shaders.appending(path: $0), encoding: .utf8) }
        let options = MTLCompileOptions()
        options.mathMode = .fast
        let scene = try device.makeLibrary(source: source[0], options: options)
        library = try device.makeLibrary(source: source[1], options: options)
        func kernel(_ library: MTLLibrary, _ name: String) throws -> MTLComputePipelineState {
            guard let function = library.makeFunction(name: name) else { throw FilmError("missing \(name)") }
            return try device.makeComputePipelineState(function: function)
        }
        tracing = try kernel(scene, "render")
        painting = try kernel(library, "paint")
        developing = try kernel(library, "develop")
        grading = try Self.pass(device, library, "grade", .rgba16Float)

        func texture(_ format: MTLPixelFormat, _ width: Int, _ height: Int, slices: Int = 0, mips: Bool = false, _ usage: MTLTextureUsage, shared: Bool = false) throws -> MTLTexture {
            let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: format, width: width, height: height, mipmapped: mips)
            if slices > 0 { d.textureType = .type2DArray; d.arrayLength = slices }
            d.usage = usage
            d.storageMode = shared ? .shared : .private
            guard let texture = device.makeTexture(descriptor: d) else { throw FilmError("no memory for a texture") }
            return texture
        }
        guard let film = device.makeBuffer(length: width * height * 16, options: .storageModePrivate) else { throw FilmError("no memory for the film") }
        self.film = film
        image = try texture(.rgba16Float, width, height, mips: true, [.shaderRead, .shaderWrite])
        graded = try texture(.rgba16Float, width, height, [.shaderRead, .renderTarget])
        wallpaper = try texture(.rgba16Float, 3024, 1964, [.shaderRead, .shaderWrite])
        interface = try texture(.bgra8Unorm, Self.interfaceSize.width, Self.interfaceSize.height, slices: Self.maxSlices, .shaderRead, shared: true)
        title = try texture(.bgra8Unorm, width, height, .shaderRead, shared: true)

        canvas = try Self.context(Self.interfaceSize.width, Self.interfaceSize.height)
        titleCanvas = try Self.context(width, height)

        func load(_ images: [CGImage], width: Int, height: Int, slices: Int = 0) throws -> MTLTexture {
            let texture = try texture(.bgra8Unorm, width, height, slices: slices, .shaderRead, shared: true)
            for (index, image) in images.enumerated() {
                let context = try Self.context(width, height)
                context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
                Self.upload(context, to: texture, slice: index)
            }
            return texture
        }
        self.deck = try load([deck], width: deck.width, height: deck.height)
        self.lettering = try load([lettering], width: lettering.width, height: lettering.height)
        self.cards = try load(cards, width: 1024, height: 1024, slices: max(1, cards.count))
    }

    private static func context(_ width: Int, _ height: Int) throws -> CGContext {
        guard let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
        else { throw FilmError("no canvas") }
        return context
    }

    private static func upload(_ context: CGContext, to texture: MTLTexture, slice: Int) {
        guard let data = context.data else { return }
        texture.replace(
            region: MTLRegionMake2D(0, 0, context.width, context.height), mipmapLevel: 0, slice: slice, withBytes: data,
            bytesPerRow: context.bytesPerRow, bytesPerImage: context.bytesPerRow * context.height)
    }

    private static func pass(_ device: MTLDevice, _ library: MTLLibrary, _ name: String, _ format: MTLPixelFormat) throws -> MTLRenderPipelineState {
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.vertexFunction = library.makeFunction(name: "cover")
        descriptor.fragmentFunction = library.makeFunction(name: name)
        descriptor.colorAttachments[0].pixelFormat = format
        return try device.makeRenderPipelineState(descriptor: descriptor)
    }

    // MARK: Pictures

    /// Draws the interface as it is at one instant of the shutter. `scale` is in pixels per point.
    func load(_ view: some View, slice: Int, scale: Double) {
        let size = CGSize(width: Double(Self.interfaceSize.width) / scale, height: Double(Self.interfaceSize.height) / scale)
        Self.draw(view.frame(width: size.width, height: size.height, alignment: .top), scale: scale, in: canvas)
        Self.upload(canvas, to: interface, slice: slice)
    }

    /// Draws the lettering over the picture, laid out on a 1920 × 1080 page.
    func loadTitle(_ view: some View) {
        Self.draw(view.frame(width: 1920, height: 1080), scale: Double(width) / 1920, in: titleCanvas)
        Self.upload(titleCanvas, to: title, slice: 0)
    }

    private static func draw(_ view: some View, scale: Double, in canvas: CGContext) {
        // With nothing to draw, ImageRenderer hands back the previous picture: an invisible veil makes it start afresh.
        let renderer = ImageRenderer(content: view.background(Color.black.opacity(0.001)))
        renderer.scale = scale
        renderer.allowedDynamicRange = .standard
        let whole = CGRect(x: 0, y: 0, width: canvas.width, height: canvas.height)
        canvas.clear(whole)
        guard let image = renderer.cgImage else { return }
        canvas.setBlendMode(.copy)
        canvas.draw(image, in: whole)
    }

    // MARK: Frames

    /// Traces one frame. The two cameras are where it stands when the shutter opens and when it closes.
    func shoot(_ state: SetState, from open: Camera, to close: Camera, slices: Int, scale: Double, samples: Int, seed: Int) throws {
        let perPass = max(1, min(samples, 9_000_000 / (width * height) * 4))
        if state.objects.contains(.lid) { try paint(state, into: wallpaper) }
        // Short passes: the Mac stays responsive while the film renders.
        for first in stride(from: 0, to: samples, by: perPass) {
            var scene = pack(state, open, close, slices: slices, scale: scale, samples: samples, first: first, perPass: min(perPass, samples - first), seed: seed)
            try run { commands in
                guard let encoder = commands.makeComputeCommandEncoder() else { return }
                encoder.setComputePipelineState(tracing)
                encoder.setBytes(&scene, length: scene.count * 16, index: 0)
                encoder.setBuffer(film, offset: 0, index: 1)
                for (index, texture) in [wallpaper, interface, deck, lettering, cards].enumerated() { encoder.setTexture(texture, index: index) }
                encoder.dispatchThreads(MTLSize(width: width, height: height, depth: 1), threadsPerThreadgroup: MTLSize(width: 16, height: 8, depth: 1))
                encoder.endEncoding()
            }
        }
    }

    private func paint(_ state: SetState, into target: MTLTexture) throws {
        try run { commands in
            guard let encoder = commands.makeComputeCommandEncoder() else { return }
            var wave = SIMD4<Float>(Float(state.wave.time), Float(state.wave.front), Float(state.wave.rest), Float(state.wave.crest))
            encoder.setComputePipelineState(painting)
            encoder.setBytes(&wave, length: 16, index: 0)
            encoder.setTexture(target, index: 0)
            encoder.dispatchThreads(MTLSize(width: target.width, height: target.height, depth: 1), threadsPerThreadgroup: MTLSize(width: 16, height: 16, depth: 1))
            encoder.endEncoding()
        }
    }

    /// Only the wallpaper, as large as the picture.
    func paintWallpaper(_ state: SetState) throws {
        try paint(state, into: image)
        var look: [SIMD4<Float>] = [.init(1, 0, 0, 1), .zero]
        try run { draw($0, into: graded, with: grading, textures: [image, title], bytes: &look) }
    }

    /// Bloom, lettering, tone. The result waits in `graded` for the files that want it.
    func develop(_ state: SetState, title opacity: Double, shade: Double = 0) throws {
        try run { commands in
            if let encoder = commands.makeComputeCommandEncoder() {
                var size = SIMD2<UInt32>(UInt32(width), UInt32(height))
                encoder.setComputePipelineState(developing)
                encoder.setBuffer(film, offset: 0, index: 0)
                encoder.setBytes(&size, length: 8, index: 1)
                encoder.setTexture(image, index: 0)
                encoder.dispatchThreads(MTLSize(width: width, height: height, depth: 1), threadsPerThreadgroup: MTLSize(width: 16, height: 16, depth: 1))
                encoder.endEncoding()
            }
            if let blit = commands.makeBlitCommandEncoder() {
                blit.generateMipmaps(for: image)
                blit.endEncoding()
            }
            var look: [SIMD4<Float>] = [
                .init(Float(state.exposure), Float(state.bloom), Float(state.vignette), Float(state.fade)), .init(Float(opacity), 0.0007, Float(shade), 0),
            ]
            draw(commands, into: graded, with: grading, textures: [image, title], bytes: &look)
        }
    }

    /// Prints the finished frame at the size and depth of a file.
    func press(into target: MTLTexture, frame: Int) throws {
        if presses[target.pixelFormat.rawValue] == nil { presses[target.pixelFormat.rawValue] = try Self.pass(device, library, "press", target.pixelFormat) }
        let isDeep = target.pixelFormat == .bgr10a2Unorm
        var grain = [SIMD4<Float>(target.height > 1200 ? 0.026 : 0.014, Float(frame), isDeep ? 1 / 1023 : 1 / 255, 0)]
        try run { draw($0, into: target, with: presses[target.pixelFormat.rawValue]!, textures: [graded], bytes: &grain) }
    }

    private func draw(_ commands: MTLCommandBuffer, into target: MTLTexture, with pipeline: MTLRenderPipelineState, textures: [MTLTexture], bytes: inout [SIMD4<Float>]) {
        let descriptor = MTLRenderPassDescriptor()
        descriptor.colorAttachments[0].texture = target
        descriptor.colorAttachments[0].loadAction = .dontCare
        descriptor.colorAttachments[0].storeAction = .store
        guard let encoder = commands.makeRenderCommandEncoder(descriptor: descriptor) else { return }
        encoder.setRenderPipelineState(pipeline)
        encoder.setFragmentBytes(&bytes, length: bytes.count * 16, index: 0)
        for (index, texture) in textures.enumerated() { encoder.setFragmentTexture(texture, index: index) }
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        encoder.endEncoding()
    }

    private func run(_ body: (MTLCommandBuffer) -> Void) throws {
        guard let commands = queue.makeCommandBuffer() else { throw FilmError("the GPU is not available") }
        body(commands)
        commands.commit()
        commands.waitUntilCompleted()
        if let error = commands.error { throw error }
    }

    // MARK: Packing

    private func pack(
        _ s: SetState, _ open: Camera, _ close: Camera, slices: Int, scale: Double, samples: Int, first: Int, perPass: Int, seed: Int
    ) -> [SIMD4<Float>] {
        func f(_ x: Double, _ y: Double, _ z: Double, _ w: Double = 0) -> SIMD4<Float> { .init(Float(x), Float(y), Float(z), Float(w)) }
        func f(_ p: Point3, _ w: Double = 0) -> SIMD4<Float> { f(p.x, p.y, p.z, w) }
        func n(_ x: Int, _ y: Int, _ z: Int, _ w: Int) -> SIMD4<Float> {
            unsafeBitCast(SIMD4<UInt32>(UInt32(x), UInt32(y), UInt32(z), UInt32(w)), to: SIMD4<Float>.self)
        }
        func lens(_ c: Camera) -> [SIMD4<Float>] {
            let forward = normalize(c.target - c.eye), focus = dot((c.sharp ?? c.target) - c.eye, forward)
            return [f(c.eye, c.shift.x), f(c.target, c.shift.y), f(c.up, c.lean), f(tan(c.angle * .pi / 360), c.aperture, focus)]
        }
        var out = lens(open) + lens(close)
        for index in 0..<6 {
            guard index < s.lamps.count else { out += [.zero, .zero, .zero, .zero]; continue }
            let lamp = s.lamps[index]
            out += [f(lamp.center, lamp.softness), f(lamp.u), f(lamp.v), f(lamp.color, lamp.lightsFloor ? 1 : 0)]
        }
        for index in 0..<4 {
            guard index < s.cards.count else { out += [.zero, .zero, .zero, .zero]; continue }
            let card = s.cards[index]
            out += [f(card.center, Double(card.picture)), f(card.u, card.opacity), f(card.v, card.corner), f(card.drift, card.shine)]
        }
        out.append(n(width, height, samples, perPass))
        out.append(n(first, seed, Int(s.objects.rawValue), s.lamps.count))
        out.append(n(slices, s.cards.count, s.bounces, 0))
        let region = CGSize(width: Double(Self.interfaceSize.width) / scale, height: Double(Self.interfaceSize.height) / scale)
        out.append(f(-region.width / 2, 0, region.width, region.height))
        out.append(f(s.wallpaper, s.interface, s.lensGlint, s.unlitGlass))
        out.append(f(s.floorRoughness, s.floorReflectance, s.floorDiffuse, s.rippleHeight))
        for index in 0..<6 {
            let r = index < s.ripples.count ? s.ripples[index] : Ripple(x: 0, z: 0, age: 0, strength: 0)
            out.append(f(r.x, r.z, r.age, r.strength))
        }
        out.append(f(s.pill.x, s.pill.y, s.pill.width, s.pill.height))
        out.append(f(s.pill.z, s.pill.thickness, s.pill.glow, s.pill.spread))
        out.append(f(s.word.minX, s.word.minY, s.word.width, s.word.height))
        out.append(f(s.wordGlow, s.wordSpread, s.wordOrigin))
        out.append(f(s.ambient))
        out.append(f(s.backlight, s.mirror, 0))
        return out
    }
}
