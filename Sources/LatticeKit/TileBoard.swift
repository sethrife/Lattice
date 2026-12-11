import Foundation

/// The two tile grids each topic has.
public enum BoardKind: String, CaseIterable, Sendable {
    case links, files
}

/// A `##` section of a board. `title == nil` is the unnamed top section.
public struct TileSection: Identifiable, Hashable, Sendable {
    public let id: UUID
    public var title: String?
    public var tiles: [Tile]

    public init(id: UUID = UUID(), title: String?, tiles: [Tile] = []) {
        self.id = id
        self.title = title
        self.tiles = tiles
    }
}

/// A tile taken off a board, with where it was.
public struct RemovedTile: Hashable, Sendable {
    public var tile: Tile
    public var sectionTitle: String?
    public var index: Int

    public init(tile: Tile, sectionTitle: String?, index: Int) {
        self.tile = tile
        self.sectionTitle = sectionTitle
        self.index = index
    }
}

/// A Links or Files grid: sections of tiles plus the default tile size.
public struct TileBoard: Hashable, Sendable {
    public var defaultSize: TileSize
    public var sections: [TileSection]

    public init(defaultSize: TileSize = .medium, sections: [TileSection] = []) {
        self.defaultSize = defaultSize
        self.sections = sections
    }

    public var allTiles: [Tile] { sections.flatMap(\.tiles) }

    public func tile(id: Tile.ID) -> Tile? {
        allTiles.first { $0.id == id }
    }

    /// Removes a tile and reports where it was. nil when no tile has that id.
    @discardableResult
    public mutating func remove(tileID: Tile.ID) -> RemovedTile? {
        for s in sections.indices {
            if let i = sections[s].tiles.firstIndex(where: { $0.id == tileID }) {
                let tile = sections[s].tiles.remove(at: i)
                return RemovedTile(tile: tile, sectionTitle: sections[s].title, index: i)
            }
        }
        return nil
    }

    /// Puts a removed tile back at the end of its section. When that section
    /// is gone, it goes to the end of the unnamed top section (created if needed).
    public mutating func restore(_ removed: RemovedTile) {
        if let s = sections.firstIndex(where: { $0.title == removed.sectionTitle }) {
            sections[s].tiles.append(removed.tile)
        } else if let top = sections.firstIndex(where: { $0.title == nil }) {
            sections[top].tiles.append(removed.tile)
        } else {
            sections.insert(TileSection(title: nil, tiles: [removed.tile]), at: 0)
        }
    }

    /// Replaces the tile with the same id. false when no tile has that id.
    @discardableResult
    public mutating func update(_ tile: Tile) -> Bool {
        for s in sections.indices {
            if let i = sections[s].tiles.firstIndex(where: { $0.id == tile.id }) {
                sections[s].tiles[i] = tile
                return true
            }
        }
        return false
    }
}
