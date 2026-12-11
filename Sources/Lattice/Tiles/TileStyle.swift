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
    /// How strongly a tile's color tints its card, and its border.
    static let tintOpacity = 0.16
    static let strokeOpacity = 0.36
    static let hoverScale: CGFloat = 1.02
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
