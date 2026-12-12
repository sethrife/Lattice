import CryptoKit
import Foundation

/// Ordering and window state kept in `.lattice/state.json` (spec §4).
public struct VaultState: Codable, Equatable, Sendable {
    public var topicOrder: [String] = []
    public var noteOrder: [String: [String]] = [:]
    public var expanded: [String] = []

    public init() {}

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        topicOrder = try c.decodeIfPresent([String].self, forKey: .topicOrder) ?? []
        noteOrder = try c.decodeIfPresent([String: [String]].self, forKey: .noteOrder) ?? [:]
        expanded = try c.decodeIfPresent([String].self, forKey: .expanded) ?? []
    }
}

/// Reads and writes the vault folder: the only part of Lattice that touches the disk (spec §6).
@MainActor
public final class Vault {
    /// Moves an item to the Trash and returns where it went.
    public typealias Trash = (URL) throws -> URL?

    /// How long a folder Lattice created, moved, or trashed counts as its own change.
    static let ownWriteWindow: TimeInterval = 2

    public let root: URL
    public private(set) var state: VaultState
    private let trash: Trash
    /// Folders and moves Lattice made recently, by path.
    private var recentWrites: [String: Date] = [:]
    /// A fingerprint of what Lattice last wrote to each file. An event for a file
    /// that still matches is Lattice's own; anything else is another app's change.
    private var writtenContent: [String: SHA256Digest] = [:]
    /// Linked files' bookmarks, by path (`.lattice/bookmarks.json`).
    private lazy var bookmarks: [String: Data] = {
        guard let data = try? Data(contentsOf: bookmarksURL) else { return [:] }
        return (try? JSONDecoder().decode([String: Data].self, from: data)) ?? [:]
    }()
    private var fileManager: FileManager { .default }

    /// `trash` defaults to the macOS Trash; tests pass their own.
    public init(root: URL, trash: Trash? = nil) {
        let resolved = Self.canonical(root)
        self.root = resolved
        self.trash = trash ?? { url in
            var result: NSURL?
            try FileManager.default.trashItem(at: url, resultingItemURL: &result)
            return result as URL?
        }
        state = Self.readState(resolved.appending(path: ".lattice/state.json"))
    }

    // MARK: - Paths

    var stateURL: URL { root.appending(path: ".lattice/state.json") }
    var bookmarksURL: URL { root.appending(path: ".lattice/bookmarks.json") }
    var deletedTilesURL: URL { root.appending(path: ".lattice/deleted-tiles.md") }

    public func topicURL(_ topic: Topic.ID) -> URL {
        root.appending(path: topic, directoryHint: .isDirectory)
    }

    public func noteURL(_ note: Note.ID, in topic: Topic.ID) -> URL {
        topicURL(topic).appending(path: note)
    }

    public func boardURL(_ kind: BoardKind, in topic: Topic.ID) -> URL {
        topicURL(topic).appending(path: kind == .links ? "_links.md" : "_files.md")
    }

    // MARK: - Reading

    /// Topic folders in saved order, then any others by name.
    public func topicNames() throws -> [Topic.ID] {
        let items = try fileManager.contentsOfDirectory(at: root, includingPropertiesForKeys: [.isDirectoryKey],
                                                        options: [.skipsHiddenFiles])
        return Self.ordered(items.filter(Self.isDirectory).map(\.lastPathComponent), saved: state.topicOrder)
    }

    /// A topic's notes in saved order, then any others by name.
    public func noteNames(in topic: Topic.ID) throws -> [Note.ID] {
        let items = try fileManager.contentsOfDirectory(at: topicURL(topic), includingPropertiesForKeys: [.isDirectoryKey],
                                                        options: [.skipsHiddenFiles])
        let names = items
            .filter { !Self.isDirectory($0) && $0.pathExtension.lowercased() == "md" }
            .map(\.lastPathComponent)
            .filter { $0 != "_links.md" && $0 != "_files.md" }
        return Self.ordered(names, saved: state.noteOrder[topic] ?? [])
    }

    public func readNote(_ note: Note.ID, in topic: Topic.ID) throws -> String {
        try String(contentsOf: noteURL(note, in: topic), encoding: .utf8)
    }

