import SwiftUI
import LatticeKit

/// Tile measurements and color strengths. Every tile view reads these; nothing else hard-codes them.
/// The look-and-feel review (docs/design/LOOK-AND-FEEL.md) signs off on these values.
enum TileMetrics {
    static func width(_ size: TileSize) -> CGFloat {
        switch size {
        case .small: 168
        case .medium: 176
        case .large: 240
        }
    }

    static func height(_ size: TileSize) -> CGFloat {
        switch size {
        case .small: 40
        case .medium: 112
        case .large: 152
        }
    }

    static func icon(_ size: TileSize) -> CGFloat {
        switch size {
        case .small: 20
        case .medium: 32
        case .large: 44
        }
    }

    static func radius(_ size: TileSize) -> CGFloat { size == .small ? 12 : 16 }

    /// Icon corner radius as a share of the icon's side.
    static let iconRadiusRatio: CGFloat = 0.25
    /// Corner radius of a Quick Look thumbnail (a page), as a share of the icon's side.
    static let thumbnailRadiusRatio: CGFloat = 0.08
    /// The hairline around a thumbnail, so a white page shows on a white card.
    static let thumbnailBorder: CGFloat = 0.5
    /// How strongly a tile's color tints its card, and its border.
    static let tintOpacity = 0.16
    static let strokeOpacity = 0.36
    static let hoverScale: CGFloat = 1.02
    /// The accent wash on a selected tile (⌘-click / Shift-click).
    static let selectedTintOpacity = 0.12
    /// The outline on a sidebar row or a section while something is dragged over it.
    static let dropRadius: CGFloat = 6
    static let dropLineWidth: CGFloat = 2
    /// The accent wash on a section while something is dragged over it.
    static let dropTintOpacity = 0.08

    /// Each section's box: a hairline border, the tiles inset by `sectionPadding`,
    /// corners concentric with the board's tiles.
    static let sectionPadding: CGFloat = Space.md
    static let sectionLineWidth: CGFloat = 1
    /// The box's fill and line: system colors strong enough to show on a non-Retina screen
    /// (the separator color alone, 10%, nearly vanished there).
    static let sectionFill = Color(nsColor: .tertiarySystemFill)
    static let sectionBorder = Color(nsColor: .tertiaryLabelColor)
    static func sectionRadius(_ size: TileSize) -> CGFloat { radius(size) + sectionPadding }
}

extension View {
    /// An accent outline while a drag hovers over this drop target.
    func dropHighlight(_ isOn: Bool, radius: CGFloat = TileMetrics.dropRadius) -> some View {
        overlay {
            if isOn {
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(Palette.accent, lineWidth: TileMetrics.dropLineWidth)
            }
        }
    }
}

extension NamedTileColor {
    var color: Color {
        switch self {
        case .red: .red
        case .orange: .orange
        case .yellow: .yellow
        case .green: .green
        case .mint: .mint
        case .teal: .teal
        case .blue: .blue
        case .indigo: .indigo
        case .purple: .purple
        case .pink: .pink
        case .gray: .gray
        }
    }
}

extension TileColor {
    var color: Color {
        switch self {
        case .named(let named): named.color
        case .hex(let hex): Color(hex: hex) ?? .gray
        }
    }
}

extension Color {
    /// "#RRGGBB" to a Color; nil for anything else.
    init?(hex: String) {
        guard hex.count == 7, hex.hasPrefix("#"), let value = UInt32(hex.dropFirst(), radix: 16) else { return nil }
        self.init(red: Double((value >> 16) & 0xFF) / 255,
                  green: Double((value >> 8) & 0xFF) / 255,
                  blue: Double(value & 0xFF) / 255)
    }
}
