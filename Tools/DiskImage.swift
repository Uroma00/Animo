import AppKit
import SwiftUI

/// Dresses the disk people download: paints the window's background and places the icons.
/// Usage: diskimage <mounted volume>
@main
enum DiskImage {
    static let window = CGSize(width: 640, height: 400), icon = 112.0
    static let places = ["\(Brand.name).app": CGPoint(x: 176, y: 188), "Applications": CGPoint(x: 464, y: 188)]

    static func main() throws {
        _ = NSApplication.shared
        let volume = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        let folder = volume.appending(path: ".background"), picture = folder.appending(path: "background.tiff")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try backdrop().write(to: picture)
        try WindowLayout(size: window, icon: icon, places: places, picture: picture).write(to: volume.appending(path: ".DS_Store"))
    }

    /// One and two pixels per point in the same file, so it's crisp on every display.
    static func backdrop() throws -> Data {
        let pictures = try [1.0, 2.0].map { scale in
            let renderer = ImageRenderer(content: Backdrop())
            renderer.scale = scale
            guard let image = renderer.cgImage else { throw CocoaError(.fileWriteUnknown) }
            let picture = NSBitmapImageRep(cgImage: image)
            picture.size = NSSize(width: Double(image.width) / scale, height: Double(image.height) / scale)
            return picture
        }
        guard let data = NSBitmapImageRep.representationOfImageReps(in: pictures, using: .tiff, properties: [.compressionMethod: NSBitmapImageRep.TIFFCompression.lzw.rawValue])
        else { throw CocoaError(.fileWriteUnknown) }
        return data
    }
}

/// Mother-of-pearl, with a notch at the top. A little taller than the window, whose title bar changes with macOS.
private struct Backdrop: View {
    var body: some View {
        ZStack(alignment: .top) {
            PearlBackground(time: 4, intensity: 0.75)
            ForEach(0..<4) { ring in
                let step = Double(ring)
                IslandSilhouette(topRadius: 0, bottomRadius: 26 + step * 34)
                    .stroke(.white.opacity(0.62 - step * 0.13), lineWidth: 1.5 + step * 2)
                    .blur(radius: 0.8 + step * 2.2)
                    .frame(width: 176 + step * 78, height: 42 + step * 34)
                    .offset(y: -6)
            }
            IslandSilhouette(topRadius: 6, bottomRadius: 11).fill(.black).frame(width: 148, height: 27)
            Path { path in
                path.move(to: CGPoint(x: 292, y: 188))
                path.addLine(to: CGPoint(x: 346, y: 188))
                path.move(to: CGPoint(x: 336, y: 178))
                path.addLine(to: CGPoint(x: 347, y: 188))
                path.addLine(to: CGPoint(x: 336, y: 198))
            }
            .stroke(.black.opacity(0.30), style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
            VStack(spacing: 5) {
                Text("Drag \(Brand.name) to Applications").font(.system(size: 13, weight: .semibold)).foregroundStyle(.black.opacity(0.80))
                Text("macOS will stop it the first time. In System Settings → Privacy & Security, click Open Anyway.")
                    .font(.system(size: 11)).foregroundStyle(.black.opacity(0.52))
            }
            .padding(.top, 318)
        }
        .frame(width: 640, height: 460)
    }
}

/// The Finder keeps a window's look in a `.DS_Store`: records in a tiny B-tree, inside a buddy allocator.
/// Everything here fits in a single leaf.
private struct WindowLayout {
    var size: CGSize
    var icon: Double
    var places: [String: CGPoint]
    var picture: URL

    func write(to url: URL) throws {
        let window: [String: Any] = [
            "WindowBounds": "{{240, 160}, {\(Int(size.width)), \(Int(size.height) + 28)}}",
            "ShowSidebar": false, "ContainerShowSidebar": false, "ShowToolbar": false, "ShowTabView": false, "ShowStatusBar": false, "ShowPathbar": false,
        ]
        let icons: [String: Any] = [
            "viewOptionsVersion": 1, "arrangeBy": "none", "iconSize": icon, "textSize": 13.0, "labelOnBottom": true, "showItemInfo": false, "showIconPreview": true,
            "gridSpacing": 100.0, "gridOffsetX": 0.0, "gridOffsetY": 0.0, "scrollPositionX": 0.0, "scrollPositionY": 0.0,
            "backgroundType": 2, "backgroundColorRed": 1.0, "backgroundColorGreen": 1.0, "backgroundColorBlue": 1.0, "backgroundImageAlias": try Self.alias(to: picture),
        ]
        var records = [
            try record(".", "bwsp", blob: PropertyListSerialization.data(fromPropertyList: window, format: .binary, options: 0)),
            record(".", "icvl", "type", Data("icnv".utf8)),
            try record(".", "icvp", blob: PropertyListSerialization.data(fromPropertyList: icons, format: .binary, options: 0)),
            try record(".", "pBBk", blob: Self.bookmark(to: picture)),
            record(".", "vSrn", "long", big(1)),
        ]
        for (name, place) in places.sorted(by: { $0.key.lowercased() < $1.key.lowercased() }) {
            records.append(record(name, "Iloc", blob: big(UInt32(place.x), UInt32(place.y), 0xFFFF_FFFF, 0xFFFF_0000)))
        }

        let page = 0x1000, leaf = big(0, UInt32(records.count)) + records.joined()
        guard leaf.count <= page else { throw CocoaError(.fileWriteUnknown) }

        // Blocks: 0 is the allocator's own, 1 describes the tree, 2 is its only leaf. An address carries its size in the low bits.
        let tree = big(2, 0, UInt32(records.count), 1, UInt32(page))
        var allocator = big(3, 0, 0x800 | 11, 0x40 | 5, 0x1000 | 12) + Data(count: 253 * 4)
        allocator += big(1) + Data([4]) + Data("DSDB".utf8) + big(1)
        for width in 0..<32 {
            switch width {
            case 5: allocator += big(2, 0x20, 0x60)
            case 7...10, 13...30: allocator += big(1, 1 << UInt32(width))
            default: allocator += big(0)
            }
        }

        var file = Data(count: 4 + 0x2000)
        func put(_ data: Data, at offset: Int) { file.replaceSubrange(4 + offset..<4 + offset + data.count, with: data) }
        file.replaceSubrange(0..<4, with: big(1))
        put(Data("Bud1".utf8) + big(0x800, 0x800, 0x800, 0x100C, 0x87, 0x200B, 0), at: 0)
        put(tree, at: 0x40)
        put(allocator, at: 0x800)
        put(leaf, at: 0x1000)
        try file.write(to: url)
    }

