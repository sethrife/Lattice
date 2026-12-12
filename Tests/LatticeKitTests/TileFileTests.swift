import Foundation
import Testing
@testable import LatticeKit

private let specLinks = """
    ---
    lattice: links
    tileSize: medium
    ---

    - [Team wiki](https://wiki.corp/team)

    ## Environments
    - [Dev](https://dev.lattice.corp) <!-- lattice: color=green -->
    - [Test](https://test.lattice.corp) <!-- lattice: color=yellow -->
    - [Prod](https://lattice.corp) <!-- lattice: color=red size=large desc="careful!" -->

    ## Docs
    - [Spec](https://wiki.corp/lattice-spec) <!-- lattice: icon=emoji:📘 -->

    """

@Test("Untouched files round-trip byte for byte", arguments: [
    specLinks,
    specLinks.replacingOccurrences(of: "\n", with: "\r\n"),
    "- [A](https://a.example)",
    "",
    "Some notes\n\n### Not a section\n- [broken](\n- plain bullet\n  - [Indented](https://i.example)   \n",
])
func roundTrip(_ text: String) {
    #expect(TileFile(kind: .links, text: text).text == text)
}

@Test func parsesSectionsTilesAndAttributes() {
    let board = TileFile(kind: .links, text: specLinks).board
    #expect(board.defaultSize == .medium)
    #expect(board.sections.map(\.title) == [nil, "Environments", "Docs"])
    #expect(board.sections[0].tiles.map(\.title) == ["Team wiki"])
    let prod = board.sections[1].tiles[2]
    #expect(prod.color == .named(.red))
    #expect(prod.size == .large)
    #expect(prod.desc == "careful!")
    #expect(board.sections[2].tiles[0].icon == .emoji("📘"))
}

@Test func bareURLsBecomeTiles() {
    let board = TileFile(kind: .links, text: "https://dev.example/x\n- <https://b.example>\n").board
    #expect(board.allTiles.map(\.displayTitle) == ["dev.example", "b.example"])
}

@Test func escapedTitlesAndQuotes() {
    let text = #"- [Notes \[old\]](https://n.example) <!-- lattice: desc="say \"hi\"" -->"#
    var file = TileFile(kind: .links, text: text)
    var tile = file.board.allTiles[0]
    #expect(tile.title == "Notes [old]")
    #expect(tile.desc == #"say "hi""#)
    tile.color = .named(.blue)
    file.updateTile(tile)
    #expect(file.text == #"- [Notes \[old\]](https://n.example) <!-- lattice: color=blue desc="say \"hi\"" -->"#)
}

@Test func updateRewritesOnlyThatLine() {
    var file = TileFile(kind: .links, text: specLinks)
    var dev = file.board.sections[1].tiles[0]
    dev.title = "Development"
    let updated = file.updateTile(dev)
    #expect(updated)
    let before = specLinks.components(separatedBy: "\n")
    let after = file.text.components(separatedBy: "\n")
    #expect(before.count == after.count)
    let changed = zip(before, after).filter { $0 != $1 }
    #expect(changed.count == 1)
    #expect(changed.first?.1 == "- [Development](https://dev.lattice.corp) <!-- lattice: color=green -->")
}

@Test func updateKeepsUnknownAttributesAndCRLF() {
    var file = TileFile(kind: .links, text: "- [X](https://x.example) <!-- lattice: color=chartreuse pinned=yes -->\r\n")
    var tile = file.board.allTiles[0]
    #expect(tile.color == nil)
    tile.title = "Y"
    file.updateTile(tile)
    #expect(file.text == "- [Y](https://x.example) <!-- lattice: color=chartreuse pinned=yes -->\r\n")
}

@Test func removeTakesOutOneLine() {
    var file = TileFile(kind: .links, text: specLinks)
    let test = file.board.sections[1].tiles[1]
    let removed = file.removeTile(id: test.id)
    #expect(removed?.sectionTitle == "Environments")
    #expect(removed?.index == 1)
    #expect(file.text == specLinks.replacingOccurrences(of: "- [Test](https://test.lattice.corp) <!-- lattice: color=yellow -->\n", with: ""))
}

@Test func insertGoesAfterTheSectionsLastTile() {
    var file = TileFile(kind: .links, text: specLinks)
    file.insertTile(Tile(title: "Stage", target: .web(URL(string: "https://stage.example")!)), inSection: "Environments")
    #expect(file.board.sections[1].tiles.map(\.title) == ["Dev", "Test", "Prod", "Stage"])
    #expect(file.text.contains("careful!\" -->\n- [Stage](https://stage.example)\n\n## Docs"))
}

@Test func insertAtIndex() {
    var file = TileFile(kind: .links, text: specLinks)
    file.insertTile(Tile(title: "Local", target: .web(URL(string: "https://localhost:8080")!)), inSection: "Environments", at: 0)
    #expect(file.board.sections[1].tiles.map(\.title) == ["Local", "Dev", "Test", "Prod"])
}

@Test func insertIntoNewSectionAddsItAtTheEnd() {
    var file = TileFile(kind: .links, text: specLinks)
    file.insertTile(Tile(title: "Grafana", target: .web(URL(string: "https://grafana.example")!)), inSection: "Monitoring")
    #expect(file.text.hasSuffix("📘 -->\n\n## Monitoring\n- [Grafana](https://grafana.example)\n"))
}

