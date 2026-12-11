# M1: Shell, Release Pipeline, and Look-and-Feel Prototype — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A native Lattice app showing realistic sample data in every v1 screen (sidebar tree, Links and Files grids, tile editor, ⌘K search, Recently Deleted, note view, welcome), packaged as a release zip that runs on the work Mac. It's for the user to review and sign off on the look and feel.

**Architecture:** A Swift package made from the bama macOS template: `LatticeKit` (pure value types and logic, unit-tested; reused by later milestones) and the `Lattice` app target (SwiftUI, in-memory sample data, no disk writes). Snapshot mode renders every prototype screen in light and dark for review. `scripts/release.sh` builds a universal, ad-hoc-signed zip.

**Tech Stack:** Swift 6.2+ (toolchain 6.4.2 on this Mac), SwiftUI on macOS 26, Swift Testing, zsh scripts, `gh` for GitHub Releases.

**Spec:** `docs/superpowers/specs/2026-12-11-lattice-design.md` · **Roadmap:** `docs/superpowers/plans/2026-12-11-lattice-roadmap.md`

**Prototype rules (M1 only):** data is in memory (`SampleVault`), nothing is written to disk, actions that need a vault (New Note, Add Link, Show in Finder…) are visible but disabled, and opening a copied file beeps. The note view is a read-only mock-up of how the M4 editor will look.

---

## File map

| File | Responsibility |
|---|---|
| `Package.swift` | From template: `LatticeKit`, `Lattice`, `LatticeKitTests` |
| `Sources/LatticeKit/Tile.swift` | `TileSize`, `NamedTileColor`, `TileColor`, `TileIcon`, `TileTarget`, `Tile` |
| `Sources/LatticeKit/TileBoard.swift` | `BoardKind`, `TileSection`, `RemovedTile`, `TileBoard` (remove / restore / update) |
| `Sources/LatticeKit/Topic.swift` | `Note`, `Topic`, `DeletedTile` |
| `Sources/LatticeKit/QuickSearch.swift` | `SearchHit`, `QuickSearch.search` |
| `Tests/LatticeKitTests/*.swift` | Unit tests for the above |
| `Sources/Lattice/App.swift` | App, window, menus, AppDelegate |
| `Sources/Lattice/Models.swift` | `SidebarSelection`, `AppModel` |
| `Sources/Lattice/SampleVault.swift` | Prototype sample topics |
| `Sources/Lattice/ContentView.swift` | Window content: welcome or split view; `DetailView` |
| `Sources/Lattice/Sidebar/SidebarView.swift` | Expandable topic tree + Recently Deleted |
| `Sources/Lattice/Tiles/TileStyle.swift` | `TileMetrics` tokens, tile colors |
| `Sources/Lattice/Tiles/FlowLayout.swift` | Wrapping layout for tiles |
| `Sources/Lattice/Tiles/TileIconView.swift` | Letter / emoji / symbol / file-type icons |
| `Sources/Lattice/Tiles/TileView.swift` | One tile at small / medium / large |
| `Sources/Lattice/Tiles/TileBoardView.swift` | Links and Files grids with sections |
| `Sources/Lattice/Tiles/TileEditor.swift` | Tile editor popover + color swatches |
| `Sources/Lattice/Search/SearchPanel.swift` | ⌘K panel |
| `Sources/Lattice/RecentlyDeleted/RecentlyDeletedView.swift` | Recently Deleted list |
| `Sources/Lattice/Notes/NoteMockView.swift` | Prototype note rendering (replaced in M4) |
| `Sources/Lattice/Welcome/WelcomeView.swift` | First-launch screen |
| `Sources/Lattice/SettingsView.swift` | From template, General tab changed |
| `Sources/Lattice/Snapshot.swift` | Snapshot mode over `PrototypeScreen` |
| `Sources/Lattice/SelfTest.swift` | In-app self-test of `AppModel` |
| `scripts/release.sh` | Universal build → sign → zip → optional GitHub Release |
| `docs/INSTALL.md` | Install steps for the work Mac (also the release notes) |
| `docs/design/LOOK-AND-FEEL.md` | The signed-off look-and-feel decisions |

---

### Task 1: Scaffold from the template

**Files:** creates the template files in `/Users/srife/Projects/Lattice` (existing `docs/` and `.git` are kept).

- [ ] **Step 1: Check the toolchain**

```bash
swift --version && sw_vers -productVersion
```
Expected: Swift 6.2 or later; macOS 26 or later.

- [ ] **Step 2: Create the app from the template**

```bash
"/Users/srife/.claude/plugins/cache/bama/bama/1.1.1/skills/start/new-mac-app/scripts/new-app.sh" Lattice com.srife.lattice /Users/srife/Projects
```
Expected: `created /Users/srife/Projects/Lattice`, plus a commit "Create Lattice from the macOS app template".

- [ ] **Step 3: Ignore release output**

```bash
cd /Users/srife/Projects/Lattice && printf 'dist/\n' >> .gitignore
```

- [ ] **Step 4: Build the untouched template once**

```bash
cd /Users/srife/Projects/Lattice && ./build.sh && swift test --scratch-path ~/Library/Developer/Lattice/test-build
```
Expected: `installed /Users/srife/Applications/Lattice.app`, and the tests pass. This proves the toolchain before any changes.

- [ ] **Step 5: Commit**

```bash
git add .gitignore && git commit -m "Ignore release output"
```

---

### Task 2: LatticeKit tile value types

**Files:**
- Create: `Sources/LatticeKit/Tile.swift`
- Test: `Tests/LatticeKitTests/TileTests.swift`

