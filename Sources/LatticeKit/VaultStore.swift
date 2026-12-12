import Foundation
import Observation

/// The open vault as the app sees it: topics with their notes and boards, kept
/// in step with the disk. Every change goes through here: it edits the file,
/// writes it, then updates `topics`. Each board's `TileFile` stays in memory,
/// so tile IDs don't change between edits.
@MainActor @Observable
public final class VaultStore {
    public let vault: Vault
    public private(set) var topics: [Topic] = []
    @ObservationIgnored private var boards: [String: TileFile] = [:]

    public init(vault: Vault) throws {
        self.vault = vault
        try syncTopics(reloading: nil)
    }

    public var root: URL { vault.root }
    public var expanded: [Topic.ID] { vault.state.expanded }

    public func topic(_ id: Topic.ID) -> Topic? {
        topics.first { $0.id == id }
    }

    /// Where a file tile's file is on disk.
    public func fileURL(for tile: Tile, in topic: Topic.ID) -> URL? {
        switch tile.target {
        case .web: nil
        case .copiedFile(let path): vault.topicURL(topic).appending(path: path)
        case .linkedFile(let url): url
        }
    }

    // MARK: - Loading

    /// Reads every topic again.
    public func reload() throws {
        try syncTopics(reloading: nil)
    }

    /// Reloads the topics that outside changes touched. Returns false when every path was Lattice's own write.
    @discardableResult
    public func applyExternalChanges(_ paths: [String]) throws -> Bool {
        let changed = vault.externalChanges(paths)
        guard !changed.isEmpty else { return false }
        let prefix = vault.root.path + "/"
        let affected = Set(changed.compactMap { $0.dropFirst(prefix.count).split(separator: "/").first.map(String.init) })
        try syncTopics(reloading: affected)
        return true
    }

