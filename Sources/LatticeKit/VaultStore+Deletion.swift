import Foundation

/// Something to delete: a note, a whole topic, or a tile.
public enum DeletionTarget: Hashable, Sendable {
    case note(Topic.ID, Note.ID)
    case topic(Topic.ID)
    case tile(BoardKind, Topic.ID, Tile.ID)
}

/// One delete of one or more items (spec §3.8): what was removed and where it was,
/// so undo can put each back exactly, and redo can delete the same targets again.
public struct Deletion: Sendable {
    public enum Item: Sendable {
        case note(topic: Topic.ID, id: Note.ID, trashed: URL?, index: Int)
        case topic(id: Topic.ID, trashed: URL?, index: Int, noteOrder: [String]?, expanded: Bool)
        case tile(kind: BoardKind, topic: Topic.ID, removed: RemovedTile, trashedFile: URL?, entry: DeletedTile.ID?)
    }

    public let targets: [DeletionTarget]
    public internal(set) var items: [Item] = []
    /// What couldn't be deleted, and why.
    public internal(set) var failures: [String] = []
}

extension VaultStore {
    /// Recently Deleted keeps entries this long.
    public nonisolated static let keepDeletedFor: TimeInterval = 30 * 24 * 60 * 60

    func loadRecentlyDeleted(now: Date) throws {
        let all = DeletedTilesFile.parse(vault.readDeletedTiles() ?? "")
        let kept = all.filter { now.timeIntervalSince($0.deletedAt) < Self.keepDeletedFor }
        recentlyDeleted = kept.reversed()
        if kept.count != all.count { try saveRecentlyDeleted() }
    }

    func saveRecentlyDeleted() throws {
        try vault.writeDeletedTiles(DeletedTilesFile.serialize(recentlyDeleted.reversed()))
    }

    /// Deletes everything in `targets` as one action. Notes, copied files, and topics go to
    /// the Trash; link and linked-file tiles go to Recently Deleted. Failures are listed, not thrown.
    public func delete(_ targets: [DeletionTarget], now: Date = .now) -> Deletion {
        var deletion = Deletion(targets: targets)
        var entries: [DeletedTile] = []
        var topicsChanged = false
        // Tiles, then notes, then topics, so nothing goes out from under another target.
        let ordered = targets.filter { if case .tile = $0 { true } else { false } }
            + targets.filter { if case .note = $0 { true } else { false } }
            + targets.filter { if case .topic = $0 { true } else { false } }
        for target in ordered {
            do {
                switch target {
                case .tile(let kind, let topic, let id):
                    guard let tile = self.topic(topic)?[kind].tile(id: id) else { continue }
                    var trashed: URL?
                    if case .copiedFile(let path) = tile.target, !isMissing(tile, in: topic) {
                        trashed = try vault.trashFile(path, in: topic)
                    }
                    var removed: RemovedTile?
                    try edit(kind, in: topic) { removed = $0.removeTile(id: id) }
                    guard let removed else { continue }
                    var entryID: DeletedTile.ID?
                    if !isCopied(tile) {
                        let entry = DeletedTile(removed: removed, topicID: topic, kind: kind, deletedAt: now)
                        entries.append(entry)
                        entryID = entry.id
                    }
                    deletion.items.append(.tile(kind: kind, topic: topic, removed: removed, trashedFile: trashed, entry: entryID))
                case .note(let topic, let id):
                    let index = try vault.noteNames(in: topic).firstIndex(of: id) ?? 0
                    let trashed = try vault.trashNote(id, in: topic)
                    try reloadNotes(topic)
                    deletion.items.append(.note(topic: topic, id: id, trashed: trashed, index: index))
                case .topic(let id):
                    let index = try vault.topicNames().firstIndex(of: id) ?? 0
                    let noteOrder = vault.state.noteOrder[id]
                    let expanded = vault.state.expanded.contains(id)
                    let trashed = try vault.trashTopic(id)
                    topicsChanged = true
                    deletion.items.append(.topic(id: id, trashed: trashed, index: index, noteOrder: noteOrder, expanded: expanded))
                }
            } catch {
                deletion.failures.append(error.localizedDescription)
            }
        }
        if topicsChanged {
            do { try syncTopics(reloading: []) } catch { deletion.failures.append(error.localizedDescription) }
        }
        if !entries.isEmpty {
            recentlyDeleted.insert(contentsOf: entries.reversed(), at: 0)
            do { try saveRecentlyDeleted() } catch { deletion.failures.append(error.localizedDescription) }
        }
        return deletion
    }

