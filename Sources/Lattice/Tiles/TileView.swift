import SwiftUI
import LatticeKit

/// One tile. Small is a one-line pill; medium and large are cards.
struct TileView: View {
    let tile: Tile
    let size: TileSize
    var isHighlighted = false
    /// Picked with ⌘-click or Shift-click.
    var isSelected = false
    /// A file tile's file, for its Quick Look thumbnail.
    var fileURL: URL?
    var isMissing = false
    @State private var isHovering = false

    private var tint: Color? { tile.color?.color }

    var body: some View {
        content
            .padding(size == .small ? Space.sm : Space.md)
            .frame(width: TileMetrics.width(size), height: TileMetrics.height(size), alignment: .topLeading)
            .background(card)
            .scaleEffect(isHovering ? TileMetrics.hoverScale : 1)
            .shadow(color: .black.opacity(isHovering ? 0.12 : 0), radius: isHovering ? 8 : 0, y: isHovering ? 2 : 0) // no shadow to draw unless hovered
            .animation(.snappy(duration: 0.15), value: isHovering)
            .onHover { isHovering = $0 }
            .help(helpText)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }

    @ViewBuilder
    private var content: some View {
        switch size {
        case .small:
            HStack(spacing: Space.sm) {
                TileIconView(tile: tile, side: TileMetrics.icon(size), fileURL: fileURL, isMissing: isMissing)
                Text(tile.displayTitle)
                    .font(.callout.weight(.medium))
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .frame(maxHeight: .infinity)
        case .medium, .large:
            VStack(alignment: .leading, spacing: Space.xs) {
                TileIconView(tile: tile, side: TileMetrics.icon(size), fileURL: fileURL, isMissing: isMissing)
                Spacer(minLength: 0)
                Text(tile.displayTitle)
                    .font(size == .large ? .headline : .callout.weight(.semibold))
                    .lineLimit(1)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                if size == .large, let desc = tile.desc, !desc.isEmpty {
                    Text(desc)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
            }
        }
    }

    private var card: some View {
        let shape = RoundedRectangle(cornerRadius: TileMetrics.radius(size), style: .continuous)
        let accented = isHighlighted || isSelected
        let border = accented ? Palette.accent : (tint?.opacity(TileMetrics.strokeOpacity) ?? Color(nsColor: .separatorColor))
        return shape
            .fill(.background.secondary)
            .overlay { if let tint { shape.fill(tint.opacity(TileMetrics.tintOpacity)) } }
            .overlay { if isSelected { shape.fill(Palette.accent.opacity(TileMetrics.selectedTintOpacity)) } }
            .overlay { shape.strokeBorder(border, lineWidth: accented ? 2 : 1) }
    }

    private var subtitle: String { isMissing ? "Can't find file" : tile.subtitle }

    private var helpText: String {
        var lines = [tile.displayTitle]
        switch tile.target {
        case .web(let url): lines.append(url.absoluteString)
        case .copiedFile(let path): lines.append(path)
        case .linkedFile(let url): lines.append(url.path)
        }
        if let desc = tile.desc, !desc.isEmpty { lines.append(desc) }
        if isMissing { lines.append("Can't find this file. Click to locate or remove it.") }
        return lines.joined(separator: "\n")
    }
}
