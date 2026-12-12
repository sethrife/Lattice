import Foundation
import Testing
@testable import LatticeKit

/// A file outside the vault; `size` makes it sparse, so a 51 MB file costs nothing.
private func outsideFile(_ name: String, bytes: Int = 16, size: Int? = nil) throws -> URL {
    let dir = FileManager.default.temporaryDirectory.appending(path: "LatticeOutside-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    let url = dir.appending(path: name)
    try Data(repeating: 7, count: bytes).write(to: url)
    if let size {
        let handle = try FileHandle(forWritingTo: url)
        try handle.truncate(atOffset: UInt64(size))
        try handle.close()
    }
    return url
}

@MainActor
private func sampleStore() throws -> (store: VaultStore, root: URL, trash: URL) {
    let (vault, root, trash) = try sampleVault()
    return (try VaultStore(vault: vault), root, trash)
}

private func real(_ url: URL) -> String { Vault.canonical(url).path }

@MainActor @Test func copyingKeepsTheOriginalAndAvoidsClashes() throws {
    let (store, root, _) = try sampleStore()
    let source = try outsideFile("runbook.pdf")
    try store.addFiles([(source, .copy)], in: "Lattice", section: "Runbooks")
    #expect(FileManager.default.fileExists(atPath: source.path))
    #expect(FileManager.default.fileExists(atPath: root.appending(path: "Lattice/files/runbook 2.pdf").path))
    var runbooks: [Tile] { store.topic("Lattice")!.files.sections.first { $0.title == "Runbooks" }!.tiles }
    #expect(runbooks.map(\.title) == ["Runbook", "runbook"])
    #expect(runbooks[1].target == .copiedFile(relativePath: "files/runbook 2.pdf"))
    let first = try #require(runbooks.first?.id)
    try store.addFiles([(try outsideFile("checklist.txt"), .copy)], in: "Lattice", section: "Runbooks", onto: first)
    #expect(runbooks.map(\.title) == ["checklist", "Runbook", "runbook"])
    try store.reload()
    #expect(runbooks.map(\.title) == ["checklist", "Runbook", "runbook"])
}

@MainActor @Test func largeFilesAreOver50MB() throws {
    #expect(Vault.isLarge(try outsideFile("big.mov", size: 51 * 1024 * 1024)))
    #expect(!Vault.isLarge(try outsideFile("small.mov", size: 50 * 1024 * 1024)))
}

@MainActor @Test func linkedFilesAreFoundAfterTheyMove() throws {
    let (store, root, _) = try sampleStore()
    let source = try outsideFile("all-hands.mov")
    let id = try #require(try store.addFiles([(source, .link)], in: "Team").first)
    #expect(FileManager.default.fileExists(atPath: root.appending(path: ".lattice/bookmarks.json").path))
    let moved = source.deletingLastPathComponent().appending(path: "renamed.mov")
    try FileManager.default.moveItem(at: source, to: moved)
    try store.reload()
    let tile = try #require(store.topic("Team")?.files.allTiles.first)
    guard case .linkedFile(let url) = tile.target else { Issue.record("not linked"); return }
    #expect(real(url) == real(moved))
    #expect(try String(contentsOf: root.appending(path: "Team/_files.md"), encoding: .utf8).contains("renamed.mov"))
    #expect(!store.isMissing(tile, in: "Team"))
    let again = moved.deletingLastPathComponent().appending(path: "final.mov")
    try FileManager.default.moveItem(at: moved, to: again)
    #expect(try store.findMovedFiles(in: "Team"))
    #expect(store.topic("Team")?.files.allTiles.first.map { store.isMissing($0, in: "Team") } == false)
    #expect(try !store.findMovedFiles(in: "Team"))
    try FileManager.default.removeItem(at: again)
    try store.reload()
    let gone = try #require(store.topic("Team")?.files.allTiles.first)
    #expect(store.isMissing(gone, in: "Team"))
    let found = try outsideFile("found.mov")
    try store.relinkFile(gone.id, to: found, in: "Team")
    #expect(store.topic("Team")?.files.allTiles.first?.target == .linkedFile(found))
    _ = id
}

@MainActor @Test func renameAndReplaceCopiedFiles() throws {
    let (store, root, trash) = try sampleStore()
    func runbook() -> Tile { store.topic("Lattice")!.files.allTiles.first { $0.title.contains("unbook") }! }
    try store.renameFileTile(runbook().id, to: "On-call runbook", in: "Lattice")
    #expect(runbook().title == "On-call runbook")
    #expect(runbook().target == .copiedFile(relativePath: "files/On-call runbook.pdf"))
    #expect(!FileManager.default.fileExists(atPath: root.appending(path: "Lattice/files/runbook.pdf").path))
    try store.replaceFile(runbook().id, with: try outsideFile("v2.pdf", bytes: 32), in: "Lattice")
    let data = try Data(contentsOf: root.appending(path: "Lattice/files/On-call runbook.pdf"))
    #expect(data.count == 32)
    #expect(FileManager.default.fileExists(atPath: trash.appending(path: "On-call runbook.pdf").path))
    try store.replaceFile(runbook().id, with: try outsideFile("v3.docx"), in: "Lattice")
    #expect(runbook().target == .copiedFile(relativePath: "files/v3.docx"))
    try FileManager.default.removeItem(at: root.appending(path: "Lattice/files/v3.docx"))
    #expect(store.isMissing(runbook(), in: "Lattice"))
}

@MainActor @Test func linksCanBeAddedIntoASection() throws {
    let (store, _, _) = try sampleStore()
    let spec = try #require(store.topic("Lattice")?.links.allTiles.first { $0.title == "Spec" }?.id)
    try store.addLink(URL(string: "https://status.example")!, in: "Lattice", section: "Docs", onto: spec)
    #expect(store.topic("Lattice")?.links.sections.first { $0.title == "Docs" }?.tiles.map(\.title) == ["status.example", "Spec"])
}
