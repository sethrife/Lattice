import Foundation
import Testing
@testable import LatticeKit

/// A temp copy of SampleVault/ with a test Trash folder, so tests never touch the real Trash.
@MainActor
func sampleVault() throws -> (vault: Vault, root: URL, trash: URL) {
    let source = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appending(path: "SampleVault")
    let base = FileManager.default.temporaryDirectory.appending(path: "LatticeTests-\(UUID().uuidString)")
    let dir = base.appending(path: "Vault")
    let trash = base.appending(path: "Trash")
    try FileManager.default.createDirectory(at: trash, withIntermediateDirectories: true)
    try FileManager.default.copyItem(at: source, to: dir)
    let vault = Vault(root: dir) { url in
        // Like the real Trash, a second item with the same name gets a different one.
        var target = trash.appending(path: url.lastPathComponent)
        if FileManager.default.fileExists(atPath: target.path) {
            target = trash.appending(path: "\(UUID().uuidString) \(url.lastPathComponent)")
        }
        try FileManager.default.moveItem(at: url, to: target)
        return target
    }
    return (vault, vault.root, trash)
}

@MainActor @Test func loadsTopicsNotesAndBoards() throws {
    let (vault, _, _) = try sampleVault()
    let topics = try vault.loadTopics()
    #expect(topics.map(\.name) == ["Ideas", "Lattice", "Onboarding", "Team"])
    let lattice = try #require(topics.first { $0.name == "Lattice" })
    #expect(lattice.notes.map(\.id) == ["architecture.md", "deploy-steps.md"])
    #expect(lattice.notes[1].body.hasPrefix("# Deploy steps"))
    #expect(lattice.links.sections.map(\.title) == [nil, "Environments", "Docs"])
    #expect(lattice.links.sections[2].tiles[0].extras == ["pinned=yes"])
    #expect(lattice.files.sections[0].tiles.map(\.title) == ["Q4 roadmap"])
    #expect(lattice.files.sections[1].tiles.map(\.title) == ["Runbook"])
}

@MainActor @Test func neverOrderedNotesUseNaturalNameOrder() throws {
    let (vault, _, _) = try sampleVault()
    #expect(try vault.noteNames(in: "Ideas") == ["ai-features.md", "note 2.md", "note 10.md"])
}

@MainActor @Test func topicOrderIsSavedAndNewTopicsGoLast() throws {
    let (vault, root, _) = try sampleVault()
    try vault.moveTopic("Team", to: 0)
    #expect(try vault.topicNames() == ["Team", "Ideas", "Lattice", "Onboarding"])
    #expect(try vault.createTopic(named: "Archive") == "Archive")
    #expect(try Vault(root: root).topicNames() == ["Team", "Ideas", "Lattice", "Onboarding", "Archive"])
}

@MainActor @Test func topicNamesAreCleanedAndUnique() throws {
    let (vault, _, _) = try sampleVault()
    #expect(try vault.createTopic(named: "Q4/Q1: plans") == "Q4-Q1- plans")
    #expect(try vault.createTopic(named: "Lattice") == "Lattice 2")
    #expect(try vault.createTopic(named: "  ") == "Untitled")
    #expect(try vault.createTopic(named: ".hidden") == "hidden")
}

@MainActor @Test func renameAndTrashTopicUpdateState() throws {
    let (vault, root, trash) = try sampleVault()
    try vault.moveNoteInOrder("deploy-steps.md", in: "Lattice", to: 0)
    #expect(try vault.renameTopic("Lattice", to: "Lattice App") == "Lattice App")
    #expect(try vault.noteNames(in: "Lattice App") == ["deploy-steps.md", "architecture.md"])
    #expect(try vault.trashTopic("Team") == trash.appending(path: "Team"))
    #expect(!FileManager.default.fileExists(atPath: root.appending(path: "Team").path))
    #expect(try !vault.topicNames().contains("Team"))
}

@MainActor @Test func notesCreateRenameMoveTrash() throws {
    let (vault, root, _) = try sampleVault()
    let id = try vault.createNote(titled: "deploy-steps", in: "Lattice", body: "# Copy")
    #expect(id == "deploy-steps 2.md")
    #expect(try vault.noteNames(in: "Lattice") == ["architecture.md", "deploy-steps.md", "deploy-steps 2.md"])
    #expect(try vault.renameNote(id, in: "Lattice", to: "rollback") == "rollback.md")
    #expect(try vault.readNote("rollback.md", in: "Lattice") == "# Copy")
    #expect(try vault.noteNames(in: "Lattice").last == "rollback.md")
    #expect(try vault.moveNote("rollback.md", from: "Lattice", to: "Team") == "rollback.md")
    #expect(try vault.noteNames(in: "Team") == ["one-on-ones.md", "rollback.md"])
    #expect(try !vault.noteNames(in: "Lattice").contains("rollback.md"))
    try vault.trashNote("rollback.md", in: "Team")
    #expect(!FileManager.default.fileExists(atPath: root.appending(path: "Team/rollback.md").path))
    #expect(try vault.noteNames(in: "Team") == ["one-on-ones.md"])
}