(The template's `ItemTitle` stays until Task 5, because the template app still uses it.)

- [ ] **Step 1: Write the failing tests** — `Tests/LatticeKitTests/TileTests.swift`

```swift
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
```

- [ ] **Step 2: Run and confirm failure**

Run: `swift test --scratch-path ~/Library/Developer/Lattice/test-build --filter TileTests`
Expected: compile errors such as `cannot find 'TileColor' in scope`.

- [ ] **Step 3: Implement** — `Sources/LatticeKit/Tile.swift`

```swift
import Foundation

/// How big a tile is drawn. A board has a default; a tile can override it.
public enum TileSize: String, CaseIterable, Sendable {
    case small, medium, large
}

/// The named colors a tile can use (spec §5).
public enum NamedTileColor: String, CaseIterable, Sendable {
    case red, orange, yellow, green, mint, teal, blue, indigo, purple, pink, gray
}

/// A tile's color: a named color or a #RRGGBB value.
public enum TileColor: Hashable, Sendable {
    case named(NamedTileColor)
    case hex(String)

    /// Parses the value of `color=`. Returns nil for anything else.
    public init?(parsing text: String) {
        let value = text.trimmingCharacters(in: .whitespaces).lowercased()
        if let named = NamedTileColor(rawValue: value) {
            self = .named(named)
            return
        }
        let digits = value.dropFirst()
        guard value.hasPrefix("#"), digits.count == 6, digits.allSatisfy(\.isHexDigit) else { return nil }
        self = .hex(value.uppercased())
    }

    /// The text written after `color=`.
    public var serialized: String {
        switch self {
        case .named(let named): named.rawValue
        case .hex(let hex): hex
        }
    }
}

/// What a tile shows as its icon (spec §5 `icon=`).
public enum TileIcon: Hashable, Sendable {
    case auto
    case emoji(String)
    case symbol(String)
    case file(String)

    public init?(parsing text: String) {
        if text == "auto" {
            self = .auto
            return
        }
        let parts = text.split(separator: ":", maxSplits: 1).map(String.init)
        guard parts.count == 2, !parts[1].isEmpty else { return nil }
        switch parts[0] {
        case "emoji": self = .emoji(parts[1])
        case "symbol": self = .symbol(parts[1])
        case "file": self = .file(parts[1])
        default: return nil
        }
    }

    public var serialized: String {
        switch self {
        case .auto: "auto"
        case .emoji(let value): "emoji:\(value)"
        case .symbol(let value): "symbol:\(value)"
        case .file(let value): "file:\(value)"
        }
    }
}

/// Where a tile points.
public enum TileTarget: Hashable, Sendable {
    case web(URL)
    /// A copy inside the topic folder, e.g. "files/runbook.pdf".
    case copiedFile(relativePath: String)
    /// The original file, left where it is.
    case linkedFile(URL)

    public var isFile: Bool {
        if case .web = self { false } else { true }
    }

    public var fileName: String? {
        switch self {
        case .web: nil
        case .copiedFile(let path): (path as NSString).lastPathComponent
        case .linkedFile(let url): url.lastPathComponent
        }
    }
}

/// One link or file tile.
public struct Tile: Identifiable, Hashable, Sendable {
    public let id: UUID
    public var title: String
    public var target: TileTarget
    public var color: TileColor?
    public var size: TileSize?
    public var icon: TileIcon
    public var desc: String?

    public init(id: UUID = UUID(), title: String, target: TileTarget, color: TileColor? = nil,
                size: TileSize? = nil, icon: TileIcon = .auto, desc: String? = nil) {
        self.id = id
        self.title = title
        self.target = target
        self.color = color
        self.size = size
        self.icon = icon
        self.desc = desc
    }

    /// The title, or the subtitle when the title is blank.
    public var displayTitle: String {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? subtitle : trimmed
    }

    /// Second line: the host for a web link, the file name for a file.
    public var subtitle: String {
        switch target {
        case .web(let url): url.host() ?? url.absoluteString
        case .copiedFile, .linkedFile: target.fileName ?? ""
        }
    }

    public func effectiveSize(boardDefault: TileSize) -> TileSize {
        size ?? boardDefault
    }
}
```

- [ ] **Step 4: Run and confirm pass**

Run: `swift test --scratch-path ~/Library/Developer/Lattice/test-build --filter TileTests`
Expected: all TileTests pass.

- [ ] **Step 5: Commit**

```bash
git add Sources/LatticeKit Tests/LatticeKitTests && git commit -m "LatticeKit: tile colors, icons, targets, and sizes"
```

---

### Task 3: LatticeKit boards, topics, and deleted tiles

**Files:**
- Create: `Sources/LatticeKit/TileBoard.swift`, `Sources/LatticeKit/Topic.swift`
- Test: `Tests/LatticeKitTests/TileBoardTests.swift`

- [ ] **Step 1: Write the failing tests** — `Tests/LatticeKitTests/TileBoardTests.swift`

```swift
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
    #expect(board.remove(tileID: UUID()) == nil)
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
    #expect(board.update(prod))
    #expect(board.tile(id: f.test.id)?.color == .named(.red))
    #expect(!board.update(Tile(title: "New", target: .web(URL(string: "https://n.example")!))))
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
```

- [ ] **Step 2: Run and confirm failure**

Run: `swift test --scratch-path ~/Library/Developer/Lattice/test-build --filter TileBoardTests`
Expected: compile errors (`cannot find 'TileBoard' in scope`).

- [ ] **Step 3: Implement** — `Sources/LatticeKit/TileBoard.swift`

```swift
import Foundation

/// The two tile grids each topic has.
public enum BoardKind: String, CaseIterable, Sendable {
    case links, files
}

/// A `##` section of a board. `title == nil` is the unnamed top section.
public struct TileSection: Identifiable, Hashable, Sendable {
    public let id: UUID
    public var title: String?
    public var tiles: [Tile]

    public init(id: UUID = UUID(), title: String?, tiles: [Tile] = []) {
        self.id = id
        self.title = title
        self.tiles = tiles
    }
}

/// A tile taken off a board, with where it was.
public struct RemovedTile: Hashable, Sendable {
    public var tile: Tile
    public var sectionTitle: String?
    public var index: Int

    public init(tile: Tile, sectionTitle: String?, index: Int) {
        self.tile = tile
        self.sectionTitle = sectionTitle
        self.index = index
    }
}

/// A Links or Files grid: sections of tiles plus the default tile size.
public struct TileBoard: Hashable, Sendable {
    public var defaultSize: TileSize
    public var sections: [TileSection]

    public init(defaultSize: TileSize = .medium, sections: [TileSection] = []) {
        self.defaultSize = defaultSize
        self.sections = sections
    }

    public var allTiles: [Tile] { sections.flatMap(\.tiles) }

    public func tile(id: Tile.ID) -> Tile? {
        allTiles.first { $0.id == id }
    }

    /// Removes a tile and reports where it was. nil when no tile has that id.
    @discardableResult
    public mutating func remove(tileID: Tile.ID) -> RemovedTile? {
        for s in sections.indices {
            if let i = sections[s].tiles.firstIndex(where: { $0.id == tileID }) {
                let tile = sections[s].tiles.remove(at: i)
                return RemovedTile(tile: tile, sectionTitle: sections[s].title, index: i)
            }
        }
        return nil
    }

    /// Puts a removed tile back at the end of its section. When that section
    /// is gone, it goes to the end of the unnamed top section (created if needed).
    public mutating func restore(_ removed: RemovedTile) {
        if let s = sections.firstIndex(where: { $0.title == removed.sectionTitle }) {
            sections[s].tiles.append(removed.tile)
        } else if let top = sections.firstIndex(where: { $0.title == nil }) {
            sections[top].tiles.append(removed.tile)
        } else {
            sections.insert(TileSection(title: nil, tiles: [removed.tile]), at: 0)
        }
    }

    /// Replaces the tile with the same id. false when no tile has that id.
    @discardableResult
    public mutating func update(_ tile: Tile) -> Bool {
        for s in sections.indices {
            if let i = sections[s].tiles.firstIndex(where: { $0.id == tile.id }) {
                sections[s].tiles[i] = tile
                return true
            }
        }
        return false
    }
}
```

- [ ] **Step 4: Implement** — `Sources/LatticeKit/Topic.swift`

```swift
import Foundation

/// A Markdown note. `id` is the file name, unique within its topic.
public struct Note: Identifiable, Hashable, Sendable {
    public let id: String
    public var body: String

    public init(fileName: String, body: String) {
        self.id = fileName
        self.body = body
    }

    public var title: String { (id as NSString).deletingPathExtension }
}

/// A topic: one folder in the vault with notes, a Links board, and a Files board.
public struct Topic: Identifiable, Hashable, Sendable {
    /// The folder name.
    public let id: String
    public var notes: [Note]
    public var links: TileBoard
    public var files: TileBoard

    public init(name: String, notes: [Note] = [], links: TileBoard = TileBoard(), files: TileBoard = TileBoard()) {
        self.id = name
        self.notes = notes
        self.links = links
        self.files = files
    }

    public var name: String { id }

    public subscript(kind: BoardKind) -> TileBoard {
        get { kind == .links ? links : files }
        set {
            if kind == .links { links = newValue } else { files = newValue }
        }
    }
}

/// A link or linked-file tile in Recently Deleted.
public struct DeletedTile: Identifiable, Hashable, Sendable {
    public let id: UUID
    public var removed: RemovedTile
    public var topicID: Topic.ID
    public var kind: BoardKind
    public var deletedAt: Date

    public init(id: UUID = UUID(), removed: RemovedTile, topicID: Topic.ID, kind: BoardKind, deletedAt: Date = .now) {
        self.id = id
        self.removed = removed
        self.topicID = topicID
        self.kind = kind
        self.deletedAt = deletedAt
    }
}
```

- [ ] **Step 5: Run and confirm pass**

Run: `swift test --scratch-path ~/Library/Developer/Lattice/test-build`
Expected: all tests pass.

- [ ] **Step 6: Commit**

```bash
git add Sources/LatticeKit Tests/LatticeKitTests && git commit -m "LatticeKit: boards with remove, restore, and update; topics and notes"
```

---

### Task 4: LatticeKit quick search

**Files:**
- Create: `Sources/LatticeKit/QuickSearch.swift`
- Test: `Tests/LatticeKitTests/QuickSearchTests.swift`

- [ ] **Step 1: Write the failing tests** — `Tests/LatticeKitTests/QuickSearchTests.swift`

```swift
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
    Topic(name: "Onboarding", notes: [Note(fileName: "first-week.md", body: "Ask about the deploy rotation")]),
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
```

- [ ] **Step 2: Run and confirm failure**

Run: `swift test --scratch-path ~/Library/Developer/Lattice/test-build --filter QuickSearchTests`
Expected: compile errors (`cannot find 'QuickSearch' in scope`).

- [ ] **Step 3: Implement** — `Sources/LatticeKit/QuickSearch.swift`

```swift
import Foundation

/// One ⌘K result.
public struct SearchHit: Identifiable, Hashable, Sendable {
    public enum Kind: String, CaseIterable, Sendable {
        case note, link, file
    }

    public let kind: Kind
    public let topicID: Topic.ID
    public let title: String
    /// The matching line for a note, the host or file name for a tile.
    public let detail: String
    public let noteID: Note.ID?
    public let tileID: Tile.ID?

    public var id: String {
        "\(kind.rawValue)|\(topicID)|\(noteID ?? tileID?.uuidString ?? title)"
    }
}

/// Simple in-memory search across every topic. M6 replaces it with SearchIndex.
public enum QuickSearch {
    /// Notes, then links, then files; title matches first within each group.
    public static func search(_ query: String, in topics: [Topic], limit: Int = 50) -> [SearchHit] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return [] }
        var notes: [(inTitle: Bool, hit: SearchHit)] = []
        var links: [(inTitle: Bool, hit: SearchHit)] = []
        var files: [(inTitle: Bool, hit: SearchHit)] = []

        for topic in topics {
            for note in topic.notes {
                let inTitle = matches(note.title, q)
                let line = note.body.split(whereSeparator: \.isNewline).first { matches(String($0), q) }
                guard inTitle || line != nil else { continue }
                let detail = line.map { $0.trimmingCharacters(in: .whitespaces) } ?? topic.name
                notes.append((inTitle, SearchHit(kind: .note, topicID: topic.id, title: note.title,
                                                 detail: detail, noteID: note.id, tileID: nil)))
            }
            for kind in BoardKind.allCases {
                for tile in topic[kind].allTiles {
                    let inTitle = matches(tile.displayTitle, q)
                    let location: String
                    switch tile.target {
                    case .web(let url): location = url.absoluteString
                    case .copiedFile, .linkedFile: location = tile.target.fileName ?? ""
                    }
                    guard inTitle || matches(location, q) else { continue }
                    let hit = SearchHit(kind: kind == .links ? .link : .file, topicID: topic.id,
                                        title: tile.displayTitle, detail: tile.subtitle, noteID: nil, tileID: tile.id)
                    if kind == .links { links.append((inTitle, hit)) } else { files.append((inTitle, hit)) }
                }
            }
        }

        func ordered(_ list: [(inTitle: Bool, hit: SearchHit)]) -> [SearchHit] {
            list.filter(\.inTitle).map(\.hit) + list.filter { !$0.inTitle }.map(\.hit)
        }
        return Array((ordered(notes) + ordered(links) + ordered(files)).prefix(limit))
    }

    static func matches(_ text: String, _ query: String) -> Bool {
        text.range(of: query, options: [.caseInsensitive, .diacriticInsensitive]) != nil
    }
}
```

- [ ] **Step 4: Run and confirm pass**

Run: `swift test --scratch-path ~/Library/Developer/Lattice/test-build`
Expected: all tests pass.

- [ ] **Step 5: Commit**

```bash
git add Sources/LatticeKit Tests/LatticeKitTests && git commit -m "LatticeKit: quick search across notes, links, and files"
```

---

### Task 5: App layer on sample data (no SwiftData)

**Files:**
- Delete: `Sources/Lattice/SeedData.swift`, `Sources/LatticeKit/ItemTitle.swift`, `Tests/LatticeKitTests/ItemTitleTests.swift`
- Replace: `Sources/Lattice/App.swift`, `Sources/Lattice/Models.swift`, `Sources/Lattice/ContentView.swift`, `Sources/Lattice/SelfTest.swift`, `Sources/Lattice/Snapshot.swift`, `tools/snap.sh`, `tools/selftest.sh`, `CLAUDE.md`
- Modify: `Sources/Lattice/SettingsView.swift` (GeneralSettings only), `Info.plist.in` (version)
- Create: `Sources/Lattice/SampleVault.swift`, `Sources/Lattice/Sidebar/SidebarView.swift`

- [ ] **Step 1: Delete the template's sample data and logic**

```bash
git rm -q Sources/Lattice/SeedData.swift Sources/LatticeKit/ItemTitle.swift Tests/LatticeKitTests/ItemTitleTests.swift
```

- [ ] **Step 2: Write `Sources/Lattice/SampleVault.swift`**

````swift
import Foundation
import LatticeKit

/// Sample data for the M1 prototype. M3 replaces it with a real vault.
enum SampleVault {
    static var topics: [Topic] { [lattice, onboarding, team, ideas] }

    private static func web(_ title: String, _ url: String, color: NamedTileColor? = nil, size: TileSize? = nil,
                            icon: TileIcon = .auto, desc: String? = nil) -> Tile {
        Tile(title: title, target: .web(URL(string: url)!), color: color.map(TileColor.named),
             size: size, icon: icon, desc: desc)
    }

    private static func copied(_ title: String, _ file: String, color: NamedTileColor? = nil, desc: String? = nil) -> Tile {
        Tile(title: title, target: .copiedFile(relativePath: "files/\(file)"), color: color.map(TileColor.named), desc: desc)
    }

    static var lattice: Topic {
        Topic(
            name: "Lattice",
            notes: [
                Note(fileName: "deploy-steps.md", body: deploySteps),
                Note(fileName: "architecture.md", body: """
                    # Architecture

                    A native SwiftUI shell with a bundled CodeMirror editor. See [[deploy-steps]].

                    - **VaultStore** owns the disk
                    - **TileFile** reads `_links.md` and `_files.md`
                    """),
                Note(fileName: "meeting-2026-12-09.md", body: """
                    # Meeting 2026-12-09

                    - [x] Agree on topics instead of tags
                    - [ ] Try the release zip on the work Mac
                    """),
            ],
            links: TileBoard(sections: [
                TileSection(title: nil, tiles: [
                    web("Repository", "https://github.example/lattice", icon: .symbol("chevron.left.forwardslash.chevron.right")),
                ]),
                TileSection(title: "Environments", tiles: [
                    web("Dev", "https://dev.lattice.example", color: .green),
                    web("Test", "https://test.lattice.example", color: .yellow),
                    web("Prod", "https://lattice.example", color: .red, size: .large, desc: "careful!"),
                ]),
                TileSection(title: "Docs", tiles: [
                    web("Spec", "https://wiki.example/lattice-spec", icon: .emoji("📘")),
                    web("Release notes", "https://wiki.example/lattice-releases", icon: .symbol("doc.text"),
                        desc: "What shipped, by version"),
                ]),
            ]),
            files: TileBoard(sections: [
                TileSection(title: "Runbooks", tiles: [copied("Runbook", "runbook.pdf", color: .red, desc: "on-call")]),
                TileSection(title: "Planning", tiles: [
                    copied("Q4 roadmap", "Q4 roadmap.docx"),
                    Tile(title: "All-hands recording", target: .linkedFile(URL(fileURLWithPath: "/Users/me/Movies/all-hands.mov")),
                         desc: "Linked, 1.2 GB"),
                ]),
            ])
        )
    }

    static var onboarding: Topic {
        Topic(
            name: "Onboarding",
            notes: [
                Note(fileName: "first-week.md", body: "# First week\n\n- [ ] Request accounts\n- [ ] Ask about the deploy rotation"),
                Note(fileName: "accounts-to-request.md", body: "# Accounts to request\n\n- VPN\n- Wiki\n- Build server"),
            ],
            links: TileBoard(sections: [TileSection(title: nil, tiles: [
                web("HR portal", "https://hr.example", color: .blue),
                web("Benefits", "https://benefits.example", color: .teal),
                web("IT help desk", "https://help.example", icon: .symbol("wrench.and.screwdriver")),
            ])]),
            files: TileBoard(sections: [TileSection(title: nil, tiles: [
                copied("Employee handbook", "Handbook.pdf"),
                copied("Org chart", "Org chart.pdf"),
            ])])
        )
    }

    static var team: Topic {
        Topic(
            name: "Team",
            notes: [
                Note(fileName: "one-on-ones.md", body: "# One-on-ones\n\nTopics to bring up next time."),
                Note(fileName: "team-rituals.md", body: "# Team rituals\n\n- Standup at 9:30\n- Retro every other Friday"),
            ],
            links: TileBoard(defaultSize: .small, sections: [TileSection(title: nil, tiles: [
                web("Team calendar", "https://calendar.example/team", color: .purple),
                web("Retro board", "https://retro.example", color: .orange),
            ])])
        )
    }

    static var ideas: Topic {
        Topic(name: "Ideas", notes: [
            Note(fileName: "ai-features.md", body: "# AI features\n\nSummarize this file, summarize this note."),
        ])
    }

    static let deploySteps = """
        # Deploy steps

        Release Lattice from `main`. Related: [[architecture]].

        ## Checklist
        - [x] Merge the release branch
        - [x] Update the version in `Info.plist.in`
        - [ ] Run the release script
        - [ ] Try the zip on the work Mac

        ## Command
        ```zsh
        SIGN_MODE=adhoc scripts/release.sh --publish
        ```

        ## Environments
        | Env | URL | Owner |
        |---|---|---|
        | Dev | dev.lattice.example | Me |
        | Prod | lattice.example | Me |
        """
}
````

- [ ] **Step 3: Replace `Sources/Lattice/Models.swift`**

```swift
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
```

- [ ] **Step 4: Replace `Sources/Lattice/App.swift`**

```swift
import AppKit
import SwiftUI

