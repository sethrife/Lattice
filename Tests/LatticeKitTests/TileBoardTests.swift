import Foundation
import Testing
@testable import LatticeKit

private struct Fixture {
    let dev = Tile(title: "Dev", target: .web(URL(string: "https://dev.example")!))
    let test = Tile(title: "Test", target: .web(URL(string: "https://test.example")!))
    let spec = Tile(title: "Spec", target: .web(URL(string: "https://wiki.example/spec")!))

    func board() -> TileBoard {
        TileBoard(sections: [
            TileSection(title: "Environments", tiles: [dev, test]),
            TileSection(title: "Docs", tiles: [spec]),
        ])
    }
}

@Test func removeReportsSectionAndIndex() {
    let f = Fixture()
    var board = f.board()
    let removed = board.remove(tileID: f.test.id)
    #expect(removed == RemovedTile(tile: f.test, sectionTitle: "Environments", index: 1))
    #expect(board.sections[0].tiles.map(\.title) == ["Dev"])
}

@Test func removeUnknownTileReturnsNil() {
    var board = Fixture().board()
    let removed = board.remove(tileID: UUID())
    #expect(removed == nil)
    #expect(board.allTiles.count == 3)
}

@Test func restoreAppendsToOriginalSection() {
    let f = Fixture()
    var board = f.board()
    let removed = board.remove(tileID: f.dev.id)!
    board.restore(removed)
    #expect(board.sections[0].tiles.map(\.title) == ["Test", "Dev"])
}

@Test func restoreToMissingSectionCreatesTopSection() {
    let f = Fixture()
    var board = f.board()
    let removed = board.remove(tileID: f.spec.id)!
    board.sections.removeAll { $0.title == "Docs" }
    board.restore(removed)
    #expect(board.sections[0].title == nil)
    #expect(board.sections[0].tiles.map(\.title) == ["Spec"])
}

@Test func restoreToMissingSectionUsesExistingTopSection() {
    let f = Fixture()
    let top = Tile(title: "Wiki", target: .web(URL(string: "https://wiki.example")!))
    var board = f.board()
    board.sections.insert(TileSection(title: nil, tiles: [top]), at: 0)
    let removed = board.remove(tileID: f.spec.id)!
    board.sections.removeAll { $0.title == "Docs" }
    board.restore(removed)
    #expect(board.sections[0].tiles.map(\.title) == ["Wiki", "Spec"])
}

@Test func updateReplacesTileWithSameID() {
    let f = Fixture()
    var board = f.board()
    var prod = f.test
    prod.color = .named(.red)
    let updated = board.update(prod)
    #expect(updated)
    #expect(board.tile(id: f.test.id)?.color == .named(.red))
    let missing = board.update(Tile(title: "New", target: .web(URL(string: "https://n.example")!)))
    #expect(!missing)
}

@Test func topicBoardsBySubscript() {
    var topic = Topic(name: "Lattice", links: Fixture().board())
    #expect(topic[.links].allTiles.count == 3)
    topic[.files].defaultSize = .large
    #expect(topic.files.defaultSize == .large)
    #expect(topic.id == "Lattice")
}

@Test func noteTitleDropsExtension() {
    #expect(Note(fileName: "deploy-steps.md", body: "").title == "deploy-steps")
}