@MainActor @Test func notesAddedOutsideTheAppGoLast() throws {
    let (vault, root, _) = try sampleVault()
    try vault.moveNoteInOrder("deploy-steps.md", in: "Lattice", to: 0)
    try "x".write(to: root.appending(path: "Lattice/aaa.md"), atomically: true, encoding: .utf8)
    #expect(try vault.noteNames(in: "Lattice") == ["deploy-steps.md", "architecture.md", "aaa.md"])
}

@MainActor @Test func tileFileEditsWriteOnlyTheChangedLine() throws {
    let (vault, root, _) = try sampleVault()
    let url = root.appending(path: "Lattice/_links.md")
    let original = try String(contentsOf: url, encoding: .utf8)
    var file = try vault.readTileFile(.links, in: "Lattice")
    var dev = try #require(file.board.allTiles.first { $0.title == "Dev" })
    dev.color = .named(.blue)
    file.updateTile(dev)
    try vault.writeTileFile(file, in: "Lattice")
    let written = try String(contentsOf: url, encoding: .utf8)
    #expect(zip(original.components(separatedBy: "\n"), written.components(separatedBy: "\n")).filter { $0 != $1 }.count == 1)
    #expect(written.contains("This line is a note to myself, not a link."))
}

@MainActor @Test func missingLinksFileIsEmptyAndCreatedOnWrite() throws {
    let (vault, root, _) = try sampleVault()
    var file = try vault.readTileFile(.links, in: "Team")
    #expect(file.board.allTiles.isEmpty)
    file.insertTile(Tile(title: "Calendar", target: .web(URL(string: "https://cal.example")!)), inSection: nil)
    try vault.writeTileFile(file, in: "Team")
    let text = try String(contentsOf: root.appending(path: "Team/_links.md"), encoding: .utf8)
    #expect(text == "---\nlattice: links\n---\n- [Calendar](https://cal.example)\n")
}

@MainActor @Test func ownWritesAndHiddenPathsAreNotExternal() throws {
    let (vault, root, _) = try sampleVault()
    try vault.writeNote("hi", note: "hi.md", in: "Lattice")
    let own = root.appending(path: "Lattice/hi.md").path
    let other = root.appending(path: "Lattice/other.md").path
    let paths = [own, other, root.appending(path: ".lattice/state.json").path,
                 root.appending(path: "Lattice/.hi.md.tmp").path, "/elsewhere/x.md",
                 root.appending(path: "Lattice/other.md.sb-22abc5fb-UNqPHy").path]
    #expect(vault.externalChanges(paths) == [other])
    // A file Lattice wrote stays its own while it still holds what Lattice wrote, however late the event comes.
    #expect(vault.externalChanges([own], now: .now.addingTimeInterval(60)).isEmpty)
    // Another app's edit counts at once, even a moment after Lattice's own save.
    try "changed elsewhere".write(toFile: own, atomically: true, encoding: .utf8)
    #expect(vault.externalChanges([own]) == [own])
    // So does deleting it.
    try FileManager.default.removeItem(atPath: own)
    #expect(vault.externalChanges([own]) == [own])
}

@MainActor @Test func ownMovesCountForTwoSeconds() throws {
    let (vault, root, _) = try sampleVault()
    let renamed = try vault.renameNote("architecture.md", in: "Lattice", to: "design")
    let paths = [root.appending(path: "Lattice/architecture.md").path, root.appending(path: "Lattice/\(renamed)").path]
    #expect(vault.externalChanges(paths).isEmpty)
    #expect(vault.externalChanges(paths, now: .now.addingTimeInterval(5)) == paths)
}

@MainActor @Test func trashFileAndSaveExpanded() throws {
    let (vault, root, trash) = try sampleVault()
    try vault.trashFile("files/runbook.pdf", in: "Lattice")
    #expect(!FileManager.default.fileExists(atPath: root.appending(path: "Lattice/files/runbook.pdf").path))
    #expect(FileManager.default.fileExists(atPath: trash.appending(path: "runbook.pdf").path))
    try vault.setExpanded(["Team", "Lattice"])
    #expect(Vault(root: root).state.expanded == ["Team", "Lattice"])
}