    /// The topic's `_links.md` or `_files.md`, or an empty one. For Files, copies in
    /// `files/` that the file doesn't list are added to the top section (spec §3 item 7).
    public func readTileFile(_ kind: BoardKind, in topic: Topic.ID) throws -> TileFile {
        let url = boardURL(kind, in: topic)
        var file = fileManager.fileExists(atPath: url.path)
            ? TileFile(kind: kind, text: try String(contentsOf: url, encoding: .utf8))
            : TileFile.empty(kind: kind)
        guard kind == .files else { return file }
        let filesDir = topicURL(topic).appending(path: "files", directoryHint: .isDirectory)
        let present = ((try? fileManager.contentsOfDirectory(atPath: filesDir.path)) ?? [])
            .filter { !$0.hasPrefix(".") }
            .sorted { $0.localizedStandardCompare($1) == .orderedAscending }
        let listed = Set(file.board.allTiles.compactMap { tile -> String? in
            if case .copiedFile(let path) = tile.target { (path as NSString).lastPathComponent } else { nil }
        })
        for name in present where !listed.contains(name) {
            file.insertTile(Tile(title: (name as NSString).deletingPathExtension,
                                 target: .copiedFile(relativePath: "files/\(name)")), inSection: nil)
        }
        return file
    }

    /// Every topic with its notes and boards.
    public func loadTopics() throws -> [Topic] {
        try topicNames().map { id in
            Topic(name: id,
                  notes: try noteNames(in: id).map { Note(fileName: $0, body: try readNote($0, in: id)) },
                  links: try readTileFile(.links, in: id).board,
                  files: try readTileFile(.files, in: id).board)
        }
    }

    // MARK: - Writing files

    public func writeNote(_ body: String, note: Note.ID, in topic: Topic.ID) throws {
        try write(Data(body.utf8), to: noteURL(note, in: topic))
    }

    public func writeTileFile(_ file: TileFile, in topic: Topic.ID) throws {
        try write(Data(file.text.utf8), to: boardURL(file.kind, in: topic))
    }

    // MARK: - Topics

    @discardableResult
    public func createTopic(named name: String) throws -> Topic.ID {
        let order = try topicNames()
        let id = uniqueName(Self.sanitize(name), in: root)
        try fileManager.createDirectory(at: topicURL(id), withIntermediateDirectories: false)
        recordWrite(topicURL(id))
        state.topicOrder = order + [id]
        try saveState()
        return id
    }

    @discardableResult
    public func renameTopic(_ id: Topic.ID, to name: String) throws -> Topic.ID {
        let newID = uniqueName(Self.sanitize(name), in: root, allowing: id)
        guard newID != id else { return id }
        try move(topicURL(id), to: topicURL(newID))
        state.topicOrder = state.topicOrder.map { $0 == id ? newID : $0 }
        if let notes = state.noteOrder.removeValue(forKey: id) { state.noteOrder[newID] = notes }
        state.expanded = state.expanded.map { $0 == id ? newID : $0 }
        try saveState()
        return newID
    }

    /// Moves the topic folder to the Trash; returns where it went.
    @discardableResult
    public func trashTopic(_ id: Topic.ID) throws -> URL? {
        let url = topicURL(id)
        let trashed = try trash(url)
        recordWrite(url)
        state.topicOrder.removeAll { $0 == id }
        state.noteOrder[id] = nil
        state.expanded.removeAll { $0 == id }
        try saveState()
        return trashed
    }

    public func moveTopic(_ id: Topic.ID, to index: Int) throws {
        state.topicOrder = Self.moving(id, to: index, in: try topicNames())
        try saveState()
    }

    // MARK: - Notes

    /// Creates `<title>.md` (" 2", " 3"… on a clash) at the end of the topic.
    @discardableResult
    public func createNote(titled title: String, in topic: Topic.ID, body: String = "") throws -> Note.ID {
        let order = try noteNames(in: topic)
        let id = uniqueName(Self.noteBase(title), extension: "md", in: topicURL(topic))
        try write(Data(body.utf8), to: noteURL(id, in: topic))
        state.noteOrder[topic] = order + [id]
        try saveState()
        return id
    }

