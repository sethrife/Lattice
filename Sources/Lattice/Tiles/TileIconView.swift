import AppKit
import SwiftUI
import UniformTypeIdentifiers
import LatticeKit

/// A tile's icon: emoji, SF Symbol, or for `.auto` a favicon (links), a Quick Look
/// thumbnail or file-type icon (files), else a letter on the tile's color.
struct TileIconView: View {
    @Environment(AppModel.self) private var model
    let tile: Tile
    let side: CGFloat
    /// Where a file tile's file is, for its thumbnail.
    var fileURL: URL?
    var isMissing = false

    private var tint: Color { tile.color?.color ?? .gray }

    var body: some View {
        icon
            .frame(width: side, height: side)
            .overlay(alignment: .bottomTrailing) { badge }
            .accessibilityHidden(true)
            .task(id: fileURL?.path ?? tile.webURL?.host()) {
                guard case .auto = tile.icon, !isMissing else { return }
                if let fileURL { model.thumbnails.request(fileURL, side: side) }
                if let url = tile.webURL { model.favicons.request(url) }
            }
    }

    @ViewBuilder
    private var badge: some View {
        if isMissing {
            Image(systemName: "exclamationmark.triangle.fill")
                .symbolRenderingMode(.multicolor)
                .font(.system(size: side * 0.4))
                .help("Can't find this file")
        } else if case .linkedFile = tile.target {
            Image(systemName: "link.circle.fill")
                .symbolRenderingMode(.palette)
                .foregroundStyle(.white, Palette.accent)
                .font(.system(size: side * 0.4))
                .help("Linked to the original file")
        }
    }

    @ViewBuilder
    private var icon: some View {
        switch tile.icon {
        case .emoji(let emoji):
            Text(emoji).font(.system(size: side * 0.72))
        case .symbol(let name):
            letterBadge {
                Image(systemName: name)
                    .font(.system(size: side * 0.5, weight: .semibold))
                    .foregroundStyle(.white)
            }
        case .file:
            letterBadge {
                Image(systemName: "photo")
                    .font(.system(size: side * 0.5, weight: .semibold))
                    .foregroundStyle(.white)
            }
        case .auto:
            if let fileName = tile.target.fileName {
                if let fileURL, !isMissing, let thumbnail = model.thumbnails.image(for: fileURL) {
                    let shape = RoundedRectangle(cornerRadius: side * TileMetrics.thumbnailRadiusRatio, style: .continuous)
                    Image(nsImage: thumbnail)
                        .resizable()
                        .interpolation(.high)
                        .aspectRatio(contentMode: .fit)
                        .clipShape(shape)
                        .overlay { shape.strokeBorder(Color(nsColor: .separatorColor), lineWidth: TileMetrics.thumbnailBorder) }
                } else {
                    Image(nsImage: NSWorkspace.shared.icon(for: UTType(filenameExtension: (fileName as NSString).pathExtension) ?? .data))
                        .resizable()
                        .interpolation(.high)
                        .opacity(isMissing ? 0.5 : 1)
                }
            } else if let url = tile.webURL, let favicon = model.favicons.image(for: url) {
                Image(nsImage: favicon)
                    .resizable()
                    .interpolation(.high)
                    .clipShape(RoundedRectangle(cornerRadius: side * TileMetrics.iconRadiusRatio, style: .continuous))
            } else {
                letterBadge {
                    Text(String(tile.displayTitle.prefix(1)).uppercased())
                        .font(.system(size: side * 0.5, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                }
            }
        }
    }

    private func letterBadge(@ViewBuilder _ content: () -> some View) -> some View {
        RoundedRectangle(cornerRadius: side * TileMetrics.iconRadiusRatio, style: .continuous)
            .fill(tint.gradient)
            .overlay(content())
    }
}
