import SwiftUI
import UniformTypeIdentifiers

/// The tray: put files down now, pick them up later.
struct TrayPage: View {
    @Environment(AppState.self) private var app
    @Environment(\.staticTime) private var staticTime

    var body: some View {
        let shelf = app.shelf
        HStack(spacing: 14) {
            AirDropTile()
            if shelf.items.isEmpty {
                EmptyTray()
            } else {
                Group {
                    if staticTime != nil {
                        tiles.frame(maxWidth: .infinity, alignment: .leading)
                    } else {
                        ScrollView(.horizontal) { tiles }.scrollIndicators(.never)
                    }
                }
                .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Ink.faint))
                .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                .overlay(alignment: .topTrailing) {
                    GlyphButton(symbol: "trash.fill", size: 10.5, box: 24, tint: .white.opacity(0.4), help: "Empty the tray") { shelf.clear() }
                        .padding(7)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 16)
    }

    private var tiles: some View {
        HStack(spacing: 4) {
            ForEach(app.shelf.items) { item in
                ShelfTile(item: item).transition(.emerge(from: .center, scale: 0.6))
            }
        }
        .padding(.horizontal, 10)
        .frame(maxHeight: .infinity)
    }
}

private struct EmptyTray: View {
    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: "tray.and.arrow.down.fill").font(.system(size: 22, weight: .medium))
            Text("Drop files here").font(.system(size: 13, weight: .semibold)).foregroundStyle(.white)
            Text("They stay within reach until you need them").font(.system(size: 11.5))
        }
        .foregroundStyle(Ink.secondary)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .overlay {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .strokeBorder(.white.opacity(0.17), style: StrokeStyle(lineWidth: 1.2, dash: [5, 4]))
        }
    }
}

struct AirDropTile: View {
    @Environment(AppState.self) private var app
    @State private var isHovering = false

    var body: some View {
        let shelf = app.shelf
        let isEnabled = !shelf.items.isEmpty
        Button { shelf.onAirDrop(shelf.items.map(\.url)) } label: {
            VStack(spacing: 7) {
                Image(systemName: "dot.radiowaves.left.and.right")
                    .font(.system(size: 21, weight: .medium))
                    .symbolEffect(.variableColor.iterative, isActive: shelf.isAirDropTargeted)
                Text("AirDrop").font(.system(size: 12, weight: .semibold))
            }
            .foregroundStyle(isEnabled || shelf.isAirDropTargeted ? .white : Ink.secondary)
            .frame(width: 104)
            .frame(maxHeight: .infinity)
            .background {
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .fill(shelf.isAirDropTargeted || (isHovering && isEnabled) ? Ink.blue : Ink.blue.opacity(isEnabled ? 0.72 : 0.22))
            }
        }
        .buttonStyle(PressStyle(scale: 0.95))
        .disabled(!isEnabled)
        .onHover { isHovering = $0 }
        .animation(Motion.quick, value: isHovering)
        .help("Send everything with AirDrop")
    }
}

struct ShelfTile: View {
    @Environment(AppState.self) private var app
    var item: ShelfStore.Item
    @State private var isHovering = false

    var body: some View {
        VStack(spacing: 5) {
            Group {
                if let thumbnail = item.thumbnail {
                    Image(nsImage: thumbnail).resizable().aspectRatio(contentMode: .fit)
                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                } else {
                    Image(nsImage: .finderIcon(for: item.url.path)).resizable().aspectRatio(contentMode: .fit)
                }
            }
            .frame(width: 62, height: 56)
            .shadow(color: .black.opacity(0.4), radius: 5, y: 3)
            Text(item.name)
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(isHovering ? .white : Ink.secondary)
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(width: 72)
        }
        .padding(.vertical, 7)
        .padding(.horizontal, 3)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(.white.opacity(isHovering ? 0.10 : 0)))
        .overlay(alignment: .topTrailing) {
            if isHovering {
                Button { app.shelf.remove(item) } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 15))
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(.white, Color(white: 0.32))
                }
                .buttonStyle(PressStyle())
                .offset(x: 2, y: -2)
                .transition(.scale.combined(with: .opacity))
                .help("Remove from the tray")
            }
        }
        .contentShape(Rectangle())
        .onHover { isHovering = $0 }
        .onTapGesture(count: 2) { app.shelf.onOpen(item.url) }
        .onDrag { NSItemProvider(contentsOf: item.url) ?? NSItemProvider() }
        .animation(Motion.quick, value: isHovering)
        .help(item.url.lastPathComponent)
    }
}
