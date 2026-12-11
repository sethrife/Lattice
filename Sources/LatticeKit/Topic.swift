import Foundation

/// A Markdown note. `id` is the file name, unique within its topic.
public struct Note: Identifiable, Hashable, Sendable {
    public let id: String
    public var body: String

    public init(fileName: String, body: String) {
        self.id = fileName
        self.body = body
    }

    public var title: String { (id as NSString).deletingPathExtension }
}

/// A topic: one folder in the vault with notes, a Links board, and a Files board.
public struct Topic: Identifiable, Hashable, Sendable {
    /// The folder name.
    public let id: String
    public var notes: [Note]
    public var links: TileBoard
    public var files: TileBoard

    public init(name: String, notes: [Note] = [], links: TileBoard = TileBoard(), files: TileBoard = TileBoard()) {
        self.id = name
        self.notes = notes
        self.links = links
        self.files = files
    }

    public var name: String { id }

    public subscript(kind: BoardKind) -> TileBoard {
        get { kind == .links ? links : files }
        set {
            if kind == .links { links = newValue } else { files = newValue }
        }
    }
}

/// A link or linked-file tile in Recently Deleted.
public struct DeletedTile: Identifiable, Hashable, Sendable {
    public let id: UUID
    public var removed: RemovedTile
    public var topicID: Topic.ID
    public var kind: BoardKind
    public var deletedAt: Date

    public init(id: UUID = UUID(), removed: RemovedTile, topicID: Topic.ID, kind: BoardKind, deletedAt: Date = .now) {
        self.id = id
        self.removed = removed
        self.topicID = topicID
        self.kind = kind
        self.deletedAt = deletedAt
    }
}
