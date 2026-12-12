import Foundation
import Testing
@testable import LatticeKit

@MainActor
private func sampleStore() throws -> (store: VaultStore, root: URL, trash: URL) {
    let (vault, root, trash) = try sampleVault()
    return (try VaultStore(vault: vault), root, trash)
}

@MainActor
private func text(_ root: URL, _ path: String) throws -> String {
    try String(contentsOf: root.appending(path: path), encoding: .utf8)
}

@MainActor
private func tileID(_ store: VaultStore, _ title: String, _ kind: BoardKind = .links, in topic: String = "Lattice") throws -> Tile.ID {
    try #require(store.topic(topic)?[kind].allTiles.first { $0.title == title }?.id)
}

@MainActor @Test func editsWriteTheFileAndKeepTileIDs() throws {
    let (store, root, _) = try sampleStore()
    let prod = try tileID(store, "Prod")
    var tile = try #require(store.topic("Lattice")?.links.tile(id: prod))
    tile.color = .named(.purple)
    try store.updateTile(tile, kind: .links, in: "Lattice")
    #expect(try text(root, "Lattice/_links.md").contains("- [Prod](https://lattice.example) <!-- lattice: color=purple size=large"))
    #expect(store.topic("Lattice")?.links.tile(id: prod)?.color == .named(.purple))
    try store.setDefaultSize(.small, kind: .links, in: "Lattice")
    #expect(store.topic("Lattice")?.links.defaultSize == .small)
    #expect(store.topic("Lattice")?.links.tile(id: prod) != nil)
}

@MainActor @Test func removeAndRestoreALink() throws {
    let (store, root, _) = try sampleStore()
    let removed = try #require(try store.removeTile(try tileID(store, "Dev"), kind: .links, in: "Lattice"))
    #expect(try !text(root, "Lattice/_links.md").contains("[Dev]"))
    try store.restore(removed, kind: .links, in: "Lattice")
    #expect(store.topic("Lattice")?.links.sections[1].tiles.map(\.title) == ["Test", "Prod", "Dev"])
    #expect(try text(root, "Lattice/_links.md").contains("careful!\" -->\n- [Dev](https://dev.lattice.example) <!-- lattice: color=green -->\n"))
}

@MainActor @Test func removingACopiedFileTrashesIt() throws {
    let (store, root, trash) = try sampleStore()
    try store.removeTile(try tileID(store, "Runbook", .files), kind: .files, in: "Lattice")
    #expect(FileManager.default.fileExists(atPath: trash.appending(path: "runbook.pdf").path))
    try store.reload()
    #expect(store.topic("Lattice")?.files.allTiles.contains { $0.title == "Runbook" } == false)
    #expect(try !text(root, "Lattice/_files.md").contains("runbook"))
}

@MainActor @Test func addLinkCreatesTheFileWhenNeeded() throws {
    let (store, root, _) = try sampleStore()
    let id = try store.addLink(URL(string: "https://example.com/page")!, in: "Team")
    #expect(store.topic("Team")?.links.sections[0].tiles.map(\.id) == [id])
    #expect(try text(root, "Team/_links.md").contains("- [example.com](https://example.com/page)"))
    try store.addLink(URL(string: "https://example.org")!, title: "Example", in: "Onboarding")
    #expect(store.topic("Onboarding")?.links.sections[0].tiles.last?.title == "Example")
}

@MainActor @Test func moveTilesWithinAndBetweenSections() throws {
    let (store, _, _) = try sampleStore()
    func titles(_ section: Int) -> [String] { store.topic("Lattice")?.links.sections[section].tiles.map(\.title) ?? [] }
    try store.moveTile(try tileID(store, "Dev"), kind: .links, in: "Lattice", toSection: "Environments", onto: try tileID(store, "Prod"))
    #expect(titles(1) == ["Test", "Prod", "Dev"])
    try store.moveTile(try tileID(store, "Prod"), kind: .links, in: "Lattice", toSection: "Environments", onto: try tileID(store, "Test"))
    #expect(titles(1) == ["Prod", "Test", "Dev"])
    try store.moveTile(try tileID(store, "Test"), kind: .links, in: "Lattice", toSection: "Docs", onto: try tileID(store, "Spec"))
    #expect(titles(2) == ["Test", "Spec"])
    try store.moveTile(try tileID(store, "Repository"), kind: .links, in: "Lattice", toSection: "Docs", onto: nil)
    #expect(titles(2) == ["Test", "Spec", "Repository"])
    #expect(titles(0).isEmpty)
}