    @discardableResult
    public func renameNote(_ id: Note.ID, in topic: Topic.ID, to title: String) throws -> Note.ID {
        let newID = uniqueName(Self.noteBase(title), extension: "md", in: topicURL(topic), allowing: id)
        guard newID != id else { return id }
        let order = try noteNames(in: topic)
        try move(noteURL(id, in: topic), to: noteURL(newID, in: topic))
        state.noteOrder[topic] = order.map { $0 == id ? newID : $0 }
        try saveState()
        return newID
    }

    /// Moves a note to the end of another topic.
    @discardableResult
    public func moveNote(_ id: Note.ID, from source: Topic.ID, to destination: Topic.ID) throws -> Note.ID {
        let newID = uniqueName((id as NSString).deletingPathExtension, extension: "md", in: topicURL(destination))
        let sourceOrder = try noteNames(in: source)
        let destinationOrder = try noteNames(in: destination)
        try move(noteURL(id, in: source), to: noteURL(newID, in: destination))
        state.noteOrder[source] = sourceOrder.filter { $0 != id }
        state.noteOrder[destination] = destinationOrder + [newID]
        try saveState()
        return newID
    }

    /// Moves the note to the Trash; returns where it went.
    @discardableResult
    public func trashNote(_ id: Note.ID, in topic: Topic.ID) throws -> URL? {
        let url = noteURL(id, in: topic)
        let trashed = try trash(url)
        recordWrite(url)
        state.noteOrder[topic]?.removeAll { $0 == id }
        try saveState()
        return trashed
    }

    /// Saves an image pasted into a note as `<topic>/assets/<name>` (" 2", " 3"… on a clash)
    /// and returns its path relative to the topic, for the note's Markdown.
    public func writeAsset(_ data: Data, named name: String, in topic: Topic.ID) throws -> String {
        let directory = topicURL(topic).appending(path: "assets", directoryHint: .isDirectory)
        let ext = (name as NSString).pathExtension
        let file = uniqueName(Self.sanitize((name as NSString).deletingPathExtension), extension: ext.isEmpty ? nil : ext, in: directory)
        try write(data, to: directory.appending(path: file))
        return "assets/\(file)"
    }

    // MARK: - Files

    /// Files bigger than this aren't copied without asking (spec §3.7).
    public nonisolated static let largeFileSize = 50 * 1024 * 1024

    /// Over 50 MB: Lattice asks whether to copy the file or link to it.
    public nonisolated static func isLarge(_ url: URL) -> Bool {
        ((try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0) > largeFileSize
    }

    /// Copies a file into `<topic>/files/` (" 2", " 3"… on a clash), leaving the
    /// original alone, and returns its path relative to the topic.
    public func importFile(_ source: URL, in topic: Topic.ID, named name: String? = nil) throws -> String {
        let directory = topicURL(topic).appending(path: "files", directoryHint: .isDirectory)
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        let fileName = name ?? source.lastPathComponent
        let ext = (fileName as NSString).pathExtension
        let unique = uniqueName(Self.sanitize((fileName as NSString).deletingPathExtension), extension: ext.isEmpty ? nil : ext, in: directory)
        let target = directory.appending(path: unique)
        try fileManager.copyItem(at: source, to: target)
        recordWrite(target)
        return "files/\(unique)"
    }

    /// Renames a topic's file, keeping its extension; returns its new relative path.
    public func renameFile(_ relativePath: String, to base: String, in topic: Topic.ID) throws -> String {
        let source = topicURL(topic).appending(path: relativePath)
        let directory = source.deletingLastPathComponent()
        let ext = source.pathExtension
        let current = source.lastPathComponent
        let unique = uniqueName(Self.sanitize(base), extension: ext.isEmpty ? nil : ext, in: directory, allowing: current)
        guard unique != current else { return relativePath }
        try move(source, to: directory.appending(path: unique))
        let folder = (relativePath as NSString).deletingLastPathComponent
        return folder.isEmpty ? unique : "\(folder)/\(unique)"
    }

    /// Remembers a linked file with a macOS bookmark, so it can be found after it moves.
    public func saveBookmark(for url: URL) throws {
        bookmarks[url.path] = try url.bookmarkData()
        try saveBookmarks()
    }

    /// Where a linked file went, when it's no longer at `url`: its bookmark's answer,
    /// unless that's the Trash. The bookmark is filed under the new path.
    public func locateMovedFile(_ url: URL) throws -> URL? {
        guard !fileManager.fileExists(atPath: url.path), let data = bookmarks[url.path] else { return nil }
        var stale = false
        guard let found = try? URL(resolvingBookmarkData: data, options: [.withoutUI, .withoutMounting], bookmarkDataIsStale: &stale),
              found.path != url.path, !found.path.contains("/.Trash/"),
              fileManager.fileExists(atPath: found.path) else { return nil }
        bookmarks[url.path] = nil
        bookmarks[found.path] = (try? found.bookmarkData()) ?? data
        try saveBookmarks()
        return found
    }

    private func saveBookmarks() throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try write(try encoder.encode(bookmarks), to: bookmarksURL)
    }

