import Foundation
import Testing
@testable import LatticeKit

@MainActor
private func sampleStore(now: Date = .now) throws -> (store: VaultStore, root: URL, trash: URL) {
    let (vault, root, trash) = try sampleVault()
    return (try VaultStore(vault: vault, now: now), root, trash)
}

@MainActor
private func tileID(_ store: VaultStore, _ title: String, _ kind: BoardKind = .links, in topic: String = "Lattice") throws -> Tile.ID {
    try #require(store.topic(topic)?[kind].allTiles.first { $0.title == title }?.id)
}

@MainActor @Test func undoPutsANoteBackByteForByteInItsPlace() throws {
    let (store, root, _) = try sampleStore()
    let path = root.appending(path: "Lattice/deploy-steps.md")
    let original = try Data(contentsOf: path)
    let order = store.topic("Lattice")!.notes.map(\.id)
    let deletion = store.delete([.note("Lattice", "deploy-steps.md")])
    #expect(deletion.failures.isEmpty)
    #expect(!FileManager.default.fileExists(atPath: path.path))
    #expect(store.undo(deletion).isEmpty)
    #expect(try Data(contentsOf: path) == original)
    #expect(store.topic("Lattice")!.notes.map(\.id) == order)
}

@MainActor @Test func deletingSeveralThingsIsOneUndo() throws {
    let (store, root, _) = try sampleStore()
    let before = try String(contentsOf: root.appending(path: "Lattice/_links.md"), encoding: .utf8)
    let deletion = store.delete([
        .tile(.links, "Lattice", try tileID(store, "Dev")),
        .tile(.links, "Lattice", try tileID(store, "Test")),
        .tile(.links, "Lattice", try tileID(store, "Spec")),
        .tile(.files, "Lattice", try tileID(store, "Runbook", .files)),
        .note("Lattice", "architecture.md"),
    ])
    #expect(deletion.failures.isEmpty)
    #expect(store.recentlyDeleted.map(\.removed.tile.title) == ["Spec", "Test", "Dev"])
    let saved = try String(contentsOf: root.appending(path: ".lattice/deleted-tiles.md"), encoding: .utf8)
    #expect(saved.contains(" · Lattice › Environments\n- [Dev](https://dev.lattice.example) <!-- lattice: color=green -->\n- [Test]"))
    #expect(!FileManager.default.fileExists(atPath: root.appending(path: "Lattice/files/runbook.pdf").path))

    #expect(store.undo(deletion).isEmpty)
    #expect(try String(contentsOf: root.appending(path: "Lattice/_links.md"), encoding: .utf8) == before)
    #expect(store.topic("Lattice")!.files.allTiles.contains { $0.title == "Runbook" })
    #expect(FileManager.default.fileExists(atPath: root.appending(path: "Lattice/files/runbook.pdf").path))
    #expect(store.topic("Lattice")!.notes.map(\.id) == ["architecture.md", "deploy-steps.md"])
    #expect(store.recentlyDeleted.isEmpty)

    // Redo deletes the same things again.
    let again = store.delete(deletion.targets)
    #expect(again.items.count == 5)
}

@MainActor @Test func undoNeverOverwritesAndSaysWhy() throws {
    let (store, root, trash) = try sampleStore()
    let first = store.delete([.note("Lattice", "architecture.md")])
    try FileManager.default.removeItem(at: trash.appending(path: "architecture.md"))
    #expect(store.undo(first).first?.contains("no longer in the Trash") == true)

    let second = store.delete([.note("Lattice", "deploy-steps.md")])
    try "# New".write(to: root.appending(path: "Lattice/deploy-steps.md"), atomically: true, encoding: .utf8)
    #expect(store.undo(second).first?.contains("already where it was") == true)
    #expect(try String(contentsOf: root.appending(path: "Lattice/deploy-steps.md"), encoding: .utf8) == "# New")
}