    private func big(_ values: UInt32...) -> Data { values.reduce(into: Data()) { data, value in withUnsafeBytes(of: value.bigEndian) { data.append(contentsOf: $0) } } }

    private func record(_ name: String, _ code: String, _ type: String, _ value: Data) -> Data {
        big(UInt32(name.utf16.count)) + name.data(using: .utf16BigEndian)! + Data(code.utf8) + Data(type.utf8) + value
    }

    private func record(_ name: String, _ code: String, blob: Data) -> Data { record(name, code, "blob", big(UInt32(blob.count)) + blob) }

    /// The Finder still wants the picture as an old alias, a format Swift can no longer see.
    private static func alias(to url: URL) throws -> Data {
        typealias Handle = UnsafeMutablePointer<UnsafeMutablePointer<UInt8>>
        typealias MakeReference = @convention(c) (UnsafePointer<CChar>, UnsafeMutableRawPointer, UnsafeMutableRawPointer?) -> Int32
        typealias NewAlias = @convention(c) (UnsafeRawPointer?, UnsafeRawPointer, UnsafeMutablePointer<Handle?>) -> Int16
        typealias Size = @convention(c) (Handle) -> Int
        let core = dlopen("/System/Library/Frameworks/CoreServices.framework/CoreServices", RTLD_NOW)
        guard let makeReference = dlsym(core, "FSPathMakeRef"), let newAlias = dlsym(core, "FSNewAlias"), let size = dlsym(core, "GetHandleSize") else { throw CocoaError(.featureUnsupported) }
        var reference = [UInt8](repeating: 0, count: 80), handle: Handle?
        guard unsafeBitCast(makeReference, to: MakeReference.self)(url.path, &reference, nil) == 0,
              unsafeBitCast(newAlias, to: NewAlias.self)(nil, reference, &handle) == 0, let handle
        else { throw CocoaError(.fileReadUnknown) }
        return forgettingOrigin(Data(bytes: handle.pointee, count: unsafeBitCast(size, to: Size.self)(handle)))
    }

    /// The system also notes where the disk image itself was when the alias was made, a path on the Mac that built it.
    /// Nobody needs to know: only the fields about the inside of the disk stay.
    private static func forgettingOrigin(_ alias: Data) -> Data {
        func number(_ offset: Int) -> Int { Int(alias[offset]) << 8 | Int(alias[offset + 1]) }
        let header = number(6) == 2 ? 150 : 58, origin = 20, end = 0xFFFF
        var kept = alias.prefix(header), offset = header
        while offset + 4 <= alias.count, number(offset) != end {
            let length = 4 + number(offset + 2) + number(offset + 2) % 2
            if number(offset) != origin { kept += alias[offset..<min(offset + length, alias.count)] }
            offset += length
        }
        kept += [0xFF, 0xFF, 0, 0]
        kept.replaceSubrange(4..<6, with: [UInt8(kept.count >> 8), UInt8(kept.count & 0xFF)])
        return kept
    }

    /// The same link as a bookmark, the format newer Finders read. The system's own describes the Mac it was made on too,
    /// user name included: what's about the inside of the disk is copied into a new one.
    private static func bookmark(to url: URL) throws -> Data {
        let original = try url.bookmarkData(options: .withoutImplicitSecurityScope)
        func number(_ offset: Int) -> Int { (0..<4).reduce(0) { $0 | Int(original[offset + $1]) << (8 * $1) } }
        func bytes(_ number: Int) -> Data { Data((0..<4).map { UInt8(truncatingIfNeeded: number >> (8 * $0)) }) }

        let header = number(12), list = 0x0601, aboutTheImageFile = [0x2000, 0x2040]
        var body = bytes(0)
        /// Copies an item, along with what it points to if it's a list, and returns its new place.
        func copy(_ item: Int) -> Int {
            let start = header + item + 8, length = number(header + item), kind = number(header + item + 4)
            var value = Data(original[start..<start + length])
            if kind == list { value = stride(from: start, to: start + length, by: 4).reduce(Data()) { $0 + bytes(copy(number($1))) } }
            let place = body.count
            body += bytes(length) + bytes(kind) + value + Data(count: -length & 3)
            return place
        }
        let table = header + number(header)
        let entries = (0..<number(table + 16)).map { table + 20 + 12 * $0 }.filter { !aboutTheImageFile.contains(number($0)) }
        let contents = entries.reduce(Data()) { $0 + bytes(number($1)) + bytes(copy(number($1 + 4))) + bytes(0) }
        body.replaceSubrange(0..<4, with: bytes(body.count))
        body += bytes(contents.count + 12) + bytes(0xFFFF_FFFE) + bytes(1) + bytes(0) + bytes(entries.count) + contents
        return original.prefix(4) + bytes(header + body.count) + original[8..<header] + body
    }
}