    // MARK: - Undoing deletes

    /// Why something couldn't be put back. Nothing is ever overwritten.
    public enum PutBackError: LocalizedError {
        case notInTrash(String)
        case occupied(String)

        public var errorDescription: String? {
            switch self {
            case .notInTrash(let name): "“\(name)” is no longer in the Trash, so it can’t be put back."
            case .occupied(let name): "Something named “\(name)” is already where it was, so it wasn’t put back."
            }
        }
    }

    /// Moves a trashed note, file, or topic folder back to where it was.
    public func putBack(_ trashed: URL?, to original: URL) throws {
        let name = original.hasDirectoryPath ? original.lastPathComponent : original.deletingPathExtension().lastPathComponent
        guard let trashed, fileManager.fileExists(atPath: trashed.path) else { throw PutBackError.notInTrash(name) }
        guard !fileManager.fileExists(atPath: original.path) else { throw PutBackError.occupied(name) }
        try fileManager.createDirectory(at: original.deletingLastPathComponent(), withIntermediateDirectories: true)
        try move(trashed, to: original)
    }

    /// After a topic comes back from the Trash: its place in the list, note order, and expansion.
    public func restoreTopicState(_ id: Topic.ID, index: Int, noteOrder: [String]?, expanded: Bool) throws {
        state.topicOrder = Self.moving(id, to: index, in: try topicNames())
        if let noteOrder { state.noteOrder[id] = noteOrder }
        if expanded, !state.expanded.contains(id) { state.expanded.append(id) }
        try saveState()
    }

    /// `.lattice/deleted-tiles.md`, the Recently Deleted list (spec §5.0).
    public func readDeletedTiles() -> String? {
        try? String(contentsOf: deletedTilesURL, encoding: .utf8)
    }

    public func writeDeletedTiles(_ text: String) throws {
        try write(Data(text.utf8), to: deletedTilesURL)
    }

    /// Moves a file inside a topic (like `files/runbook.pdf`) to the Trash; returns where it went.
    @discardableResult
    public func trashFile(_ relativePath: String, in topic: Topic.ID) throws -> URL? {
        let url = topicURL(topic).appending(path: relativePath)
        let trashed = try trash(url)
        recordWrite(url)
        return trashed
    }

    /// Saves which topics are expanded in the sidebar.
    public func setExpanded(_ topics: [Topic.ID]) throws {
        guard topics != state.expanded else { return }
        state.expanded = topics
        try saveState()
    }

    public func moveNoteInOrder(_ id: Note.ID, in topic: Topic.ID, to index: Int) throws {
        state.noteOrder[topic] = Self.moving(id, to: index, in: try noteNames(in: topic))
        try saveState()
    }

    // MARK: - Changes from outside