@MainActor @Test func undoBringsATopicBackWithItsOrder() throws {
    let (store, _, _) = try sampleStore()
    try store.moveNote("note 10.md", from: "Ideas", to: "Ideas", onto: "ai-features.md")
    try store.setExpanded(["Ideas"])
    let topics = store.topics.map(\.name)
    let notes = store.topic("Ideas")!.notes.map(\.id)
    let deletion = store.delete([.topic("Ideas")])
    #expect(store.topic("Ideas") == nil)
    #expect(store.undo(deletion).isEmpty)
    #expect(store.topics.map(\.name) == topics)
    #expect(store.topic("Ideas")!.notes.map(\.id) == notes)
    #expect(store.expanded == ["Ideas"])
}

@MainActor @Test func recentlyDeletedIsSavedAndForgetsAfter30Days() throws {
    let (store, root, _) = try sampleStore()
    store.delete([.tile(.links, "Lattice", try tileID(store, "Dev"))], now: .now.addingTimeInterval(-31 * 24 * 3600))
    store.delete([.tile(.links, "Lattice", try tileID(store, "Spec"))])
    let reopened = try VaultStore(vault: Vault(root: root))
    #expect(reopened.recentlyDeleted.map(\.removed.tile.title) == ["Spec"])
    #expect(reopened.recentlyDeleted.first?.removed.sectionTitle == "Docs")
    #expect(reopened.recentlyDeleted.first?.removed.tile.extras == ["pinned=yes"])
    #expect(try !String(contentsOf: root.appending(path: ".lattice/deleted-tiles.md"), encoding: .utf8).contains("[Dev]"))
}

@MainActor @Test func restoreGoesToTheSectionEndOrAnotherTopic() throws {
    let (store, _, _) = try sampleStore()
    store.delete([.tile(.links, "Lattice", try tileID(store, "Dev"))])
    #expect(try store.restoreDeleted(Set(store.recentlyDeleted.map(\.id))).isEmpty)
    #expect(store.topic("Lattice")!.links.sections[1].tiles.map(\.title) == ["Test", "Prod", "Dev"])
    #expect(store.recentlyDeleted.isEmpty)

    store.delete([.tile(.links, "Onboarding", try tileID(store, "HR portal", in: "Onboarding"))])
    store.delete([.topic("Onboarding")])
    let ids = Set(store.recentlyDeleted.map(\.id))
    #expect(try store.restoreDeleted(ids).map(\.removed.tile.title) == ["HR portal"])
    #expect(try store.restoreDeleted(ids, to: "Lattice").isEmpty)
    #expect(store.topic("Lattice")!.links.sections[0].tiles.last?.title == "HR portal")
}

@Test func deletedTilesFileRoundTrips() {
    let date = DeletedTilesFile.formatter.date(from: "2026-12-11T14:30:22")!
    var linked = Tile(title: "All-hands", target: .linkedFile(URL(fileURLWithPath: "/Users/me/all hands.mov")))
    linked.desc = "1.2 GB"
    let entries = [
        DeletedTile(removed: RemovedTile(tile: Tile(title: "Prod", target: .web(URL(string: "https://lattice.corp")!), color: .named(.red)), sectionTitle: "Environments", index: 0),
                    topicID: "Lattice", kind: .links, deletedAt: date),
        DeletedTile(removed: RemovedTile(tile: linked, sectionTitle: nil, index: 0), topicID: "Team", kind: .files, deletedAt: date),
    ]
    let text = DeletedTilesFile.serialize(entries)
    #expect(text.contains("\n## 2026-12-11T14:30:22 · Lattice › Environments\n- [Prod](https://lattice.corp) <!-- lattice: color=red -->\n"))
    #expect(text.contains("\n## 2026-12-11T14:30:22 · Team\n"))
    let parsed = DeletedTilesFile.parse(text)
    #expect(parsed.map(\.topicID) == ["Lattice", "Team"])
    #expect(parsed.map(\.kind) == [.links, .files])
    #expect(parsed.map(\.removed.sectionTitle) == ["Environments", nil])
    #expect(parsed[1].removed.tile.target == linked.target)
    #expect(parsed[1].removed.tile.desc == "1.2 GB")
    #expect(parsed[0].deletedAt == date)
}
