import AppKit
import SwiftUI
import UniformTypeIdentifiers
import LatticeKit

/// A tile's icon: emoji, SF Symbol, a file-type icon, or a letter on the tile's color.
/// For `.auto`, links show their favicon once cached; M5 adds Quick Look thumbnails for files.
struct TileIconView: View {
    @Environment(AppModel.self) private var model
    let tile: Tile
    let side: CGFloat

    private var tint: Color { tile.color?.color ?? .gray }

    var body: some View {
        icon
            .frame(width: side, height: side)
            .overlay(alignment: .bottomTrailing) {
                if case .linkedFile = tile.target {
                    Image(systemName: "link.circle.fill")
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(.white, Palette.accent)
                        .font(.system(size: side * 0.4))
                        .help("Linked to the original file")
                }
            }
            .accessibilityHidden(true)
            .task(id: tile.webURL?.host()) {
                if case .auto = tile.icon, let url = tile.webURL { model.favicons.request(url) }
            }
    }

    @ViewBuilder
    private var icon: some View {
        switch tile.icon {
        case .emoji(let emoji):
            Text(emoji).font(.system(size: side * 0.72))
        case .symbol(let name):
            badge {
                Image(systemName: name)
                    .font(.system(size: side * 0.5, weight: .semibold))
                    .foregroundStyle(.white)
            }
        case .file:
            badge {
                Image(systemName: "photo")
                    .font(.system(size: side * 0.5, weight: .semibold))
                    .foregroundStyle(.white)
            }
        case .auto:
            if let fileName = tile.target.fileName {
                Image(nsImage: NSWorkspace.shared.icon(for: UTType(filenameExtension: (fileName as NSString).pathExtension) ?? .data))
                    .resizable()
                    .interpolation(.high)
            } else if let url = tile.webURL, let favicon = model.favicons.image(for: url) {
                Image(nsImage: favicon)
                    .resizable()
                    .interpolation(.high)
                    .clipShape(RoundedRectangle(cornerRadius: side * TileMetrics.iconRadiusRatio, style: .continuous))
            } else {
                badge {
                    Text(String(tile.displayTitle.prefix(1)).uppercased())
                        .font(.system(size: side * 0.5, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                }
            }
        }
    }

    private func badge(@ViewBuilder _ content: () -> some View) -> some View {
        RoundedRectangle(cornerRadius: side * TileMetrics.iconRadiusRatio, style: .continuous)
            .fill(tint.gradient)
            .overlay(content())
    }
}