// Lattice
//   Lattice                       the app (M1: sample data in memory)
//   APP_SNAPSHOT=<dir> Lattice    save a PNG of every prototype screen and Settings tab in light and dark, then quit
//   Lattice --selftest            run the self-test and quit with 0 or 1 (tools/selftest.sh)
//   APP_ACCENT=<id> Lattice       run with another accent from Theme.all (UI/Theme.swift)
//   APP_GRID=1 Lattice            draw the grid and the layout probes over the window

@main
struct LatticeApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @State private var model = AppModel(topics: SampleVault.topics)

    var body: some Scene {
        Window("Lattice", id: "main") {
            ContentView()
                .environment(model)
                .themed()
                .overlay { if GridOverlay.enabled { GridOverlay() } }
                .frame(minWidth: 760, minHeight: 480)
        }
        .defaultSize(width: 1100, height: 720)
        .windowToolbarStyle(.unified)
        .commands {
            SidebarCommands()
            ToolbarCommands()
            CommandGroup(replacing: .newItem) {
                Button("New Note") {}
                    .keyboardShortcut("n")
                    .disabled(true)
                Button("New Topic") {}
                    .keyboardShortcut("n", modifiers: [.command, .shift])
                    .disabled(true)
            }
            CommandGroup(after: .textEditing) {
                Button("Search Everything…") { model.isSearchPresented = true }
                    .keyboardShortcut("k")
            }
            CommandGroup(after: .pasteboard) {
                Divider()
                Button("Recently Deleted") {
                    model.showsWelcome = false
                    model.selection = .recentlyDeleted
                }
            }
        }

        Settings {
            SettingsView()
                .environment(model)
                .themed()
        }
        .windowResizability(.contentSize)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // Started from a terminal, the process is not a foreground app yet.
        NSApp.setActivationPolicy(.regular)
        NSApp.activate()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    /// The self-test's result becomes the exit code, after a normal quit.
    func applicationWillTerminate(_ notification: Notification) {
        if SelfTest.requested { exit(SelfTest.exitCode) }
    }
}
```

- [ ] **Step 5: Replace `Sources/Lattice/ContentView.swift`**

```swift
import SwiftUI
import LatticeKit

struct ContentView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        NavigationSplitView {
            SidebarView()
                .navigationSplitViewColumnWidth(min: 200, ideal: 240, max: 360)
        } detail: {
            DetailView()
        }
        .task {
            SelfTest.runIfRequested(model: model)
            Snapshot.runIfRequested(model: model, openSettings: openSettings)
        }
    }
}

/// The right-hand pane: whatever the sidebar selected.
struct DetailView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        switch model.selection {
        case .links(let id)?:
            Text("Links for \(id)")
        case .files(let id)?:
            Text("Files for \(id)")
        case .note(let topicID, let noteID)?:
            Text("Note \(noteID) in \(topicID)")
        case .recentlyDeleted?:
            Text("Recently Deleted")
        case nil:
            ContentUnavailableView("Choose a Topic", systemImage: "sidebar.left",
                                   description: Text("Open a topic in the sidebar to see its links, files, and notes."))
        }
    }
}
```

- [ ] **Step 6: Write `Sources/Lattice/Sidebar/SidebarView.swift`**

```swift
import SwiftUI
import LatticeKit

/// Topics as an expandable tree: each opens to Links, Files, then its notes.
struct SidebarView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        List(selection: $model.selection) {
            Section("Topics") {
                ForEach(model.topics) { topic in
                    DisclosureGroup(isExpanded: expansion(topic.id)) {
                        Label("Links", systemImage: "pin")
                            .tag(SidebarSelection.links(topic.id))
                        Label("Files", systemImage: "folder")
                            .tag(SidebarSelection.files(topic.id))
                        ForEach(topic.notes) { note in
                            Label(note.title, systemImage: "doc.text")
                                .tag(SidebarSelection.note(topic.id, note.id))
                        }
                    } label: {
                        Label(topic.name, systemImage: "square.stack")
                            .contentShape(Rectangle())
                            .onTapGesture { model.toggle(topic.id) }
                    }
                }
            }
            Section {
                Label("Recently Deleted", systemImage: "trash")
                    .badge(model.recentlyDeleted.count)
                    .tag(SidebarSelection.recentlyDeleted)
            }
        }
        .listStyle(.sidebar)
        .toolbar {
            ToolbarItem {
                Button("Search", systemImage: "magnifyingglass") { model.isSearchPresented = true }
                    .help("Search everything (Command-K)")
            }
        }
    }

    private func expansion(_ id: Topic.ID) -> Binding<Bool> {
        Binding(get: { model.isExpanded(id) }, set: { model.setExpanded(id, $0) })
    }
}
```

- [ ] **Step 7: Replace `Sources/Lattice/SelfTest.swift`**

```swift
import AppKit
import LatticeKit

/// Self-test for agents: runs AppModel's real functions on sample data,
/// prints PASS or FAIL per check, and quits with exit code 0 or 1.
///   ~/Applications/Lattice.app/Contents/MacOS/Lattice --selftest   (tools/selftest.sh)
enum SelfTest {
    static var requested: Bool { CommandLine.arguments.contains("--selftest") }
    /// Read by AppDelegate.applicationWillTerminate.
    static var exitCode: Int32 = 0
    private static var failures = 0
    private static var count = 0

    static func runIfRequested(model: AppModel) {
        guard requested else { return }
        // Print each line at once, so a crash keeps the lines before it.
        setvbuf(stdout, nil, _IOLBF, 0)
        Task {
            try? await Task.sleep(for: .seconds(0.5))
            model.load(SampleVault.topics)
            check("the sample vault has four topics", model.topics.map(\.name) == ["Lattice", "Onboarding", "Team", "Ideas"])
            check("the first topic starts expanded", model.isExpanded("Lattice"))
            model.toggle("Lattice")
            check("toggling collapses a topic", !model.isExpanded("Lattice"))

            if let dev = model.tileID(titled: "Dev", kind: .links, in: "Lattice") {
                model.deleteTile(dev, kind: .links, in: "Lattice")
                check("deleting a link removes its tile", model.tileID(titled: "Dev", kind: .links, in: "Lattice") == nil)
                check("a deleted link goes to Recently Deleted", model.recentlyDeleted.first?.removed.tile.title == "Dev")
                model.restore(Set(model.recentlyDeleted.map(\.id)))
                let environments = model.topic("Lattice")?.links.sections.first { $0.title == "Environments" }
                check("restoring puts the link back in its section", environments?.tiles.last?.title == "Dev")
                check("restoring empties Recently Deleted", model.recentlyDeleted.isEmpty)
            } else {
                check("the sample has a Dev link", false)
            }

            if let runbook = model.tileID(titled: "Runbook", kind: .files, in: "Lattice") {
                model.deleteTile(runbook, kind: .files, in: "Lattice")
                check("a deleted copied file skips Recently Deleted", model.recentlyDeleted.isEmpty)
            } else {
                check("the sample has a Runbook file", false)
            }

            if let prod = model.tileID(titled: "Prod", kind: .links, in: "Lattice"),
               var tile = model.topic("Lattice")?.links.tile(id: prod) {
                tile.color = .named(.purple)
                model.updateTile(tile, kind: .links, in: "Lattice")
                check("editing a tile changes its color", model.topic("Lattice")?.links.tile(id: prod)?.color == .named(.purple))
            } else {
                check("the sample has a Prod link", false)
            }

            if let hit = QuickSearch.search("first-week", in: model.topics).first {
                model.open(hit)
                check("opening a search result selects the note", model.selection == .note("Onboarding", "first-week.md"))
                check("opening a search result expands its topic", model.isExpanded("Onboarding"))
            } else {
                check("search finds first-week", false)
            }

            print(failures == 0 ? "SELFTEST PASS \(count) checks" : "SELFTEST FAIL \(failures) of \(count) checks")
            finish(code: failures == 0 ? 0 : 1)
        }
    }

    private static func check(_ name: String, _ ok: Bool, _ detail: String = "") {
        count += 1
        if !ok { failures += 1 }
        print(ok ? "PASS \(name)" : "FAIL \(name)\(detail.isEmpty ? "" : ": \(detail)")")
    }

    /// Quits through NSApp.terminate, never exit(), and closes sheets first:
    /// an open sheet refuses terminate, and the run would wait forever.
    static func finish(code: Int32) {
        exitCode = code
        for window in NSApp.windows { if let sheet = window.attachedSheet { window.endSheet(sheet) } }
        NSApp.terminate(nil)
    }
}
```

- [ ] **Step 8: Replace `Sources/Lattice/Snapshot.swift`**

```swift
import AppKit
import IOKit.pwr_mgt
import SwiftUI
import LatticeKit

/// Every screen the look-and-feel review covers. Snapshot mode walks through each.
enum PrototypeScreen: String, CaseIterable {
    case welcome
    case links
    case linksSmall = "links-small"
    case linksLarge = "links-large"
    case files
    case note
    case search
    case editor
    case recentlyDeleted = "recently-deleted"
    case empty