@MainActor @Test func sectionOperations() throws {
    let (store, root, _) = try sampleStore()
    var board: TileBoard { store.topic("Lattice")!.links }
    try store.addSection("Later", kind: .links, in: "Lattice")
    #expect(board.sections.map(\.title) == [nil, "Environments", "Docs", "Later"])
    try store.moveSection(board.sections[2].id, by: -1, kind: .links, in: "Lattice")
    #expect(board.sections.map(\.title) == [nil, "Docs", "Environments", "Later"])
    try store.renameSection(board.sections[3].id, to: "Someday", kind: .links, in: "Lattice")
    try store.removeSection(board.sections[2].id, kind: .links, in: "Lattice")
    #expect(board.sections.map(\.title) == [nil, "Docs", "Someday"])
    #expect(board.sections[0].tiles.map(\.title) == ["Repository", "Dev", "Test", "Prod"])
    #expect(try text(root, "Lattice/_links.md").contains("## Someday"))
}

@MainActor @Test func moveNotesWithinAndAcrossTopics() throws {
    let (store, _, _) = try sampleStore()
    try store.moveNote("note 10.md", from: "Ideas", to: "Ideas", onto: "ai-features.md")
    #expect(store.topic("Ideas")?.notes.map(\.id) == ["note 10.md", "ai-features.md", "note 2.md"])
    let moved = try store.moveNote("deploy-steps.md", from: "Lattice", to: "Team", onto: "one-on-ones.md")
    #expect(moved == "deploy-steps.md")
    #expect(store.topic("Team")?.notes.map(\.id) == ["deploy-steps.md", "one-on-ones.md"])
    #expect(store.topic("Lattice")?.notes.map(\.id) == ["architecture.md"])
    try store.moveNote("architecture.md", from: "Lattice", to: "Team", onto: nil)
    #expect(store.topic("Team")?.notes.last?.id == "architecture.md")
}

@MainActor @Test func topicOperationsKeepOtherTopicsTileIDs() throws {
    let (store, _, _) = try sampleStore()
    let dev = try tileID(store, "Dev")
    try store.moveTopic("Team", onto: "Ideas")
    #expect(store.topics.map(\.name) == ["Team", "Ideas", "Lattice", "Onboarding"])
    try store.createTopic(named: "Archive")
    let renamed = try store.renameTopic("Archive", to: "Old Stuff")
    #expect(store.topics.map(\.name) == ["Team", "Ideas", "Lattice", "Onboarding", "Old Stuff"])
    try store.trashTopic(renamed)
    #expect(store.topics.count == 4)
    #expect(store.topic("Lattice")?.links.tile(id: dev) != nil)
    let note = try store.createNote(titled: "Plan", in: "Ideas")
    let renamedNote = try store.renameNote(note, in: "Ideas", to: "Plan B")
    #expect(store.topic("Ideas")?.notes.last?.id == "Plan B.md")
    try store.trashNote(renamedNote, in: "Ideas")
    #expect(store.topic("Ideas")?.notes.count == 3)
}

@MainActor @Test func outsideChangesReloadOnlyTheirTopics() throws {
    let (store, root, _) = try sampleStore()
    let dev = try tileID(store, "Dev")
    let note = root.appending(path: "Team/agenda.md")
    try "# Agenda".write(to: note, atomically: false, encoding: .utf8)
    let folder = root.appending(path: "Archive")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
    #expect(try store.applyExternalChanges([note.path, folder.path]))
    #expect(store.topic("Team")?.notes.map(\.id) == ["agenda.md", "one-on-ones.md"])
    #expect(store.topics.map(\.name).contains("Archive"))
    #expect(store.topic("Lattice")?.links.tile(id: dev) != nil)
    #expect(try !store.applyExternalChanges([root.appending(path: ".lattice/state.json").path]))
}

@MainActor @Test func autosaveConflictCopiesAndAssets() throws {
    let (store, root, _) = try sampleStore()
    try store.saveNote("# Changed", note: "architecture.md", in: "Lattice")
    #expect(try text(root, "Lattice/architecture.md") == "# Changed")
    #expect(store.topic("Lattice")?.notes.first { $0.id == "architecture.md" }?.body == "# Changed")
    let copy = try store.saveConflictCopy("# Theirs", of: "architecture.md", in: "Lattice")
    #expect(copy == "architecture (conflict).md")
    #expect(try text(root, "Lattice/architecture (conflict).md") == "# Theirs")
    #expect(store.topic("Lattice")?.notes.last?.id == copy)
    let first = try store.saveAsset(Data([1, 2]), named: "Pasted image.png", in: "Lattice")
    let second = try store.saveAsset(Data([3]), named: "Pasted image.png", in: "Lattice")
    #expect(first == "assets/Pasted image.png")
    #expect(second == "assets/Pasted image 2.png")
    #expect(store.topic("Lattice")?.notes.count == 3)
}
