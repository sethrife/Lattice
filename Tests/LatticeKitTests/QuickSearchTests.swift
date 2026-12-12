import Foundation
import Testing
@testable import LatticeKit

private let topics: [Topic] = [
    Topic(
        name: "Lattice",
        notes: [Note(fileName: "deploy-steps.md", body: "# Deploy\n1. Merge to main\n2. Tag the release")],
        links: TileBoard(sections: [TileSection(title: "Environments", tiles: [
            Tile(title: "Prod", target: .web(URL(string: "https://lattice.example")!)),
        ])]),
        files: TileBoard(sections: [TileSection(title: nil, tiles: [
            Tile(title: "Runbook", target: .copiedFile(relativePath: "files/runbook.pdf")),
        ])])
    ),
    Topic(name: "Onboarding", notes: [Note(fileName: "first-week.md", body: "- [ ] Ask about the deploy rotation")]),
]

@Test func emptyQueryFindsNothing() {
    #expect(QuickSearch.search("   ", in: topics).isEmpty)
}

@Test func titleMatchesComeBeforeBodyMatches() {
    let hits = QuickSearch.search("deploy", in: topics)
    #expect(hits.map(\.kind) == [.note, .note])
    #expect(hits.map(\.title) == ["deploy-steps", "first-week"])
    #expect(hits[1].detail == "Ask about the deploy rotation")
    #expect(hits[1].noteID == "first-week.md")
}

@Test func findsLinksByURL() {
    let hits = QuickSearch.search("lattice.example", in: topics)
    #expect(hits.map(\.kind) == [.link])
    #expect(hits.first?.title == "Prod")
    #expect(hits.first?.tileID != nil)
}

@Test func findsFilesByFileName() {
    let hits = QuickSearch.search("runbook.pdf", in: topics)
    #expect(hits.map(\.kind) == [.file])
    #expect(hits.first?.topicID == "Lattice")
}

@Test func searchIgnoresCase() {
    #expect(QuickSearch.search("PROD", in: topics).first?.title == "Prod")
}

@Test func resultsAreGroupedNotesLinksFiles() {
    let mixed = [Topic(
        name: "Mix",
        notes: [Note(fileName: "alpha.md", body: "")],
        links: TileBoard(sections: [TileSection(title: nil, tiles: [Tile(title: "Alpha link", target: .web(URL(string: "https://a.example")!))])]),
        files: TileBoard(sections: [TileSection(title: nil, tiles: [Tile(title: "Alpha file", target: .copiedFile(relativePath: "files/a.pdf"))])])
    )]
    #expect(QuickSearch.search("alpha", in: mixed).map(\.kind) == [.note, .link, .file])
}

@Test("Note details drop Markdown markers", arguments: [
    ("# Deploy steps", "Deploy steps"),
    ("- [ ] Ask about it", "Ask about it"),
    ("- [x] Done", "Done"),
    ("  - plain bullet", "plain bullet"),
    ("> quoted", "quoted"),
    ("No markers - here", "No markers - here"),
])
func plainLines(_ input: String, expected: String) {
    #expect(QuickSearch.plainLine(input) == expected)
}

@Test func everyWordMustMatchSomewhere() {
    #expect(QuickSearch.search("tag release", in: topics).map(\.title) == ["deploy-steps"])
    #expect(QuickSearch.search("tag nothing", in: topics).isEmpty)
    #expect(QuickSearch.search("prod lattice.example", in: topics).map(\.title) == ["Prod"])
}

@Test func accentsAndWidthDontMatter() {
    let cafe = [Topic(name: "Food", notes: [Note(fileName: "café.md", body: "Ｃrème brûlée")])]
    #expect(QuickSearch.search("cafe", in: cafe).count == 1)
    #expect(QuickSearch.search("creme brulee", in: cafe).first?.detail == "Ｃrème brûlée")
}

@Test func refreshOnlyFoldsChangedNotes() {
    let index = SearchIndex()
    index.refresh(topics)
    #expect(index.foldedBodies == 2)
    index.refresh(topics)
    #expect(index.foldedBodies == 2)
    var changed = topics
    changed[0].notes[0].body += "\n3. Announce it"
    index.refresh(changed)
    #expect(index.foldedBodies == 3)
    #expect(index.search("announce").first?.detail == "3. Announce it")
}