    /// The FileWatcher paths that are real outside changes: inside the vault, not
    /// hidden (`.lattice/`), not an atomic-save temporary file, and not Lattice's own:
    /// a file whose contents are still what Lattice wrote, or a folder or move it made in the last 2 s.
    public func externalChanges(_ paths: [String], now: Date = .now) -> [String] {
        recentWrites = recentWrites.filter { now.timeIntervalSince($0.value) < Self.ownWriteWindow }
        let prefix = root.path + "/"
        return paths.filter { path in
            guard path.hasPrefix(prefix) else { return false }
            let relative = path.dropFirst(prefix.count)
            guard !relative.split(separator: "/").contains(where: { $0.hasPrefix(".") }) else { return false }
            // Atomic saves write a short-lived "name.sb-xxxxxxxx-XXXXXX" file next to the real one.
            guard relative.split(separator: "/").last?.contains(#/\.sb-[0-9a-f]+-\w+$/#) != true else { return false }
            if let digest = writtenContent[path] {
                guard let data = FileManager.default.contents(atPath: path) else { return true }
                return SHA256.hash(data: data) != digest
            }
            return recentWrites[path] == nil
        }
    }

    // MARK: - Helpers

    private func write(_ data: Data, to url: URL) throws {
        try fileManager.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: url, options: .atomic)
        writtenContent[url.path] = SHA256.hash(data: data)
    }

    private func move(_ source: URL, to destination: URL) throws {
        try fileManager.moveItem(at: source, to: destination)
        recordWrite(source)
        recordWrite(destination)
    }

    /// Paths are built from the canonical root; standardizing would strip /private.
    private func recordWrite(_ url: URL) {
        recentWrites[url.path] = .now
        writtenContent[url.path] = nil
    }

    private func saveState() throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try write(try encoder.encode(state), to: stateURL)
    }

    /// The real path (symlinks resolved, `/private` kept), matching the paths FSEvents reports.
    /// `URL.resolvingSymlinksInPath()` strips `/private`, so it can't be used here.
    public nonisolated static func canonical(_ url: URL) -> URL {
        guard let real = realpath(url.path, nil) else { return url.absoluteURL }
        defer { free(real) }
        return URL(fileURLWithPath: String(cString: real), isDirectory: true)
    }

    static func readState(_ url: URL) -> VaultState {
        guard let data = try? Data(contentsOf: url),
              let state = try? JSONDecoder().decode(VaultState.self, from: data) else { return VaultState() }
        return state
    }

    static func isDirectory(_ url: URL) -> Bool {
        (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true
    }

    /// Saved names that still exist, in saved order, then the rest in natural name order.
    static func ordered(_ names: [String], saved: [String]) -> [String] {
        let present = Set(names)
        var seen = Set<String>()
        let kept = saved.filter { present.contains($0) && seen.insert($0).inserted }
        let rest = names.filter { !seen.contains($0) }.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
        return kept + rest
    }

    static func moving(_ name: String, to index: Int, in order: [String]) -> [String] {
        guard let from = order.firstIndex(of: name) else { return order }
        var result = order
        result.remove(at: from)
        result.insert(name, at: min(max(index, 0), result.count))
        return result
    }

    /// Replaces `/` and `:` with `-`, trims spaces and leading dots; "Untitled" when nothing is left.
    static func sanitize(_ name: String) -> String {
        var cleaned = name.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        while cleaned.hasPrefix(".") { cleaned.removeFirst() }
        cleaned = cleaned.trimmingCharacters(in: .whitespacesAndNewlines)
        return cleaned.isEmpty ? "Untitled" : cleaned
    }

    static func noteBase(_ title: String) -> String {
        let cleaned = sanitize(title)
        return cleaned.lowercased().hasSuffix(".md") ? sanitize(String(cleaned.dropLast(3))) : cleaned
    }

    /// `base`, or `base 2`, `base 3`… so nothing in `directory` is overwritten. `allowing`
    /// is the item's current name, which may be reused (or re-cased).
    func uniqueName(_ base: String, extension ext: String? = nil, in directory: URL, allowing current: String? = nil) -> String {
        var n = 1
        while true {
            let candidate = (n == 1 ? base : "\(base) \(n)") + (ext.map { ".\($0)" } ?? "")
            if let current, candidate.lowercased() == current.lowercased() { return candidate }
            if !fileManager.fileExists(atPath: directory.appending(path: candidate).path) { return candidate }
            n += 1
        }
    }
}