    /// Puts the model into this screen's state, starting from fresh sample data.
    func apply(to model: AppModel) {
        model.load(SampleVault.topics)
        switch self {
        case .welcome:
            model.showsWelcome = true
        case .links:
            break
        case .linksSmall:
            model.setDefaultSize(.small, for: .links, in: "Lattice")
        case .linksLarge:
            model.setDefaultSize(.large, for: .links, in: "Lattice")
        case .files:
            model.selection = .files("Lattice")
        case .note:
            model.selection = .note("Lattice", "deploy-steps.md")
        case .search:
            model.isSearchPresented = true
            model.searchQuery = "deploy"
        case .editor:
            model.editingTileID = model.tileID(titled: "Prod", kind: .links, in: "Lattice")
        case .recentlyDeleted:
            for title in ["Dev", "Spec"] {
                if let id = model.tileID(titled: title, kind: .links, in: "Lattice") {
                    model.deleteTile(id, kind: .links, in: "Lattice")
                }
            }
            model.selection = .recentlyDeleted
        case .empty:
            model.setExpanded("Ideas", true)
            model.selection = .links("Ideas")
        }
    }
}

/// Screenshot mode for agents and the look-and-feel review.
///   APP_SNAPSHOT=/tmp/Lattice-shots ~/Applications/Lattice.app/Contents/MacOS/Lattice   (tools/snap.sh)
/// writes <screen>-light.png and <screen>-dark.png for every PrototypeScreen, the
/// tile editor popover as editor-popover-<mode>.png, and settings-<tab>-<mode>.png, then quits.
/// APP_SNAPSHOT_PAGES=links,files limits the screens. Add "settings" to include Settings.
enum Snapshot {
    static var isRequested: Bool {
        !(ProcessInfo.processInfo.environment["APP_SNAPSHOT"] ?? "").isEmpty
    }

    static func runIfRequested(model: AppModel, openSettings: OpenSettingsAction) {
        let env = ProcessInfo.processInfo.environment
        guard let dir = env["APP_SNAPSHOT"], !dir.isEmpty else { return }
        let only = env["APP_SNAPSHOT_PAGES"].map { Set($0.split(separator: ",").map(String.init)) }
        Task {
            // A sleeping display gives screencapture nothing. Declaring user
            // activity wakes it; the assertion keeps it on until the run quits.
            var activity: IOPMAssertionID = 0
            IOPMAssertionDeclareUserActivity("Snapshots" as CFString, kIOPMUserActiveLocal, &activity)
            var awake: IOPMAssertionID = 0
            IOPMAssertionCreateWithName(kIOPMAssertionTypePreventUserIdleDisplaySleep as CFString,
                                        IOPMAssertionLevel(kIOPMAssertionLevelOn), "Snapshots" as CFString, &awake)
            try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
            try? await Task.sleep(for: .seconds(1.5))
            for mode in ["light", "dark"] {
                NSApp.appearance = NSAppearance(named: mode == "light" ? .aqua : .darkAqua)
                for screen in PrototypeScreen.allCases where only?.contains(screen.rawValue) ?? true {
                    screen.apply(to: model)
                    try? await Task.sleep(for: .seconds(0.8))
                    capture(to: "\(dir)/\(screen.rawValue)-\(mode).png")
                    if screen == .editor {
                        let popover = NSApp.windows.first { $0.isVisible && String(describing: type(of: $0)).contains("Popover") }
                        if let popover { capture(to: "\(dir)/editor-popover-\(mode).png", window: popover) }
                    }
                }
            }
            model.load(SampleVault.topics)
            if only == nil || only?.contains("settings") == true {
                let main = NSApp.windows.first { $0.canBecomeMain && !$0.isSheet }
                openSettings()
                try? await Task.sleep(for: .seconds(1))
                for mode in ["light", "dark"] {
                    NSApp.appearance = NSAppearance(named: mode == "light" ? .aqua : .darkAqua)
                    for tab in SettingsTab.allCases {
                        model.settingsTab = tab
                        try? await Task.sleep(for: .seconds(0.8))
                        let settings = NSApp.windows.first { $0.isVisible && $0 !== main && !$0.isSheet }
                        capture(to: "\(dir)/settings-\(tab.rawValue)-\(mode).png", window: settings)
                    }
                }
            }
            print("SNAPSHOT done \(dir)")
            // An open sheet refuses terminate, and the run would wait forever.
            for window in NSApp.windows { if let sheet = window.attachedSheet { window.endSheet(sheet) } }
            NSApp.terminate(nil)
        }
    }

    /// Captures the real window with screencapture, so glass, sidebars, and
    /// materials look exactly as on screen. That needs Screen Recording
    /// permission for the app that started this one (your terminal, or Claude).
    /// Without it, falls back to drawing the view hierarchy, which leaves
    /// sidebars and glass blank.
    private static func capture(to path: String, window: NSWindow? = nil) {
        if NSApp.isHidden { NSApp.unhideWithoutActivation() }
        guard let window = window ?? NSApp.windows.first(where: { $0.canBecomeMain && !$0.isSheet }) else {
            print("SNAPSHOT no window")
            return
        }
        NSApp.activate()
        if window.canBecomeKey { window.makeKeyAndOrderFront(nil) }
        let size = window.contentView?.bounds.size ?? .zero
        GridProbes.shared.write(to: path.replacingOccurrences(of: ".png", with: "-layout.json"), window: size)
        try? FileManager.default.removeItem(atPath: path)
        for _ in 1...3 {
            let shot = Process()
            shot.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
            shot.arguments = ["-x", "-o", "-l", String(window.windowNumber), path]
            try? shot.run()
            shot.waitUntilExit()
            if FileManager.default.fileExists(atPath: path) {
                print("SNAPSHOT \(path)")
                return
            }
            Thread.sleep(forTimeInterval: 0.5)
        }
        guard let view = window.contentView?.superview ?? window.contentView,
              let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
        view.cacheDisplay(in: view.bounds, to: rep)
        if let data = rep.representation(using: .png, properties: [:]) {
            try? data.write(to: URL(fileURLWithPath: path))
            print("SNAPSHOT \(path) (fallback: no Screen Recording permission, sidebars and glass are blank)")
        }
    }
}
```

- [ ] **Step 9: Change `GeneralSettings` in `Sources/Lattice/SettingsView.swift`**

Replace the whole `struct GeneralSettings: View { … }` at the end of the file with:

```swift
struct GeneralSettings: View {
    var body: some View {
        Section("Vault") {
            LabeledContent("Folder", value: "Sample data (prototype)")
            Button("Change Vault…") {}
                .disabled(true)
                .help("Choosing a vault arrives in M3")
        }
    }
}
```

- [ ] **Step 10: Replace the test scripts**

`tools/snap.sh`:

```zsh
#!/bin/zsh
# Snapshots of every prototype screen and Settings tab in light and dark.
# Usage: tools/snap.sh            all screens
#        APP_SNAPSHOT_PAGES=links,files tools/snap.sh
set -u
app=~/Applications/Lattice.app/Contents/MacOS/Lattice
shots=/tmp/Lattice-shots
# A crashed run leaves saved window state, and the next launch would wait on a "reopen windows?" alert.
rm -rf ~/Library/Saved\ Application\ State/com.srife.lattice.savedState
rm -rf $shots
APP_SNAPSHOT=$shots $app "$@"
```

`tools/selftest.sh`:

```zsh
#!/bin/zsh
# Runs the in-app self-test. Exit code 0 when every check passed.
set -u
rm -rf ~/Library/Saved\ Application\ State/com.srife.lattice.savedState
~/Applications/Lattice.app/Contents/MacOS/Lattice --selftest
```

- [ ] **Step 11: Set the version** — in `Info.plist.in`, change `<key>CFBundleShortVersionString</key><string>0.1</string>` to `<key>CFBundleShortVersionString</key><string>0.1.0</string>`.

- [ ] **Step 12: Replace the top of `CLAUDE.md`**

Replace everything from the first line down to (not including) `## Design rules` with:

```markdown
# Lattice

A native macOS app (SwiftUI, macOS 26+) for work notes, links, and files, stored as plain files in a vault folder.
Spec: `docs/superpowers/specs/2026-12-11-lattice-design.md`. Roadmap: `docs/superpowers/plans/2026-12-11-lattice-roadmap.md`.
**M1 status:** prototype on in-memory sample data (`SampleVault.swift`); nothing is written to disk.

## Layout

- `Sources/Lattice/` the app. `App.swift` has the window and menus; `Models.swift` has `AppModel`.
- `Sources/LatticeKit/` value types and logic with no SwiftUI. Tests in `Tests/LatticeKitTests/`.
- `Package.swift` a Swift package. There is no Xcode project.
- `build.sh` builds, signs, and installs `~/Applications/Lattice.app`. `scripts/release.sh` makes the release zip.
- `Icon/AppIcon.icon` the app icon (Icon Composer). `tools/icon_review.sh` renders every look.
- `docs/design/LOOK-AND-FEEL.md` the signed-off look. Don't change what it fixes without asking the user.

## Build and check

- Build and install: `./build.sh`. Add `--open` to restart the app with the new build. Fix every warning.
- Unit tests: `swift test --scratch-path ~/Library/Developer/Lattice/test-build`.
- Self-test: `tools/selftest.sh`. Exit 0 when every check passes. Add a check to `SelfTest.swift` for new model logic.
- After every UI change: `tools/snap.sh`, then look at `/tmp/Lattice-shots/<screen>-light.png` and `-dark.png`. Add a `PrototypeScreen` case for a new screen.
- Grid: `tools/grid-lint.sh` and `swift tools/check-layout.swift /tmp/Lattice-shots/*-layout.json`. Both print PASS.
- A change is done when the build has no errors or warnings, tests, self-test, and grid checks pass, and you looked at the light and dark snapshots.

```

- [ ] **Step 13: Build, test, self-test**

```bash
./build.sh && swift test --scratch-path ~/Library/Developer/Lattice/test-build && tools/selftest.sh
```
Expected: build succeeds with no warnings; all unit tests pass; the last line is `SELFTEST PASS 11 checks`.

- [ ] **Step 14: Commit**

```bash
git add -A && git commit -m "App runs on sample data: topic tree sidebar, self-test, snapshot screens"
```

---

### Task 6: Tiles and the Links / Files grids

**Files:**
- Create: `Sources/Lattice/Tiles/TileStyle.swift`, `Sources/Lattice/Tiles/FlowLayout.swift`, `Sources/Lattice/Tiles/TileIconView.swift`, `Sources/Lattice/Tiles/TileView.swift`, `Sources/Lattice/Tiles/TileBoardView.swift`
- Modify: `Sources/Lattice/ContentView.swift` (DetailView)

- [ ] **Step 1: Write `Sources/Lattice/Tiles/TileStyle.swift`**

```swift
import SwiftUI
import LatticeKit

/// Tile measurements and color strengths. Every tile view reads these; nothing else hard-codes them.
/// The look-and-feel review (docs/design/LOOK-AND-FEEL.md) signs off on these values.
enum TileMetrics {
    static func width(_ size: TileSize) -> CGFloat {
        switch size {
        case .small: 168
        case .medium: 176
        case .large: 240
        }
    }

    static func height(_ size: TileSize) -> CGFloat {
        switch size {
        case .small: 40
        case .medium: 112
        case .large: 152
        }
    }

    static func icon(_ size: TileSize) -> CGFloat {
        switch size {
        case .small: 20
        case .medium: 32
        case .large: 44
        }
    }

    static func radius(_ size: TileSize) -> CGFloat { size == .small ? 12 : 16 }

    /// Icon corner radius as a share of the icon's side.
    static let iconRadiusRatio: CGFloat = 0.25
    /// How strongly a tile's color tints its card, and its border.
    static let tintOpacity = 0.16
    static let strokeOpacity = 0.36
    static let hoverScale: CGFloat = 1.02
}

extension NamedTileColor {
    var color: Color {
        switch self {
        case .red: .red
        case .orange: .orange
        case .yellow: .yellow
        case .green: .green
        case .mint: .mint
        case .teal: .teal
        case .blue: .blue
        case .indigo: .indigo
        case .purple: .purple
        case .pink: .pink
        case .gray: .gray
        }
    }
}

extension TileColor {
    var color: Color {
        switch self {
        case .named(let named): named.color
        case .hex(let hex): Color(hex: hex) ?? .gray
        }
    }
}

extension Color {
    /// "#RRGGBB" to a Color; nil for anything else.
    init?(hex: String) {
        guard hex.count == 7, hex.hasPrefix("#"), let value = UInt32(hex.dropFirst(), radix: 16) else { return nil }
        self.init(red: Double((value >> 16) & 0xFF) / 255,
                  green: Double((value >> 8) & 0xFF) / 255,
                  blue: Double(value & 0xFF) / 255)
    }
}
```

- [ ] **Step 2: Write `Sources/Lattice/Tiles/FlowLayout.swift`**

```swift
import SwiftUI

/// Lays subviews out left to right, wrapping to a new row when one doesn't fit.
/// Each subview keeps its own size, so tiles of different sizes mix in one section.
struct FlowLayout: Layout {
    var spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        var widest: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > 0, x + size.width > maxWidth {
                y += rowHeight + spacing
                x = 0
                rowHeight = 0
            }
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
            widest = max(widest, x - spacing)
        }
        return CGSize(width: widest, height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        var y = bounds.minY
        var rowHeight: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > bounds.minX, x + size.width > bounds.maxX {
                y += rowHeight + spacing
                x = bounds.minX
                rowHeight = 0
            }
            subview.place(at: CGPoint(x: x, y: y), anchor: .topLeading, proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}
```

- [ ] **Step 3: Write `Sources/Lattice/Tiles/TileIconView.swift`**

```swift
import AppKit
import SwiftUI
import UniformTypeIdentifiers
import LatticeKit

/// A tile's icon: emoji, SF Symbol, a file-type icon, or a letter on the tile's color.
/// M3 adds real favicons and M5 Quick Look thumbnails behind `.auto`.
struct TileIconView: View {
    let tile: Tile
    let side: CGFloat

    private var tint: Color { tile.color?.color ?? .gray }

    var body: some View {
        icon
            .frame(width: side, height: side)
            .overlay(alignment: .bottomTrailing) {
                if case .linkedFile = tile.target {
                    Image(systemName: "link.circle.fill")
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(.white, Palette.accent)
                        .font(.system(size: side * 0.4))
                        .help("Linked to the original file")
                }
            }
            .accessibilityHidden(true)
    }

    @ViewBuilder
    private var icon: some View {
        switch tile.icon {
        case .emoji(let emoji):
            Text(emoji).font(.system(size: side * 0.72))
        case .symbol(let name):
            badge {
                Image(systemName: name)
                    .font(.system(size: side * 0.5, weight: .semibold))
                    .foregroundStyle(.white)
            }
        case .file:
            badge {
                Image(systemName: "photo")
                    .font(.system(size: side * 0.5, weight: .semibold))
                    .foregroundStyle(.white)
            }
        case .auto:
            if let fileName = tile.target.fileName {
                Image(nsImage: NSWorkspace.shared.icon(for: UTType(filenameExtension: (fileName as NSString).pathExtension) ?? .data))
                    .resizable()
                    .interpolation(.high)
            } else {
                badge {
                    Text(String(tile.displayTitle.prefix(1)).uppercased())
                        .font(.system(size: side * 0.5, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                }
            }
        }
    }

    private func badge(@ViewBuilder _ content: () -> some View) -> some View {
        RoundedRectangle(cornerRadius: side * TileMetrics.iconRadiusRatio, style: .continuous)
            .fill(tint.gradient)
            .overlay(content())
    }
}
```

- [ ] **Step 4: Write `Sources/Lattice/Tiles/TileView.swift`**

```swift
import SwiftUI
import LatticeKit

/// One tile. Small is a one-line pill; medium and large are cards.
struct TileView: View {
    let tile: Tile
    let size: TileSize
    var isHighlighted = false
    @State private var isHovering = false

    private var tint: Color? { tile.color?.color }

    var body: some View {
        content
            .padding(size == .small ? Space.sm : Space.md)
            .frame(width: TileMetrics.width(size), height: TileMetrics.height(size), alignment: .topLeading)
            .background(card)
            .scaleEffect(isHovering ? TileMetrics.hoverScale : 1)
            .shadow(color: .black.opacity(isHovering ? 0.12 : 0), radius: 8, y: 2)
            .animation(.snappy(duration: 0.15), value: isHovering)
            .onHover { isHovering = $0 }
            .help(helpText)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isButton)
    }

    @ViewBuilder
    private var content: some View {
        switch size {
        case .small:
            HStack(spacing: Space.sm) {
                TileIconView(tile: tile, side: TileMetrics.icon(size))
                Text(tile.displayTitle)
                    .font(.callout.weight(.medium))
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .frame(maxHeight: .infinity)
        case .medium, .large:
            VStack(alignment: .leading, spacing: Space.xs) {
                TileIconView(tile: tile, side: TileMetrics.icon(size))
                Spacer(minLength: 0)
                Text(tile.displayTitle)
                    .font(size == .large ? .headline : .callout.weight(.semibold))
                    .lineLimit(1)
                Text(tile.subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                if size == .large, let desc = tile.desc, !desc.isEmpty {
                    Text(desc)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
            }
        }
    }

    private var card: some View {
        let shape = RoundedRectangle(cornerRadius: TileMetrics.radius(size), style: .continuous)
        let border = isHighlighted ? Palette.accent : (tint?.opacity(TileMetrics.strokeOpacity) ?? Color(nsColor: .separatorColor))
        return shape
            .fill(.background.secondary)
            .overlay { if let tint { shape.fill(tint.opacity(TileMetrics.tintOpacity)) } }
            .overlay { shape.strokeBorder(border, lineWidth: isHighlighted ? 2 : 1) }
    }

    private var helpText: String {
        var lines = [tile.displayTitle]
        switch tile.target {
        case .web(let url): lines.append(url.absoluteString)
        case .copiedFile(let path): lines.append(path)
        case .linkedFile(let url): lines.append(url.path)
        }
        if let desc = tile.desc, !desc.isEmpty { lines.append(desc) }
        return lines.joined(separator: "\n")
    }
}
```

- [ ] **Step 5: Write `Sources/Lattice/Tiles/TileBoardView.swift`**

```swift
import AppKit
import SwiftUI
import LatticeKit

/// A topic's Links or Files grid: sections of tiles that wrap to the window width.
struct TileBoardView: View {
    @Environment(AppModel.self) private var model
    let topic: Topic
    let kind: BoardKind

    private var board: TileBoard { topic[kind] }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.section) {
                ForEach(board.sections) { section in
                    if !section.tiles.isEmpty { sectionView(section) }
                }
            }
            .padding(Space.margin)
            .frame(maxWidth: .infinity, alignment: .leading)
            .gridArea("board")
        }
        .overlay { if board.allTiles.isEmpty { emptyState } }
        .navigationTitle(topic.name)
        .navigationSubtitle(kind == .links ? "Links" : "Files")
        .toolbar { toolbar }
    }

    private func sectionView(_ section: TileSection) -> some View {
        VStack(alignment: .leading, spacing: Space.md) {
            if let title = section.title {
                Text(title)
                    .font(.headline)
                    .foregroundStyle(.secondary)
                    .gridProbe("section-\(title)", area: "board")
            }
            FlowLayout(spacing: Space.md) {
                ForEach(section.tiles) { tile in tileButton(tile) }
            }
        }
    }

    private func tileButton(_ tile: Tile) -> some View {
        Button { model.open(tile) } label: {
            TileView(tile: tile, size: tile.effectiveSize(boardDefault: board.defaultSize),
                     isHighlighted: model.highlightedTileID == tile.id)
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button("Open") { model.open(tile) }
            Button("Edit…") { model.editingTileID = tile.id }
            if case .web(let url) = tile.target {
                Button("Copy URL") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(url.absoluteString, forType: .string)
                }
            } else {
                Button("Show in Finder") {}.disabled(true)
            }
            Divider()
            Button("Delete", role: .destructive) { model.deleteTile(tile.id, kind: kind, in: topic.id) }
        }
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem {
            Picker("Tile Size", selection: sizeBinding) {
                Label("Small", systemImage: "list.bullet").tag(TileSize.small)
                Label("Medium", systemImage: "square.grid.2x2").tag(TileSize.medium)
                Label("Large", systemImage: "rectangle.grid.1x2").tag(TileSize.large)
            }
            .pickerStyle(.segmented)
            .help("Default tile size for this topic")
        }
        ToolbarItem {
            Button(kind == .links ? "Add Link" : "Add File", systemImage: "plus") {}
                .disabled(true)
                .help(kind == .links ? "Adding links arrives in M3" : "Adding files arrives in M5")
        }
    }

    private var sizeBinding: Binding<TileSize> {
        Binding(get: { board.defaultSize }, set: { model.setDefaultSize($0, for: kind, in: topic.id) })
    }

    private var emptyState: some View {
        ContentUnavailableView(
            kind == .links ? "No Links Yet" : "No Files Yet",
            systemImage: kind == .links ? "pin" : "folder",
            description: Text(kind == .links ? "Paste a URL here, or click + to add a link." : "Drag files here, or click + to add one.")
        )
    }
}
```

- [ ] **Step 6: Wire the boards into `DetailView`** in `Sources/Lattice/ContentView.swift`

Replace:

```swift
        case .links(let id)?:
            Text("Links for \(id)")
        case .files(let id)?:
            Text("Files for \(id)")
```

with:

```swift
        case .links(let id)?:
            board(id, .links)
        case .files(let id)?:
            board(id, .files)
```

and add these members to `DetailView`, after `body`:

```swift
    @ViewBuilder
    private func board(_ id: Topic.ID, _ kind: BoardKind) -> some View {
        if let topic = model.topic(id) {
            TileBoardView(topic: topic, kind: kind)
        } else {
            missing
        }
    }

    private var missing: some View {
        ContentUnavailableView("Not Found", systemImage: "questionmark.folder")
    }
```

- [ ] **Step 7: Build and snapshot the grids**

```bash
./build.sh && APP_SNAPSHOT_PAGES=links,links-small,links-large,files,empty tools/snap.sh
```
Expected: `SNAPSHOT done /tmp/Lattice-shots`. Open the five `-light.png` and five `-dark.png` files with the Read tool and check: sections have headings; Prod is a large red-tinted card with "careful!"; small size shows one-line pills; Files shows PDF and Word icons and a link badge on the recording; "Ideas" shows "No Links Yet"; dark mode text is readable everywhere.

- [ ] **Step 8: Grid checks**

```bash
tools/grid-lint.sh && swift tools/check-layout.swift /tmp/Lattice-shots/*-layout.json
```
Expected: `PASS grid-lint` and PASS from check-layout.

- [ ] **Step 9: Commit**

```bash
git add -A && git commit -m "Links and Files grids: sections, three tile sizes, colors, icons"
```

---

### Task 7: Tile editor popover

**Files:**
- Create: `Sources/Lattice/Tiles/TileEditor.swift`
- Modify: `Sources/Lattice/Tiles/TileBoardView.swift` (`tileButton`)

- [ ] **Step 1: Write `Sources/Lattice/Tiles/TileEditor.swift`**

```swift
import SwiftUI
import LatticeKit

/// Edits one tile in a popover. Every change is applied as you make it.
struct TileEditor: View {
    @Environment(AppModel.self) private var model
    @State var draft: Tile
    let kind: BoardKind
    let topicID: Topic.ID

    enum IconKind: String, CaseIterable, Identifiable {
        case automatic, emoji, symbol
        var id: String { rawValue }
        var title: String { rawValue.capitalized }
    }

    var body: some View {
        Form {
            TextField("Title", text: $draft.title)
            LabeledContent(draft.target.isFile ? "File" : "URL") {
                Text(location)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .textSelection(.enabled)
            }
            TextField("Description", text: descBinding, prompt: Text("Optional"))
            Picker("Size", selection: $draft.size) {
                Text("Topic default").tag(TileSize?.none)
                ForEach(TileSize.allCases, id: \.self) { size in
                    Text(size.rawValue.capitalized).tag(TileSize?.some(size))
                }
            }
            LabeledContent("Color") { ColorSwatches(selection: $draft.color) }
            Picker("Icon", selection: iconKindBinding) {
                ForEach(IconKind.allCases) { Text($0.title).tag($0) }
            }
            if iconKind == .emoji {
                TextField("Emoji", text: iconValueBinding, prompt: Text("📘"))
            } else if iconKind == .symbol {
                TextField("Symbol name", text: iconValueBinding, prompt: Text("doc.text"))
            }
        }
        .formStyle(.grouped)
        .frame(width: 360)
        .fitsContent()
        .noInitialFocus()
        .onChange(of: draft) { _, newValue in
            model.updateTile(newValue, kind: kind, in: topicID)
        }
    }

    private var location: String {
        switch draft.target {
        case .web(let url): url.absoluteString
        case .copiedFile(let path): path
        case .linkedFile(let url): url.path
        }
    }

    private var descBinding: Binding<String> {
        Binding(get: { draft.desc ?? "" }, set: { draft.desc = $0.isEmpty ? nil : $0 })
    }

    private var iconKind: IconKind {
        switch draft.icon {
        case .emoji: .emoji
        case .symbol: .symbol
        case .auto, .file: .automatic
        }
    }

    private var iconKindBinding: Binding<IconKind> {
        Binding(get: { iconKind }, set: { newKind in
            switch newKind {
            case .automatic: draft.icon = .auto
            case .emoji: draft.icon = .emoji("⭐️")
            case .symbol: draft.icon = .symbol("star")
            }
        })
    }

    private var iconValueBinding: Binding<String> {
        Binding(get: {
            switch draft.icon {
            case .emoji(let value), .symbol(let value): value
            case .auto, .file: ""
            }
        }, set: { value in
            guard !value.isEmpty else { return }
            switch draft.icon {
            case .emoji: draft.icon = .emoji(value)
            case .symbol: draft.icon = .symbol(value)
            case .auto, .file: break
            }
        })
    }
}

/// "No color" plus the eleven named colors.
struct ColorSwatches: View {
    @Binding var selection: TileColor?

    var body: some View {
        HStack(spacing: Space.xs) {
            swatch(nil)
            ForEach(NamedTileColor.allCases, id: \.self) { swatch(.named($0)) }
        }
    }

    private func swatch(_ color: TileColor?) -> some View {
        let name = color.map { $0.serialized.capitalized } ?? "No color"
        return Button { selection = color } label: {
            Circle()
                .fill(color?.color ?? Color.clear)
                .overlay {
                    if color == nil {
                        Image(systemName: "circle.slash").foregroundStyle(.secondary)
                    }
                }
                .frame(width: 16, height: 16)
                .padding(2)
                .overlay(Circle().strokeBorder(selection == color ? Palette.accent : .clear, lineWidth: 2))
        }
        .buttonStyle(.plain)
        .help(name)
        .accessibilityLabel(name)
        .accessibilityAddTraits(selection == color ? .isSelected : [])
    }
}
```

- [ ] **Step 2: Attach the popover** — in `TileBoardView.tileButton`, after the `.contextMenu { … }` block add:

```swift
        .popover(isPresented: editingBinding(tile.id), arrowEdge: .bottom) {
            TileEditor(draft: tile, kind: kind, topicID: topic.id)
        }
```

and add this member to `TileBoardView`:

```swift
    private func editingBinding(_ id: Tile.ID) -> Binding<Bool> {
        Binding(get: { model.editingTileID == id },
                set: { if !$0, model.editingTileID == id { model.editingTileID = nil } })
    }
```

- [ ] **Step 3: Build and snapshot**

```bash
./build.sh && APP_SNAPSHOT_PAGES=editor tools/snap.sh
```
Expected: `/tmp/Lattice-shots/editor-popover-light.png` and `-dark.png` exist. Read them and check: Prod's title, URL, "careful!", Size = Large, the red swatch ringed, Icon = Automatic; no scroll bar.

- [ ] **Step 4: Try it by hand** — `./build.sh --open`, right-click Prod → Edit…, pick green; the tile turns green while the popover is open.

- [ ] **Step 5: Commit**

```bash
git add -A && git commit -m "Tile editor popover: title, description, size, color, icon"
```

---

### Task 8: ⌘K search panel

**Files:**
- Create: `Sources/Lattice/Search/SearchPanel.swift`
- Modify: `Sources/Lattice/ContentView.swift`

- [ ] **Step 1: Write `Sources/Lattice/Search/SearchPanel.swift`**

```swift
import SwiftUI
import LatticeKit

/// Floating ⌘K panel. Return opens the result; ⌘Return opens a link or file directly; Escape closes.
struct SearchPanel: View {
    @Environment(AppModel.self) private var model
    @FocusState private var isFocused: Bool
    @State private var selectedIndex = 0

    private var hits: [SearchHit] { QuickSearch.search(model.searchQuery, in: model.topics) }

    var body: some View {
        @Bindable var model = model
        ZStack(alignment: .top) {
            Rectangle()
                .fill(.black.opacity(0.12))
                .ignoresSafeArea()
                .onTapGesture { model.closeSearch() }
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: Space.md) {
                    Image(systemName: "magnifyingglass")
                        .font(.title3)
                        .foregroundStyle(.secondary)
                    TextField("Search notes, links, and files", text: $model.searchQuery)
                        .textFieldStyle(.plain)
                        .font(.title3)
                        .focused($isFocused)
                        .onSubmit { openSelected(directly: false) }
                        .onKeyPress(.downArrow) {
                            selectedIndex = min(selectedIndex + 1, max(hits.count - 1, 0))
                            return .handled
                        }
                        .onKeyPress(.upArrow) {
                            selectedIndex = max(selectedIndex - 1, 0)
                            return .handled
                        }
                        .onKeyPress(.escape) {
                            model.closeSearch()
                            return .handled
                        }
                        .onKeyPress(.return, phases: .down) { press in
                            guard press.modifiers.contains(.command) else { return .ignored }
                            openSelected(directly: true)
                            return .handled
                        }
                }
                .padding(Space.lg)
                if !hits.isEmpty {
                    Divider()
                    results
                } else if !model.searchQuery.trimmingCharacters(in: .whitespaces).isEmpty {
                    Divider()
                    Text("No matches")
                        .foregroundStyle(.secondary)
                        .padding(Space.lg)
                }
            }
            .frame(width: 560)
            .glassEffect(.regular, in: .rect(cornerRadius: 16))
            .padding(.top, 72)
        }
        .onAppear {
            isFocused = true
            selectedIndex = 0
        }
        .onChange(of: model.searchQuery) { selectedIndex = 0 }
    }

    private var results: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(SearchHit.Kind.allCases, id: \.self) { kind in
                    let group = Array(hits.enumerated()).filter { $0.element.kind == kind }
                    if !group.isEmpty {
                        Text(kind.groupTitle)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, Space.lg)
                            .padding(.top, Space.sm)
                            .padding(.bottom, Space.xs)
                        ForEach(group, id: \.element.id) { pair in
                            row(pair.element, isSelected: pair.offset == selectedIndex)
                        }
                    }
                }
            }
            .padding(.bottom, Space.sm)
        }
        .frame(maxHeight: 360)
    }

    private func row(_ hit: SearchHit, isSelected: Bool) -> some View {
        HStack(spacing: Space.md) {
            Image(systemName: hit.kind.symbol)
                .foregroundStyle(.secondary)
                .frame(width: 20)
            VStack(alignment: .leading, spacing: 2) {
                Text(hit.title).lineLimit(1)
                Text(hit.detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: Space.md)
            Text(hit.topicID)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, Space.md)
        .padding(.vertical, Space.sm)
        .background(isSelected ? Palette.accent.opacity(0.18) : Color.clear,
                    in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .padding(.horizontal, Space.sm)
        .contentShape(Rectangle())
        .onTapGesture { model.open(hit) }
    }

    private func openSelected(directly: Bool) {
        guard hits.indices.contains(selectedIndex) else { return }
        let hit = hits[selectedIndex]
        if directly, hit.kind != .note { model.openDirectly(hit) } else { model.open(hit) }
    }
}

extension SearchHit.Kind {
    var groupTitle: String {
        switch self {
        case .note: "Notes"
        case .link: "Links"
        case .file: "Files"
        }
    }

    var symbol: String {
        switch self {
        case .note: "doc.text"
        case .link: "link"
        case .file: "doc"
        }
    }
}
```

- [ ] **Step 2: Show it over the split view** — in `ContentView.body`, add this line after the closing brace of `NavigationSplitView { … } detail: { … }` and before `.task {`:

```swift
        .overlay { if model.isSearchPresented { SearchPanel() } }
```

- [ ] **Step 3: Build and snapshot**

```bash
./build.sh && APP_SNAPSHOT_PAGES=search tools/snap.sh
```
Expected: `search-light.png` and `-dark.png` show the glass panel with "deploy", a Notes group with deploy-steps first and first-week second, the first row highlighted.

- [ ] **Step 4: Try it by hand** — `./build.sh --open`, press ⌘K, type `prod`, press ↓ then Return: the Lattice Links grid shows with Prod outlined in the accent color.

- [ ] **Step 5: Commit**

```bash
git add -A && git commit -m "Command-K search panel across notes, links, and files"
```

---

### Task 9: Recently Deleted

**Files:**
- Create: `Sources/Lattice/RecentlyDeleted/RecentlyDeletedView.swift`
- Modify: `Sources/Lattice/ContentView.swift` (DetailView)

- [ ] **Step 1: Write `Sources/Lattice/RecentlyDeleted/RecentlyDeletedView.swift`**

```swift
import SwiftUI
import LatticeKit

/// Deleted link and linked-file tiles, newest first, with Restore and Delete Permanently.
struct RecentlyDeletedView: View {
    @Environment(AppModel.self) private var model
    @State private var selection: Set<DeletedTile.ID> = []

    var body: some View {
        List(selection: $selection) {
            ForEach(model.recentlyDeleted) { item in
                row(item)
                    .tag(item.id)
                    .contextMenu {
                        Button("Restore") { model.restore(targets(item)) }
                        Button("Delete Permanently", role: .destructive) { model.deletePermanently(targets(item)) }
                    }
            }
        }
        .overlay {
            if model.recentlyDeleted.isEmpty {
                ContentUnavailableView("Nothing Recently Deleted", systemImage: "trash",
                                       description: Text("Deleted links and linked files stay here for 30 days."))
            }
        }
        .navigationTitle("Recently Deleted")
        .toolbar {
            ToolbarItem {
                Button("Restore", systemImage: "arrow.uturn.backward") {
                    model.restore(selection)
                    selection = []
                }
                .disabled(selection.isEmpty)
                .help("Put the selected items back where they were")
            }
            ToolbarItem {
                Button("Delete Permanently", systemImage: "trash.slash") {
                    model.deletePermanently(selection)
                    selection = []
                }
                .disabled(selection.isEmpty)
                .help("Remove the selected items for good")
            }
        }
    }

    /// The right-clicked row, or every selected row when it is one of them.
    private func targets(_ item: DeletedTile) -> Set<DeletedTile.ID> {
        selection.contains(item.id) ? selection : [item.id]
    }

    private func row(_ item: DeletedTile) -> some View {
        HStack(spacing: Space.md) {
            TileIconView(tile: item.removed.tile, side: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.removed.tile.displayTitle)
                Text(item.removed.tile.subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: Space.md)
            VStack(alignment: .trailing, spacing: 2) {
                Text([item.topicID, item.removed.sectionTitle].compactMap { $0 }.joined(separator: " › "))
                    .font(.caption)
                Text(item.deletedAt, format: .relative(presentation: .named))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, Space.xs)
    }
}
```

- [ ] **Step 2: Wire it** — in `DetailView`, replace:

```swift
        case .recentlyDeleted?:
            Text("Recently Deleted")
```

with:

```swift
        case .recentlyDeleted?:
            RecentlyDeletedView()
```

- [ ] **Step 3: Build, self-test, snapshot**

```bash
./build.sh && tools/selftest.sh && APP_SNAPSHOT_PAGES=recently-deleted tools/snap.sh
```
Expected: `SELFTEST PASS 11 checks`; the snapshot lists Spec (Lattice › Docs) and Dev (Lattice › Environments), with the sidebar badge showing 2.

- [ ] **Step 4: Commit**

```bash
git add -A && git commit -m "Recently Deleted: restore and delete permanently"
```

---

### Task 10: Note view mock-up

**Files:**
- Create: `Sources/Lattice/Notes/NoteMockView.swift`
- Modify: `Sources/Lattice/ContentView.swift` (DetailView)

- [ ] **Step 1: Write `Sources/Lattice/Notes/NoteMockView.swift`**

````swift
import SwiftUI
import LatticeKit

/// PROTOTYPE ONLY (M1): a read-only rendering of a note, showing how the M4
/// CodeMirror editor will look away from the cursor. M4 deletes this file.
struct NoteMockView: View {
    let topic: Topic
    let note: Note

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.md) {
                ForEach(Array(MockMarkdown.blocks(note.body).enumerated()), id: \.offset) { pair in
                    blockView(pair.element)
                }
            }
            .frame(maxWidth: 720, alignment: .leading)
            .padding(.horizontal, Space.section)
            .padding(.vertical, Space.xxl)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .navigationTitle(note.title)
        .navigationSubtitle(topic.name)
    }

    @ViewBuilder
    private func blockView(_ block: MockMarkdown.Block) -> some View {
        switch block {
        case .heading(let level, let text):
            inline(text)
                .font(level == 1 ? .largeTitle.bold() : level == 2 ? .title2.bold() : .title3.weight(.semibold))
                .padding(.top, level == 1 ? 0 : Space.sm)
        case .paragraph(let text):
            inline(text).lineSpacing(4)
        case .bullet(let text):
            HStack(alignment: .firstTextBaseline, spacing: Space.sm) {
                Text("•").foregroundStyle(.secondary)
                inline(text)
            }
        case .check(let done, let text):
            HStack(alignment: .firstTextBaseline, spacing: Space.sm) {
                Image(systemName: done ? "checkmark.square.fill" : "square")
                    .foregroundStyle(done ? Palette.accent : Color.secondary)
                inline(text)
                    .strikethrough(done)
                    .foregroundStyle(done ? Color.secondary : Color.primary)
            }
        case .code(let code):
            Text(code)
                .font(.system(.callout, design: .monospaced))
                .textSelection(.enabled)
                .padding(Space.md)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        case .table(let rows):
            Grid(alignment: .leading, horizontalSpacing: Space.xl, verticalSpacing: Space.sm) {
                ForEach(Array(rows.enumerated()), id: \.offset) { row in
                    GridRow {
                        ForEach(Array(row.element.enumerated()), id: \.offset) { cell in
                            inline(cell.element).fontWeight(row.offset == 0 ? .semibold : .regular)
                        }
                    }
                    if row.offset == 0 { Divider() }
                }
            }
            .padding(Space.md)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(.separator))
        }
    }

    /// Inline Markdown (bold, italic, `code`, links); [[wiki-links]] show as links.
    private func inline(_ text: String) -> Text {
        let linked = text.replacing(/\[\[([^\]]+)\]\]/) { match in "[\(match.1)](lattice://note/\(match.1))" }
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        let attributed = (try? AttributedString(markdown: linked, options: options)) ?? AttributedString(text)
        return Text(attributed)
    }
}

/// PROTOTYPE ONLY: just enough block parsing for NoteMockView.
enum MockMarkdown {
    enum Block: Hashable {
        case heading(Int, String)
        case paragraph(String)
        case bullet(String)
        case check(Bool, String)
        case code(String)
        case table([[String]])
    }

    static func blocks(_ text: String) -> [Block] {
        var blocks: [Block] = []
        var lines = text.components(separatedBy: "\n")[...]
        while let line = lines.popFirst() {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty { continue }
            if trimmed.hasPrefix("```") {
                var code: [String] = []
                while let next = lines.popFirst(), !next.trimmingCharacters(in: .whitespaces).hasPrefix("```") {
                    code.append(next)
                }
                blocks.append(.code(code.joined(separator: "\n")))
            } else if trimmed.hasPrefix("|") {
                var rows = [cells(trimmed)]
                while let next = lines.first, next.trimmingCharacters(in: .whitespaces).hasPrefix("|") {
                    lines.removeFirst()
                    let row = cells(next)
                    let isDivider = row.allSatisfy { cell in cell.allSatisfy { "-: ".contains($0) } }
                    if !isDivider { rows.append(row) }
                }
                blocks.append(.table(rows))
            } else if let level = headingLevel(trimmed) {
                blocks.append(.heading(level, String(trimmed.dropFirst(level + 1))))
            } else if trimmed.hasPrefix("- [ ] ") {
                blocks.append(.check(false, String(trimmed.dropFirst(6))))
            } else if trimmed.lowercased().hasPrefix("- [x] ") {
                blocks.append(.check(true, String(trimmed.dropFirst(6))))
            } else if trimmed.hasPrefix("- ") {
                blocks.append(.bullet(String(trimmed.dropFirst(2))))
            } else {
                blocks.append(.paragraph(trimmed))
            }
        }
        return blocks
    }

    private static func headingLevel(_ line: String) -> Int? {
        let hashes = line.prefix { $0 == "#" }.count
        guard (1...6).contains(hashes), line.dropFirst(hashes).first == " " else { return nil }
        return hashes
    }

    private static func cells(_ line: String) -> [String] {
        line.trimmingCharacters(in: .whitespaces)
            .trimmingCharacters(in: CharacterSet(charactersIn: "|"))
            .components(separatedBy: "|")
            .map { $0.trimmingCharacters(in: .whitespaces) }
    }
}
````

- [ ] **Step 2: Wire it** — in `DetailView`, replace:

```swift
        case .note(let topicID, let noteID)?:
            Text("Note \(noteID) in \(topicID)")
```

with:

```swift
        case .note(let topicID, let noteID)?:
            if let topic = model.topic(topicID), let note = topic.notes.first(where: { $0.id == noteID }) {
                NoteMockView(topic: topic, note: note)
            } else {
                missing
            }
```

- [ ] **Step 3: Build and snapshot**

```bash
./build.sh && APP_SNAPSHOT_PAGES=note tools/snap.sh
```
Expected: `note-light.png` shows the "Deploy steps" heading, two ticked and two empty checkboxes, a monospaced code block, a three-column table, and "architecture" as an accent-colored link.

- [ ] **Step 4: Commit**

```bash
git add -A && git commit -m "Note view mock-up for the look-and-feel review"
```

---

### Task 11: Welcome screen

**Files:**
- Create: `Sources/Lattice/Welcome/WelcomeView.swift`
- Modify: `Sources/Lattice/ContentView.swift`

- [ ] **Step 1: Write `Sources/Lattice/Welcome/WelcomeView.swift`**

```swift
import AppKit
import SwiftUI

/// First launch: explains the vault and asks for a folder. In M1 the button just shows the sample data.
struct WelcomeView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(spacing: Space.xl) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 96, height: 96)
            Text("Welcome to Lattice")
                .font(.largeTitle.bold())
            Text("Lattice keeps your notes, links, and files as plain files in a folder you choose. Pick an existing folder, like an Obsidian vault, or a new empty one.")
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
                .frame(maxWidth: 420)
            Button("Choose Vault Folder…") { model.showsWelcome = false }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
        }
        .padding(Space.section)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .gridArea("welcome")
    }
}
```

- [ ] **Step 2: Show it** — replace the `ContentView` struct (not `DetailView`) in `Sources/Lattice/ContentView.swift` with:

```swift
struct ContentView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        Group {
            if model.showsWelcome { WelcomeView() } else { main }
        }
        .task {
            SelfTest.runIfRequested(model: model)
            Snapshot.runIfRequested(model: model, openSettings: openSettings)
        }
    }

    private var main: some View {
        NavigationSplitView {
            SidebarView()
                .navigationSplitViewColumnWidth(min: 200, ideal: 240, max: 360)
        } detail: {
            DetailView()
        }
        .overlay { if model.isSearchPresented { SearchPanel() } }
    }
}
```

- [ ] **Step 3: Build and snapshot**

```bash
./build.sh && APP_SNAPSHOT_PAGES=welcome tools/snap.sh
```
Expected: `welcome-light.png` shows the icon, title, explanation, and a prominent button, centered.

- [ ] **Step 4: Commit**

```bash
git add -A && git commit -m "Welcome screen"
```

---

### Task 12: Full visual pass

**Files:** any view from Tasks 5–11, only to fix problems found here.

- [ ] **Step 1: Run every check**

```bash
./build.sh && swift test --scratch-path ~/Library/Developer/Lattice/test-build && tools/selftest.sh && tools/snap.sh && tools/grid-lint.sh && swift tools/check-layout.swift /tmp/Lattice-shots/*-layout.json
```
Expected: no warnings; tests pass; `SELFTEST PASS 11 checks`; 10 screens × 2 modes + 2 popover + 4 settings PNGs; `PASS grid-lint`; check-layout PASS.

- [ ] **Step 2: Review every PNG** with the Read tool against the bama `mac-design` rules (invoke the `bama:mac-design` skill first). Check each: system sidebar and toolbar, no clipped text, readable dark mode, consistent spacing between sections, tile edges aligned with section headings, accent used only for selection and highlights.

- [ ] **Step 3: Fix what's wrong**, re-run Step 1, and commit each fix with a message saying what looks better, e.g. `git commit -am "Align section headings with tile edges"`.

---

### Task 13: App icon

**Files:** `Icon/AppIcon.icon/` (from the template)

- [ ] **Step 1: Invoke the `bama:app-icon` skill** with this brief: "Lattice: an app for organizing work notes, links, and files by topic. Icon idea: an interlocking lattice of rounded tiles (echoing the tile grid), in a calm blue-to-teal gradient on a light background. Must read clearly at 16 pt."

- [ ] **Step 2: Build and review**

```bash
./build.sh && tools/icon_review.sh
```
Expected: the review PNG shows every look (light, dark, tinted, clear) without muddy shapes. Read it with the Read tool.

- [ ] **Step 3: Commit**

```bash
git add -A Icon Resources && git commit -m "Lattice app icon"
```

---

### Task 14: Release script

**Files:**
- Create: `scripts/release.sh`, `docs/INSTALL.md`

- [ ] **Step 1: Write `docs/INSTALL.md`** (also used as the GitHub release notes)

```markdown
# Installing Lattice (no admin rights needed)

1. Download `Lattice-<version>.zip` and double-click it to unzip.
2. Make a folder for your own apps if you don't have one: in Finder, go to your home folder and create `Apps`.
3. Drag `Lattice.app` into `~/Apps`.
4. Double-click Lattice. macOS says it can't verify the developer; click **Done**.
5. Open **System Settings → Privacy & Security**, scroll down to "Lattice was blocked…", click **Open Anyway**, and confirm with your login password.
6. Lattice opens. From now on it opens normally.

**If step 5 has no "Open Anyway" button** (your company may have turned it off), open Terminal and run:

    xattr -d com.apple.quarantine ~/Apps/Lattice.app

Then double-click Lattice again. This only changes your own copy of the app and doesn't need admin rights.

**Updating:** quit Lattice, replace `~/Apps/Lattice.app` with the new one, and repeat steps 4–5 if macOS asks. Your notes live in your vault folder, not in the app, so they're untouched.
```

- [ ] **Step 2: Write `scripts/release.sh`**

```zsh
#!/bin/zsh
# Builds a universal Lattice.app, signs it, zips it, and optionally publishes a GitHub Release.
# Usage: scripts/release.sh                build dist/Lattice-<version>.zip, signed ad hoc
#        scripts/release.sh --publish      also create GitHub Release v<version> (needs gh)
#        SIGN_MODE=developer-id DEVELOPER_ID="Developer ID Application: Name (TEAMID)" \
#          NOTARY_PROFILE=lattice scripts/release.sh     sign, notarize, and staple (paid Apple account)
# The version comes from CFBundleShortVersionString in Info.plist.in.
set -euo pipefail
here=${0:A:h:h}
name=Lattice
version=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$here/Info.plist.in")
mode=${SIGN_MODE:-adhoc}
scratch="$HOME/Library/Developer/$name/release-build"
dist="$here/dist"
app="$dist/$name.app"
zip="$dist/$name-$version.zip"

echo "building $name $version (universal, $mode)"
swift build -c release --arch arm64 --arch x86_64 --package-path "$here" --scratch-path "$scratch"
products="$scratch/apple/Products/Release"
bin="$products/$name"
[[ -x "$bin" ]] || { echo "universal binary not found at $bin"; exit 1; }
lipo -info "$bin"

rm -rf "$dist"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$bin" "$app/Contents/MacOS/$name"
sed -e "s/__BUILD__/$(date +%Y%m%d%H%M)/" "$here/Info.plist.in" > "$app/Contents/Info.plist"
[[ -f "$here/Resources/Assets.car" ]] || "$here/tools/make_icon.sh"
cp -X "$here/Resources/Assets.car" "$here/Resources/AppIcon.icns" "$app/Contents/Resources/"
# SwiftPM resource bundles (the M4 editor ships as one).
for bundle in "$products"/*.bundle(N); do cp -R "$bundle" "$app/Contents/Resources/"; done
xattr -cr "$app"

case $mode in
  adhoc)
    codesign --force --sign - "$app"
    ;;
  developer-id)
    : "${DEVELOPER_ID:?set DEVELOPER_ID}" "${NOTARY_PROFILE:?set NOTARY_PROFILE}"
    codesign --force --options runtime --timestamp --sign "$DEVELOPER_ID" "$app"
    ditto -c -k --keepParent "$app" "$zip"
    xcrun notarytool submit "$zip" --keychain-profile "$NOTARY_PROFILE" --wait
    xcrun stapler staple "$app"
    rm -f "$zip"
    ;;
  *)
    echo "SIGN_MODE must be adhoc or developer-id"
    exit 1
    ;;
esac
codesign --verify --strict --verbose=2 "$app"
ditto -c -k --keepParent "$app" "$zip"
shasum -a 256 "$zip"
echo "built $zip"

if [[ " $* " == *" --publish "* ]]; then
  command -v gh >/dev/null || { echo "gh is not installed: brew install gh, then gh auth login"; exit 1; }
  prerelease=()
  [[ $version == 0.* ]] && prerelease=(--prerelease)
  gh release create "v$version" "$zip" --title "Lattice $version" --notes-file "$here/docs/INSTALL.md" "${prerelease[@]}"
fi
```

- [ ] **Step 3: Make it executable and run it**

```bash
chmod +x scripts/release.sh && scripts/release.sh
```
Expected: `lipo -info` lists `x86_64 arm64`; `codesign --verify` prints `valid on disk` and `satisfies its Designated Requirement`; the last line is `built …/dist/Lattice-0.1.0.zip`.

- [ ] **Step 4: Prove the zip runs like a download on this Mac**

```bash
rm -rf /tmp/lattice-dl && mkdir /tmp/lattice-dl && ditto -x -k dist/Lattice-0.1.0.zip /tmp/lattice-dl \
  && xattr -w com.apple.quarantine "0081;$(printf %x $(date +%s));Safari;" /tmp/lattice-dl/Lattice.app \
  && spctl --assess --type execute -vv /tmp/lattice-dl/Lattice.app; echo "spctl exit $?"
```
Expected: `spctl` rejects it (exit 3, "rejected"). That's the Gatekeeper prompt INSTALL.md walks through. Then `xattr -d com.apple.quarantine /tmp/lattice-dl/Lattice.app && open /tmp/lattice-dl/Lattice.app` opens the app with sample data.

- [ ] **Step 5: Commit**

```bash
git add scripts/release.sh docs/INSTALL.md && git commit -m "Release script: universal, signed zip with install notes"
```

---

### Task 15: GitHub repository and the first release — USER CHECKPOINT

These steps publish to GitHub. **Ask the user before each one**; they run the interactive login themselves.

- [ ] **Step 1: Ask the user** how they'll get the zip onto the work Mac: GitHub in a browser there (needs a GitHub login at work), or another route (AirDrop, USB, email to self). If it isn't GitHub, skip to Task 16 with `dist/Lattice-0.1.0.zip`.

- [ ] **Step 2: Install gh** (if Homebrew exists: `command -v brew`)

```bash
brew install gh
```
Then ask the user to run `! gh auth login` in the prompt (interactive).

- [ ] **Step 3: With the user's OK, create a private repo and push**

```bash
gh repo create lattice --private --source /Users/srife/Projects/Lattice --remote origin --push
```
Expected: the URL of the new private repo.

- [ ] **Step 4: Publish v0.1.0**

```bash
scripts/release.sh --publish
```
Expected: a release URL ending in `/releases/tag/v0.1.0`, marked pre-release, with the zip attached.

---

### Task 16: Run it on the work Mac — USER CHECKPOINT

- [ ] **Step 1:** The user follows `docs/INSTALL.md` on the work Mac.
- [ ] **Step 2:** Record the result in `docs/design/LOOK-AND-FEEL.md` under "Work Mac check" (Task 17 creates the file; create it now if needed): which step worked (Open Anyway, or the `xattr` command), or what blocked it.
- [ ] **Step 3: If it's blocked even with `xattr`**, stop. The decision is the user's: a paid Apple Developer account (`SIGN_MODE=developer-id`), or asking IT. Don't start M2 until it runs.

---

### Task 17: Look-and-feel review and sign-off — USER GATE

**Files:**
- Create: `docs/design/LOOK-AND-FEEL.md`, `docs/design/approved/*.png`

- [ ] **Step 1: Make a review page.** Run `tools/snap.sh`, then publish the PNGs as a private review page with the Artifact tool (call `action: "quickstart"`, `intent: "other"` first; load `artifact-design`). Layout: one section per screen, light and dark side by side, the screen name and what to look at under each. Give the user the link, and remind them that the v0.1.0 app on the work Mac shows the same screens live (hover, popovers, ⌘K).

- [ ] **Step 2: Ask for feedback** on each area, one at a time: (1) sidebar tree and icons, (2) tile sizes, colors, and card style, (3) Files tiles and the link badge, (4) tile editor, (5) ⌘K panel, (6) Recently Deleted, (7) note typography, (8) welcome screen and app icon.

- [ ] **Step 3: Apply changes.** Prefer changing tokens (`TileMetrics`, `Space`, accent in `UI/Theme.swift`) over editing individual views. After each round: `./build.sh && tools/snap.sh`, republish the review page, and commit with what changed (`git commit -am "Look: <what changed>"`). Repeat Steps 2–3 until the user approves every area.

- [ ] **Step 4: Record the sign-off** — write `docs/design/LOOK-AND-FEEL.md`, with the values as they stand at approval (these are the starting values; update any that changed):

```markdown
# Lattice look and feel — signed off

**Approved by:** the user, on <date of approval>  ·  **Build:** v0.1.x (<commit hash>)

Later milestones must match this. Changing anything here needs the user's OK.

## Window
- Two panes: expandable topic tree | detail. Sidebar width 200–360 (ideal 240).
- Sidebar icons: topic `square.stack`, Links `pin`, Files `folder`, note `doc.text`, Recently Deleted `trash` with a count badge.
- Accent: `ThemeStore.defaultID` = `system` (follows the Mac), changeable in Settings → Appearance.

## Tiles (`TileMetrics`)
| Size | Width × height | Icon | Radius | Shows |
|---|---|---|---|---|
| Small | 168 × 40 | 20 | 12 | icon + title |
| Medium | 176 × 112 | 32 | 16 | icon, title, host/file name |
| Large | 240 × 152 | 44 | 16 | + description (2 lines) |
- Card: `.background.secondary`; colored tiles tint 16 %, border 36 %; hover scales 1.02 with a soft shadow; search highlight is a 2 pt accent border.
- Icons: letter on the tile color (no favicon yet), emoji, SF Symbol on the tile color, or the system file-type icon; linked files get a `link.circle.fill` badge.
- Sections: `.headline` secondary heading, 32 pt between sections, 12 pt between tiles.

## Panels
- Tile editor: popover, grouped form, 360 wide; changes apply live.
- ⌘K: Liquid Glass panel 560 wide, 72 pt from the top, results grouped Notes / Links / Files.
- Recently Deleted: list with icon, title, subtitle, "Topic › Section", relative date.

## Notes (target for the M4 editor)
- Text column max 720, 32 pt side margins; H1 `.largeTitle` bold, H2 `.title2` bold, H3 `.title3` semibold.
- Checklists: accent `checkmark.square.fill`, done items struck through and secondary. Code: monospaced callout on a quaternary fill, radius 8. Wiki-links in the accent color.

## Work Mac check
- <result of Task 16>

## Approved screenshots
`docs/design/approved/` — one light and one dark PNG per screen.
```

- [ ] **Step 5: Save the approved screenshots and commit**

```bash
mkdir -p docs/design/approved && cp /tmp/Lattice-shots/*.png docs/design/approved/ \
  && git add docs/design && git commit -m "Look and feel signed off"
```

- [ ] **Step 6: M1 done.** Bump `Info.plist.in` to the approved version if it changed during review, run `scripts/release.sh --publish` if there were changes since v0.1.0, and tell the user M2's plan is next.
