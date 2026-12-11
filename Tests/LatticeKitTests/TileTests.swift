import Foundation
import Testing
@testable import LatticeKit

@Test("Named colors parse", arguments: NamedTileColor.allCases)
func namedColorParses(_ color: NamedTileColor) {
    #expect(TileColor(parsing: color.rawValue) == .named(color))
}

@Test func colorParsingIgnoresCaseAndSpaces() {
    #expect(TileColor(parsing: " Green ") == .named(.green))
}

@Test func hexColorsAreUppercased() {
    #expect(TileColor(parsing: "#34c759") == .hex("#34C759"))
    #expect(TileColor(parsing: "#34C759")?.serialized == "#34C759")
}

@Test("Invalid colors are rejected", arguments: ["", "chartreuse", "#123", "#12345G", "34C759"])
func invalidColors(_ text: String) {
    #expect(TileColor(parsing: text) == nil)
}

@Test("Icons round-trip", arguments: ["auto", "emoji:📘", "symbol:doc.text", "file:logo.png"])
func iconRoundTrip(_ text: String) {
    #expect(TileIcon(parsing: text)?.serialized == text)
}

@Test("Invalid icons are rejected", arguments: ["", "emoji:", "picture:x", "symbol"])
func invalidIcons(_ text: String) {
    #expect(TileIcon(parsing: text) == nil)
}

@Test func blankTitleFallsBackToHost() {
    let tile = Tile(title: "  ", target: .web(URL(string: "https://dev.lattice.example/login")!))
    #expect(tile.displayTitle == "dev.lattice.example")
}

@Test func fileTilesShowFileName() {
    let copied = Tile(title: "", target: .copiedFile(relativePath: "files/Q4 roadmap.docx"))
    #expect(copied.displayTitle == "Q4 roadmap.docx")
    let linked = Tile(title: "Recording", target: .linkedFile(URL(fileURLWithPath: "/Users/me/Movies/all-hands.mov")))
    #expect(linked.subtitle == "all-hands.mov")
    #expect(linked.target.isFile)
    #expect(!Tile(title: "x", target: .web(URL(string: "https://x.example")!)).target.isFile)
}

@Test func sizeOverridesBoardDefault() {
    var tile = Tile(title: "Prod", target: .web(URL(string: "https://lattice.example")!))
    #expect(tile.effectiveSize(boardDefault: .small) == .small)
    tile.size = .large
    #expect(tile.effectiveSize(boardDefault: .small) == .large)
}