    /// Puts `topics` in the vault's order, reading the topics in `reloading`
    /// (nil: all) and any that are new. Unchanged topics keep their tile IDs.
    private func syncTopics(reloading changed: Set<Topic.ID>?) throws {
        let names = try vault.topicNames()
        let current = Dictionary(topics.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        topics = try names.map { id in
            if let topic = current[id], changed?.contains(id) == false { return topic }
            return try loadTopic(id)
        }
        let present = Set(names)
        boards = boards.filter { present.contains(String($0.key.split(separator: "/").last ?? "")) }
    }

    private func loadTopic(_ id: Topic.ID) throws -> Topic {
        let links = try vault.readTileFile(.links, in: id)
        let files = try vault.readTileFile(.files, in: id)
        boards[key(.links, id)] = links
        boards[key(.files, id)] = files
        return Topic(name: id, notes: try readNotes(id), links: links.board, files: files.board)
    }

    private func readNotes(_ topic: Topic.ID) throws -> [Note] {
        try vault.noteNames(in: topic).map { Note(fileName: $0, body: try vault.readNote($0, in: topic)) }
    }

    private func reloadNotes(_ topic: Topic.ID) throws {
        guard let i = topics.firstIndex(where: { $0.id == topic }) else { return }
        topics[i].notes = try readNotes(topic)
    }

    // MARK: - Topics

    @discardableResult
    public func createTopic(named name: String) throws -> Topic.ID {
        let id = try vault.createTopic(named: name)
        try syncTopics(reloading: [id])
        return id
    }

    @discardableResult
    public func renameTopic(_ id: Topic.ID, to name: String) throws -> Topic.ID {
        let newID = try vault.renameTopic(id, to: name)
        try syncTopics(reloading: [newID])
        return newID
    }

    public func trashTopic(_ id: Topic.ID) throws {
        try vault.trashTopic(id)
        try syncTopics(reloading: [])
    }

    /// Puts the topic where `target` is now.
    public func moveTopic(_ id: Topic.ID, onto target: Topic.ID) throws {
        guard id != target, let index = try vault.topicNames().firstIndex(of: target) else { return }
        try vault.moveTopic(id, to: index)
        try syncTopics(reloading: [])
    }

    public func setExpanded(_ ids: [Topic.ID]) throws {
        try vault.setExpanded(ids)
    }

    // MARK: - Notes

    @discardableResult
    public func createNote(titled title: String, in topic: Topic.ID) throws -> Note.ID {
        let id = try vault.createNote(titled: title, in: topic)
        try reloadNotes(topic)
        return id
    }

    @discardableResult
    public func renameNote(_ id: Note.ID, in topic: Topic.ID, to title: String) throws -> Note.ID {
        let newID = try vault.renameNote(id, in: topic, to: title)
        try reloadNotes(topic)
        return newID
    }

    public func trashNote(_ id: Note.ID, in topic: Topic.ID) throws {
        try vault.trashNote(id, in: topic)
        try reloadNotes(topic)
    }

    /// Autosave: writes a note's text and updates its body here, without reading anything back.
    public func saveNote(_ body: String, note: Note.ID, in topic: Topic.ID) throws {
        try vault.writeNote(body, note: note, in: topic)
        if let t = topics.firstIndex(where: { $0.id == topic }),
           let n = topics[t].notes.firstIndex(where: { $0.id == note }) {
            topics[t].notes[n].body = body
        }
    }

    /// Writes another app's version of a note next to it as `<title> (conflict).md`.
    @discardableResult
    public func saveConflictCopy(_ body: String, of note: Note.ID, in topic: Topic.ID) throws -> Note.ID {
        let title = (note as NSString).deletingPathExtension
        let id = try vault.createNote(titled: "\(title) (conflict)", in: topic, body: body)
        try reloadNotes(topic)
        return id
    }

    public func saveAsset(_ data: Data, named name: String, in topic: Topic.ID) throws -> String {
        try vault.writeAsset(data, named: name, in: topic)
    }

    /// Moves a note to where `target` is now in `destination`, or to its end when
    /// `target` is nil. Returns the note's ID afterwards (" 2" on a name clash).
    @discardableResult
    public func moveNote(_ id: Note.ID, from source: Topic.ID, to destination: Topic.ID, onto target: Note.ID?) throws -> Note.ID {
        guard id != target || source != destination else { return id }
        let index = try target.flatMap { try vault.noteNames(in: destination).firstIndex(of: $0) }
        var newID = id
        if source != destination {
            newID = try vault.moveNote(id, from: source, to: destination)
        }
        if let index {
            try vault.moveNoteInOrder(newID, in: destination, to: index)
        }
        try reloadNotes(source)
        if source != destination { try reloadNotes(destination) }
        return newID
    }

    // MARK: - Tiles

    public func updateTile(_ tile: Tile, kind: BoardKind, in topic: Topic.ID) throws {
        try edit(kind, in: topic) { _ = $0.updateTile(tile) }
    }

    /// Removes a tile. A copied file goes to the Trash with it; links and linked files only lose their tile.
    @discardableResult
    public func removeTile(_ id: Tile.ID, kind: BoardKind, in topic: Topic.ID) throws -> RemovedTile? {
        guard let tile = self.topic(topic)?[kind].tile(id: id) else { return nil }
        if case .copiedFile(let path) = tile.target,
           FileManager.default.fileExists(atPath: vault.topicURL(topic).appending(path: path).path) {
            try vault.trashFile(path, in: topic)
        }
        var removed: RemovedTile?
        try edit(kind, in: topic) { removed = $0.removeTile(id: id) }
        return removed
    }

    /// Puts a removed tile back at the end of its section, or of the top section when that section is gone.
    public func restore(_ removed: RemovedTile, kind: BoardKind, in topic: Topic.ID) throws {
        try edit(kind, in: topic) { file in
            let exists = file.board.sections.contains { $0.title == removed.sectionTitle }
            file.insertTile(removed.tile, inSection: exists ? removed.sectionTitle : nil)
        }
    }

    /// Adds a link at the end of the top section, titled with its host until a page title arrives.
    @discardableResult
    public func addLink(_ url: URL, title: String? = nil, in topic: Topic.ID) throws -> Tile.ID {
        let tile = Tile(title: title ?? url.host() ?? url.absoluteString, target: .web(url))
        try edit(.links, in: topic) { $0.insertTile(tile, inSection: nil) }
        return tile.id
    }

    /// Moves a tile to where `target` is now in `section`, or to the section's end when `target` is nil.
    public func moveTile(_ id: Tile.ID, kind: BoardKind, in topic: Topic.ID, toSection section: String?, onto target: Tile.ID?) throws {
        guard id != target else { return }
        try edit(kind, in: topic) { file in
            let tiles = file.board.sections.first { $0.title == section }?.tiles ?? []
            file.moveTile(id: id, toSection: section, at: target.flatMap { t in tiles.firstIndex { $0.id == t } })
        }
    }

    public func setDefaultSize(_ size: TileSize, kind: BoardKind, in topic: Topic.ID) throws {
        try edit(kind, in: topic) { $0.setDefaultSize(size) }
    }

    // MARK: - Sections

    public func addSection(_ title: String, kind: BoardKind, in topic: Topic.ID) throws {
        try edit(kind, in: topic) { $0.addSection(title) }
    }

    public func renameSection(_ id: TileSection.ID, to title: String, kind: BoardKind, in topic: Topic.ID) throws {
        try edit(kind, in: topic) { $0.renameSection(id: id, to: title) }
    }

    /// Removes a section's heading; its tiles move to the end of the top section.
    public func removeSection(_ id: TileSection.ID, kind: BoardKind, in topic: Topic.ID) throws {
        try edit(kind, in: topic) { file in
            for tile in file.removeSection(id: id) { file.insertTile(tile, inSection: nil) }
        }
    }

    public func moveSection(_ id: TileSection.ID, by offset: Int, kind: BoardKind, in topic: Topic.ID) throws {
        try edit(kind, in: topic) { $0.moveSection(id: id, by: offset) }
    }

    // MARK: - Helpers

    private func key(_ kind: BoardKind, _ topic: Topic.ID) -> String { "\(kind.rawValue)/\(topic)" }

    /// Changes a board's file, writes it, and only then updates what the UI shows.
    private func edit(_ kind: BoardKind, in topic: Topic.ID, _ change: (inout TileFile) -> Void) throws {
        let k = key(kind, topic)
        var file = boards[k] ?? .empty(kind: kind)
        change(&file)
        try vault.writeTileFile(file, in: topic)
        boards[k] = file
        if let i = topics.firstIndex(where: { $0.id == topic }) { topics[i][kind] = file.board }
    }
}
