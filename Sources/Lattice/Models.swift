import AppKit
import Foundation
import Observation
import LatticeKit

/// What the sidebar has selected.
enum SidebarSelection: Hashable {
    case links(Topic.ID)
    case files(Topic.ID)
    case note(Topic.ID, Note.ID)
    case recentlyDeleted

    var topicID: Topic.ID? {
        switch self {
        case .links(let id), .files(let id), .note(let id, _): id
        case .recentlyDeleted: nil
        }
    }
}

/// App-wide state that menus, toolbars, and views share. In M1 it holds sample data in memory.
@Observable
final class AppModel {
    var topics: [Topic] = []
    var expanded: Set<Topic.ID> = []
    var selection: SidebarSelection?
    var recentlyDeleted: [DeletedTile] = []
    var isSearchPresented = false
    var searchQuery = ""
    var editingTileID: Tile.ID?
    var highlightedTileID: Tile.ID?
    var showsWelcome = false
    /// Settings reopens on the last tab. Test and snapshot runs leave it alone.
    var settingsTab: SettingsTab = SettingsTab(rawValue: UserDefaults.standard.string(forKey: "settings.tab") ?? "") ?? .general {
        didSet { if !AppModel.isTestRun { UserDefaults.standard.set(settingsTab.rawValue, forKey: "settings.tab") } }
    }

    static var isTestRun: Bool { Snapshot.isRequested || SelfTest.requested }

    init(topics: [Topic]) {
        load(topics)
    }

    /// Replaces everything with `topics` and resets the window state.
    func load(_ topics: [Topic]) {
        self.topics = topics
        recentlyDeleted = []
        isSearchPresented = false
        searchQuery = ""
        editingTileID = nil
        highlightedTileID = nil
        showsWelcome = false
        expanded = Set(topics.prefix(1).map(\.id))
        selection = topics.first.map { .links($0.id) }
    }

    func topic(_ id: Topic.ID) -> Topic? {
        topics.first { $0.id == id }
    }

    func isExpanded(_ id: Topic.ID) -> Bool { expanded.contains(id) }

    func setExpanded(_ id: Topic.ID, _ isOn: Bool) {
        if isOn { expanded.insert(id) } else { expanded.remove(id) }
    }

    func toggle(_ id: Topic.ID) { setExpanded(id, !isExpanded(id)) }

    func tileID(titled title: String, kind: BoardKind, in topicID: Topic.ID) -> Tile.ID? {
        topic(topicID)?[kind].allTiles.first { $0.title == title }?.id
    }

    func setDefaultSize(_ size: TileSize, for kind: BoardKind, in topicID: Topic.ID) {
        mutate(topicID) { $0[kind].defaultSize = size }
    }

    func updateTile(_ tile: Tile, kind: BoardKind, in topicID: Topic.ID) {
        mutate(topicID) { $0[kind].update(tile) }
    }

    /// Links and linked files go to Recently Deleted. Copied files go to the
    /// Trash in M5; the prototype only removes their tile.
    func deleteTile(_ tileID: Tile.ID, kind: BoardKind, in topicID: Topic.ID) {
        var removed: RemovedTile?
        mutate(topicID) { removed = $0[kind].remove(tileID: tileID) }
        guard let removed else { return }
        if editingTileID == tileID { editingTileID = nil }
        if case .copiedFile = removed.tile.target { return }
        recentlyDeleted.insert(DeletedTile(removed: removed, topicID: topicID, kind: kind), at: 0)
    }

    func restore(_ ids: Set<DeletedTile.ID>) {
        for item in recentlyDeleted where ids.contains(item.id) {
            mutate(item.topicID) { $0[item.kind].restore(item.removed) }
        }
        recentlyDeleted.removeAll { ids.contains($0.id) }
    }

    func deletePermanently(_ ids: Set<DeletedTile.ID>) {
        recentlyDeleted.removeAll { ids.contains($0.id) }
    }

    /// Opens a link in the default browser, or a linked file in its default app.
    func open(_ tile: Tile) {
        switch tile.target {
        case .web(let url), .linkedFile(let url): NSWorkspace.shared.open(url)
        case .copiedFile: NSSound.beep() // Copied files exist on disk from M5.
        }
    }

    /// Shows a search result: the note, or the tile's board with the tile highlighted.
    func open(_ hit: SearchHit) {
        setExpanded(hit.topicID, true)
        switch hit.kind {
        case .note: if let noteID = hit.noteID { selection = .note(hit.topicID, noteID) }
        case .link: selection = .links(hit.topicID)
        case .file: selection = .files(hit.topicID)
        }
        highlightedTileID = hit.tileID
        closeSearch()
    }

    /// ⌘Return on a link or file result: open it without showing it.
    func openDirectly(_ hit: SearchHit) {
        guard let tileID = hit.tileID, let topic = topic(hit.topicID),
              let tile = topic.links.tile(id: tileID) ?? topic.files.tile(id: tileID) else {
            open(hit)
            return
        }
        open(tile)
        closeSearch()
    }

    func closeSearch() {
        isSearchPresented = false
        searchQuery = ""
    }

    private func mutate(_ id: Topic.ID, _ change: (inout Topic) -> Void) {
        guard let i = topics.firstIndex(where: { $0.id == id }) else { return }
        change(&topics[i])
    }
}