@Test func insertIntoEmptyFile() {
    var file = TileFile.empty(kind: .links)
    file.insertTile(Tile(title: "A", target: .web(URL(string: "https://a.example")!)), inSection: nil)
    #expect(file.text == "---\nlattice: links\n---\n- [A](https://a.example)\n")
}

@Test func moveTileBetweenSections() {
    var file = TileFile(kind: .links, text: specLinks)
    let spec = file.board.sections[2].tiles[0]
    file.moveTile(id: spec.id, toSection: "Environments", at: 1)
    #expect(file.board.sections[1].tiles.map(\.title) == ["Dev", "Spec", "Test", "Prod"])
    #expect(file.board.sections[2].tiles.isEmpty)
}

@Test func setDefaultSize() {
    var file = TileFile(kind: .links, text: specLinks)
    file.setDefaultSize(.large)
    #expect(file.text == specLinks.replacingOccurrences(of: "tileSize: medium", with: "tileSize: large"))
    var bare = TileFile(kind: .links, text: "- [A](https://a.example)\n")
    bare.setDefaultSize(.small)
    #expect(bare.text == "---\nlattice: links\ntileSize: small\n---\n- [A](https://a.example)\n")
    #expect(bare.defaultSize == .small)
    var noSize = TileFile(kind: .links, text: "---\nlattice: links\n---\n")
    noSize.setDefaultSize(.large)
    #expect(noSize.text == "---\nlattice: links\ntileSize: large\n---\n")
}

@Test func sectionEdits() {
    var file = TileFile(kind: .links, text: specLinks)
    let docs = file.board.sections[2]
    file.renameSection(id: docs.id, to: "Documents")
    #expect(file.board.sections[2].title == "Documents")
    let removed = file.removeSection(id: docs.id)
    #expect(removed.map(\.title) == ["Spec"])
    #expect(!file.text.contains("## Documents"))
    #expect(file.board.sections.count == 2)
    file.addSection("Later")
    #expect(file.text.hasSuffix("## Later\n"))
}

@Test func fileTargets() {
    let text = """
        - [Roadmap](files/Q4%20roadmap.docx)
        - [Recording](file:///Users/me/Movies/all%20hands.mov) <!-- lattice: linked -->

        """
    var file = TileFile(kind: .files, text: text)
    #expect(file.text == text)
    let tiles = file.board.allTiles
    #expect(tiles[0].target == .copiedFile(relativePath: "files/Q4 roadmap.docx"))
    #expect(tiles[1].target == .linkedFile(URL(string: "file:///Users/me/Movies/all%20hands.mov")!))
    file.insertTile(Tile(title: "Plan (v2)", target: .copiedFile(relativePath: "files/Plan (v2).pdf")), inSection: nil)
    #expect(file.text.contains("- [Plan (v2)](files/Plan%20%28v2%29.pdf)"))
    #expect(TileFile(kind: .files, text: file.text).board.allTiles.count == 3)
}

@Test func moveSectionSwapsNamedSectionsWithTheirLines() {
    let text = specLinks.replacingOccurrences(of: "careful!\" -->\n", with: "careful!\" -->\nA note under Environments.\n")
    var file = TileFile(kind: .links, text: text)
    let docs = file.board.sections[2]
    file.moveSection(id: docs.id, by: -1)
    #expect(file.board.sections.map(\.title) == [nil, "Docs", "Environments"])
    #expect(file.text.contains("## Docs\n- [Spec](https://wiki.corp/lattice-spec) <!-- lattice: icon=emoji:📘 -->\n\n## Environments\n"))
    #expect(file.text.hasSuffix("careful!\" -->\nA note under Environments.\n"))
    let before = file.text
    file.moveSection(id: docs.id, by: -1)
    file.moveSection(id: file.board.sections[0].id, by: 1)
    #expect(file.text == before)
    file.moveSection(id: docs.id, by: 1)
    #expect(file.text == text)
}

@Test func removedLinesComeBackExactly() {
    let text = "---\nlattice: links\n---\n\n*   [Only](https://only.example)   <!-- lattice: color=red -->\n\n## Docs\n- [Spec](https://s.example)\n"
    var file = TileFile(kind: .links, text: text)
    let only = file.board.sections[0].tiles[0]
    let spec = file.board.sections[1].tiles[0]
    let first = file.removeTileKeepingLine(id: only.id)!
    let second = file.removeTileKeepingLine(id: spec.id)!
    file.restoreTile(second.removed, line: second.line)
    file.restoreTile(first.removed, line: first.line)
    #expect(file.text == text)
    #expect(file.board.sections[0].tiles.map(\.id) == [only.id])
}

@Test func aStaleLinePositionFallsBackToTheSection() {
    var file = TileFile(kind: .links, text: specLinks)
    let dev = file.board.sections[1].tiles[0]
    let removed = file.removeTileKeepingLine(id: dev.id)!
    file.removeSection(id: file.board.sections[1].id)
    file.restoreTile(removed.removed, line: removed.line)
    #expect(file.board.sections[0].tiles.last?.title == "Dev")
}