    /// Puts back what a delete removed: notes and files from the Trash to their old paths,
    /// tiles to their old section and position. Returns why anything couldn't come back.
    @discardableResult
    public func undo(_ deletion: Deletion) -> [String] {
        var problems: [String] = []
        var restoredEntries = Set<DeletedTile.ID>()
        var restoredTopics = Set<Topic.ID>()
        for item in deletion.items.reversed() {
            do {
                switch item {
                case .tile(let kind, let topic, let removed, let trashedFile, let entry):
                    guard self.topic(topic) != nil else {
                        throw CocoaError(.fileNoSuchFile, userInfo: [NSLocalizedDescriptionKey: "The topic “\(topic)” no longer exists, so “\(removed.tile.displayTitle)” wasn’t put back."])
                    }
                    if case .copiedFile(let path) = removed.tile.target, trashedFile != nil {
                        try vault.putBack(trashedFile, to: vault.topicURL(topic).appending(path: path))
                    }
                    try edit(kind, in: topic) { file in
                        let exists = file.board.sections.contains { $0.title == removed.sectionTitle }
                        file.insertTile(removed.tile, inSection: exists ? removed.sectionTitle : nil, at: exists ? removed.index : nil)
                    }
                    if let entry { restoredEntries.insert(entry) }
                case .note(let topic, let id, let trashed, let index):
                    try vault.putBack(trashed, to: vault.noteURL(id, in: topic))
                    try vault.moveNoteInOrder(id, in: topic, to: index)
                    try reloadNotes(topic)
                case .topic(let id, let trashed, let index, let noteOrder, let expanded):
                    try vault.putBack(trashed, to: vault.topicURL(id))
                    try vault.restoreTopicState(id, index: index, noteOrder: noteOrder, expanded: expanded)
                    restoredTopics.insert(id)
                    try syncTopics(reloading: [id])
                }
            } catch {
                problems.append(error.localizedDescription)
            }
        }
        if !restoredEntries.isEmpty {
            recentlyDeleted.removeAll { restoredEntries.contains($0.id) }
            do { try saveRecentlyDeleted() } catch { problems.append(error.localizedDescription) }
        }
        return problems
    }

    /// Recently Deleted › Restore: back to the end of each tile's section (or the top section).
    /// Tiles whose topic is gone stay put and are returned, unless `topic` says where they go.
    @discardableResult
    public func restoreDeleted(_ ids: Set<DeletedTile.ID>, to topic: Topic.ID? = nil) throws -> [DeletedTile] {
        var homeless: [DeletedTile] = []
        var restored = Set<DeletedTile.ID>()
        var failure: (any Error)?
        for item in recentlyDeleted.reversed() where ids.contains(item.id) {
            let destination = topic ?? item.topicID
            guard self.topic(destination) != nil else {
                homeless.append(item)
                continue
            }
            do {
                try restore(item.removed, kind: item.kind, in: destination)
                restored.insert(item.id)
            } catch {
                failure = error
                break
            }
        }
        if !restored.isEmpty {
            recentlyDeleted.removeAll { restored.contains($0.id) }
            try saveRecentlyDeleted()
        }
        if let failure { throw failure }
        return homeless
    }

    public func deletePermanently(_ ids: Set<DeletedTile.ID>) throws {
        recentlyDeleted.removeAll { ids.contains($0.id) }
        try saveRecentlyDeleted()
    }

    private func isCopied(_ tile: Tile) -> Bool {
        if case .copiedFile = tile.target { true } else { false }
    }
}
