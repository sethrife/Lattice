import AppKit
import LatticeKit

/// A board: one topic's Links or Files.
struct BoardRef: Hashable {
    let topic: Topic.ID
    let kind: BoardKind
}

/// Several items about to be deleted, waiting for an OK.
struct PendingDeletion: Identifiable {
    let id = UUID()
    let targets: [DeletionTarget]
    let title: String
    let message: String
}

/// Recently Deleted tiles whose topic is gone, waiting for a topic to go to.
struct RestoreChoice: Identifiable {
    let id = UUID()
    let ids: Set<DeletedTile.ID>
    let topicName: String
}

/// Selecting, deleting, undoing, and Recently Deleted (spec §3.8).
extension AppModel {
    // MARK: - Selecting tiles

    /// A click opens the tile; ⌘-click toggles it in the selection, Shift-click adds the range from the last one.
    func clickTile(_ tile: Tile, kind: BoardKind, in topicID: Topic.ID, order: [Tile.ID], modifiers: NSEvent.ModifierFlags? = nil) {
        let flags = (modifiers ?? NSEvent.modifierFlags).intersection([.command, .shift])
        guard !flags.isEmpty else {
            clearTileSelection()
            open(tile, in: topicID)
            return
        }
        let board = BoardRef(topic: topicID, kind: kind)
        if tileSelectionBoard != board {
            selectedTiles = []
            tileAnchor = nil
            tileSelectionBoard = board
        }
        if flags.contains(.shift), let anchor = tileAnchor,
           let from = order.firstIndex(of: anchor), let to = order.firstIndex(of: tile.id) {
            selectedTiles.formUnion(order[min(from, to)...max(from, to)])
        } else if selectedTiles.contains(tile.id) {
            selectedTiles.remove(tile.id)
        } else {
            selectedTiles.insert(tile.id)
            tileAnchor = tile.id
        }
        if selectedTiles.isEmpty { clearTileSelection() }
    }

    func clearTileSelection() {
        if !selectedTiles.isEmpty { selectedTiles = [] }
        if tileSelectionBoard != nil { tileSelectionBoard = nil }
        tileAnchor = nil
    }

    func isSelected(_ tile: Tile, kind: BoardKind, in topicID: Topic.ID) -> Bool {
        tileSelectionBoard == BoardRef(topic: topicID, kind: kind) && selectedTiles.contains(tile.id)
    }

    // MARK: - Deleting

    /// What ⌫ and Edit › Delete act on: selected tiles, else selected notes.
    var deletionTargets: [DeletionTarget] {
        if let board = tileSelectionBoard, !selectedTiles.isEmpty {
            let order = topic(board.topic)?[board.kind].allTiles.map(\.id) ?? []
            return order.filter(selectedTiles.contains).map { .tile(board.kind, board.topic, $0) }
        }
        return sidebarSelection.compactMap { row in
            if case .note(let topic, let note) = row { .note(topic, note) } else { nil }
        }
    }

    /// One item goes at once; several ask first, naming the count.
    func deleteSelection() {
        let targets = deletionTargets
        guard !targets.isEmpty else {
            NSSound.beep()
            return
        }
        guard targets.count > 1 else {
            delete(targets)
            return
        }
        let notes = targets.filter { if case .note = $0 { true } else { false } }.count
        let noun = notes == targets.count ? "notes" : notes == 0 ? "tiles" : "items"
        let message = notes == targets.count
            ? "They go to the Trash. You can undo this."
            : "Links and linked files go to Recently Deleted, and copied files to the Trash. You can undo this."
        pendingDeletion = PendingDeletion(targets: targets, title: "Delete \(targets.count) \(noun)?", message: message)
    }

    /// Deletes as one step that Edit › Undo puts back.
    func delete(_ targets: [DeletionTarget]) {
        guard let store else { return }
        pendingDeletion = nil
        topicToTrash = nil
        // Save typing first, so undo brings back the latest text.
        for target in targets {
            switch target {
            case .note(let topic, let note):
                if let current = editor.current, current.topic == topic, current.note == note { editor.close() }
                editor.discardUnsaved(topic, note)
            case .topic(let topic):
                if editor.current?.topic == topic { editor.close() }
                editor.discardUnsaved(topic)
            case .tile(_, _, let id):
                if editingTileID == id { editingTileID = nil }
            }
        }
        let deletion = store.delete(targets)
        afterChange()
        if !deletion.failures.isEmpty {
            banner = Banner(title: deletion.items.isEmpty ? "Couldn’t delete" : "Some items weren’t deleted",
                                 message: deletion.failures.joined(separator: "\n"))
        }
        guard !deletion.items.isEmpty else { return }
        undoManager?.registerUndo(withTarget: self) { model in
            MainActor.assumeIsolated { model.undoDelete(deletion) }
        }
        undoManager?.setActionName(Self.actionName(for: deletion.targets))
    }

    private func undoDelete(_ deletion: Deletion) {
        guard let store else { return }
        let problems = store.undo(deletion)
        afterChange()
        undoManager?.registerUndo(withTarget: self) { model in
            MainActor.assumeIsolated { model.delete(deletion.targets) }
        }
        undoManager?.setActionName(Self.actionName(for: deletion.targets))
        if !problems.isEmpty {
            banner = Banner(title: "Some items couldn’t be put back", message: problems.joined(separator: "\n"))
        }
    }

    private func afterChange() {
        clearTileSelection()
        let kept = sidebarSelection.filter { row in
            switch row {
            case .note(let topic, let note): self.topic(topic)?.notes.contains { $0.id == note } == true
            case .links(let topic), .files(let topic): self.topic(topic) != nil
            case .recentlyDeleted: true
            }
        }
        if kept != sidebarSelection {
            let topic = sidebarSelection.compactMap(\.topicID).first { self.topic($0) != nil }
            sidebarSelection = kept.isEmpty ? (topic ?? topics.first?.id).map { [.links($0)] } ?? [] : kept
        }
        repairSelection()
        editor.sendTitles()
    }

    private static func actionName(for targets: [DeletionTarget]) -> String {
        guard targets.count == 1, let target = targets.first else { return "Delete \(targets.count) Items" }
        switch target {
        case .note: return "Delete Note"
        case .topic: return "Delete Topic"
        case .tile: return "Delete Tile"
        }
    }

    /// Topics go to the Trash only after the confirmation `topicToTrash` shows.
    func trashTopic(_ id: Topic.ID) { delete([.topic(id)]) }

    func trashNote(_ id: Note.ID, in topic: Topic.ID) { delete([.note(topic, id)]) }

    /// Links and linked files go to Recently Deleted; a copied file goes to the Trash.
    func deleteTile(_ tileID: Tile.ID, kind: BoardKind, in topicID: Topic.ID) { delete([.tile(kind, topicID, tileID)]) }

    // MARK: - Recently Deleted

    /// Back to the end of each tile's section. Tiles whose topic is gone ask where to go.
    func restore(_ ids: Set<DeletedTile.ID>, to topic: Topic.ID? = nil) {
        restoreChoice = nil
        guard let homeless = perform("restore", { try $0.restoreDeleted(ids, to: topic) }), let first = homeless.first else { return }
        restoreChoice = RestoreChoice(ids: Set(homeless.map(\.id)), topicName: first.topicID)
    }

    func deletePermanently(_ ids: Set<DeletedTile.ID>) {
        perform("delete permanently") { try $0.deletePermanently(ids) }
    }

    // MARK: - Search

    /// ⌘K: the index catches up with any changes, then searches.
    func search(_ query: String) -> [SearchHit] {
        searchIndex.refresh(topics)
        return searchIndex.search(query)
    }
}
