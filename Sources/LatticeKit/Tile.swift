import Foundation

/// How big a tile is drawn. A board has a default; a tile can override it.
public enum TileSize: String, CaseIterable, Sendable {
    case small, medium, large
}

/// The named colors a tile can use (spec §5).
public enum NamedTileColor: String, CaseIterable, Sendable {
    case red, orange, yellow, green, mint, teal, blue, indigo, purple, pink, gray
}

/// A tile's color: a named color or a #RRGGBB value.
public enum TileColor: Hashable, Sendable {
    case named(NamedTileColor)
    case hex(String)

    /// Parses the value of `color=`. Returns nil for anything else.
    public init?(parsing text: String) {
        let value = text.trimmingCharacters(in: .whitespaces).lowercased()
        if let named = NamedTileColor(rawValue: value) {
            self = .named(named)
            return
        }
        let digits = value.dropFirst()
        guard value.hasPrefix("#"), digits.count == 6, digits.allSatisfy(\.isHexDigit) else { return nil }
        self = .hex(value.uppercased())
    }

    /// The text written after `color=`.
    public var serialized: String {
        switch self {
        case .named(let named): named.rawValue
        case .hex(let hex): hex
        }
    }
}

/// What a tile shows as its icon (spec §5 `icon=`).
public enum TileIcon: Hashable, Sendable {
    case auto
    case emoji(String)
    case symbol(String)
    case file(String)

    public init?(parsing text: String) {
        if text == "auto" {
            self = .auto
            return
        }
        let parts = text.split(separator: ":", maxSplits: 1).map(String.init)
        guard parts.count == 2, !parts[1].isEmpty else { return nil }
        switch parts[0] {
        case "emoji": self = .emoji(parts[1])
        case "symbol": self = .symbol(parts[1])
        case "file": self = .file(parts[1])
        default: return nil
        }
    }

    public var serialized: String {
        switch self {
        case .auto: "auto"
        case .emoji(let value): "emoji:\(value)"
        case .symbol(let value): "symbol:\(value)"
        case .file(let value): "file:\(value)"
        }
    }
}

/// Where a tile points.
public enum TileTarget: Hashable, Sendable {
    case web(URL)
    /// A copy inside the topic folder, e.g. "files/runbook.pdf".
    case copiedFile(relativePath: String)
    /// The original file, left where it is.
    case linkedFile(URL)

    public var isFile: Bool {
        if case .web = self { false } else { true }
    }

    public var fileName: String? {
        switch self {
        case .web: nil
        case .copiedFile(let path): (path as NSString).lastPathComponent
        case .linkedFile(let url): url.lastPathComponent
        }
    }
}

/// One link or file tile.
public struct Tile: Identifiable, Hashable, Sendable {
    public let id: UUID
    public var title: String
    public var target: TileTarget
    public var color: TileColor?
    public var size: TileSize?
    public var icon: TileIcon
    public var desc: String?
    /// Attributes Lattice doesn't understand, kept verbatim (e.g. `pinned=yes`), so writing never drops them.
    public var extras: [String]

    public init(id: UUID = UUID(), title: String, target: TileTarget, color: TileColor? = nil,
                size: TileSize? = nil, icon: TileIcon = .auto, desc: String? = nil, extras: [String] = []) {
        self.id = id
        self.title = title
        self.target = target
        self.color = color
        self.size = size
        self.icon = icon
        self.desc = desc
        self.extras = extras
    }

    /// The title, or the subtitle when the title is blank.
    public var displayTitle: String {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? subtitle : trimmed
    }

    /// Second line: the host for a web link, the file name for a file.
    public var subtitle: String {
        switch target {
        case .web(let url): url.host() ?? url.absoluteString
        case .copiedFile, .linkedFile: target.fileName ?? ""
        }
    }

    public func effectiveSize(boardDefault: TileSize) -> TileSize {
        size ?? boardDefault
    }
}
