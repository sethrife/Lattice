# M2: Vault Core (LatticeKit) — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** The disk layer for the vault, as pure, unit-tested LatticeKit code: `TileFile` (parse and write `_links.md` / `_files.md` with a byte-identical round-trip and line-level edits), `Vault` (topics, notes, `.lattice/state.json` ordering, collisions, Trash, self-write tracking), and `FileWatcher` (FSEvents).

**Architecture:** `TileFile` keeps every original line as an entry (text, heading, or tile) and derives a `TileBoard` from them. Edits replace, insert, or remove only the affected entries. `Vault` is a `@MainActor` class that owns all disk I/O for a vault root and records its own writes so `externalChanges(_:)` can filter FSEvents. `FileWatcher` is a small FSEvents wrapper. No UI changes in M2; M3 wires these into `AppModel`.

**Tech Stack:** Swift 6, Foundation, CoreServices (FSEvents), Swift Testing.

**Spec:** §3 items 1–3 and 6–7, §4, §5, §5.1, §6, §7 of `docs/superpowers/specs/2026-12-11-lattice-design.md`.

---

## File map

| File | Responsibility |
|---|---|
| `Sources/LatticeKit/Tile.swift` | Modify: add `extras` (unknown attributes kept verbatim) |
| `Sources/LatticeKit/TileFile.swift` | Parse / serialize / edit tile files |
| `Sources/LatticeKit/Vault.swift` | `VaultState`, `Vault` |
| `Sources/LatticeKit/FileWatcher.swift` | FSEvents stream → changed paths |
| `Tests/LatticeKitTests/TileFileTests.swift` | TileFile tests |
| `Tests/LatticeKitTests/VaultTests.swift` | Vault tests on a temp copy of `SampleVault/` |
| `Tests/LatticeKitTests/FileWatcherTests.swift` | FSEvents integration tests |
| `SampleVault/` | Fixture vault (also the demo vault for M3) |

Test command throughout: `swift test --scratch-path ~/Library/Developer/Lattice/test-build`

---

### Task 1: TileFile

**Files:** Modify `Sources/LatticeKit/Tile.swift`; create `Sources/LatticeKit/TileFile.swift`; test `Tests/LatticeKitTests/TileFileTests.swift`.

- [ ] **Step 1: Add `extras` to `Tile`** in `Sources/LatticeKit/Tile.swift`

After `public var desc: String?` add:

```swift
    /// Attributes Lattice doesn't understand, kept verbatim (e.g. `pinned=yes`), so writing never drops them.
    public var extras: [String]
```

Change the initializer's last parameter and body: the signature ends `icon: TileIcon = .auto, desc: String? = nil, extras: [String] = []) {` and the body gains `self.extras = extras`.

- [ ] **Step 2: Write the failing tests** — `Tests/LatticeKitTests/TileFileTests.swift`

```swift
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
```

- [ ] **Step 3: Run and confirm failure** — expected: `cannot find 'TileFile' in scope`.

- [ ] **Step 4: Implement** — `Sources/LatticeKit/TileFile.swift`

```swift
import Foundation

/// A `_links.md` or `_files.md` file (spec §5, §5.1). Parsing keeps every
/// original line, so writing back a file Lattice didn't change gives identical
/// bytes, and each edit rewrites only the lines it affects.
public struct TileFile: Sendable {
    enum Entry: Sendable {
        /// Frontmatter, blank lines, and anything that isn't a section or tile: kept as-is.
        case text(String)
        case heading(id: UUID, title: String, raw: String)
        case tile(Tile, raw: String)

        var raw: String {
            switch self {
            case .text(let raw), .heading(_, _, let raw), .tile(_, let raw): raw
            }
        }
    }

    struct SectionBounds {
        let id: UUID
        let title: String?
        /// The entries after the heading, up to the next heading.
        let range: Range<Int>
    }

    public let kind: BoardKind
    var entries: [Entry]
    /// How many leading entries are frontmatter, both `---` lines included. 0 when there is none.
    var frontmatterCount: Int
    let topSectionID = UUID()
    /// "\r" when the file uses Windows line endings; added to lines Lattice writes.
    let carriageReturn: String

    public init(kind: BoardKind, text: String) {
        self.kind = kind
        let lines = text.components(separatedBy: "\n")
        carriageReturn = lines.contains { $0.hasSuffix("\r") } ? "\r" : ""
        var count = 0
        if let first = lines.first, Self.clean(first) == "---",
           let close = lines.indices.dropFirst().first(where: { Self.clean(lines[$0]) == "---" }) {
            count = close + 1
        }
        frontmatterCount = count
        entries = lines.enumerated().map { pair in
            pair.offset < count ? .text(pair.element) : Self.parse(pair.element, kind: kind)
        }
    }

    /// A new file holding only the frontmatter marker.
    public static func empty(kind: BoardKind) -> TileFile {
        TileFile(kind: kind, text: "---\nlattice: \(kind.rawValue)\n---\n")
    }

    /// The file's text: the original bytes for every line no edit touched.
    public var text: String { entries.map(\.raw).joined(separator: "\n") }

    public var defaultSize: TileSize {
        for index in frontmatterKeyRange {
            if let value = Self.frontmatterValue(entries[index].raw, key: "tileSize"), let size = TileSize(rawValue: value) {
                return size
            }
        }
        return .medium
    }

    /// Sections in file order; the first is always the unnamed top section.
    public var board: TileBoard {
        var sections = [TileSection(id: topSectionID, title: nil)]
        for entry in entries {
            switch entry {
            case .heading(let id, let title, _): sections.append(TileSection(id: id, title: title))
            case .tile(let tile, _): sections[sections.count - 1].tiles.append(tile)
            case .text: break
            }
        }
        return TileBoard(defaultSize: defaultSize, sections: sections)
    }

    // MARK: - Edits

    /// Rewrites the tile's line. false when no tile has that id.
    @discardableResult
    public mutating func updateTile(_ tile: Tile) -> Bool {
        guard let i = index(ofTile: tile.id), case .tile(let old, let raw) = entries[i] else { return false }
        guard old != tile else { return true }
        entries[i] = .tile(tile, raw: Self.indent(of: raw) + line(for: tile) + Self.carriageReturn(of: raw))
        return true
    }

    /// Removes the tile's line and reports where the tile was.
    @discardableResult
    public mutating func removeTile(id: Tile.ID) -> RemovedTile? {
        var copy = board
        guard let removed = copy.remove(tileID: id), let i = index(ofTile: id) else { return nil }
        entries.remove(at: i)
        return removed
    }

    /// Inserts a tile into the section titled `section` (nil: the unnamed top section),
    /// before the tile now at `index`, or after the section's last tile. A section
    /// that doesn't exist yet is added at the end of the file.
    public mutating func insertTile(_ tile: Tile, inSection section: String?, at index: Int? = nil) {
        let entry = Entry.tile(tile, raw: line(for: tile) + carriageReturn)
        guard let bounds = sectionBounds().first(where: { $0.title == section }) else {
            appendSection(section ?? "", with: [entry])
            return
        }
        let slots = bounds.range.filter { if case .tile = entries[$0] { true } else { false } }
        let position: Int
        if let index, slots.indices.contains(index) {
            position = slots[index]
        } else if let last = slots.last {
            position = last + 1
        } else {
            position = min(bounds.range.lowerBound, contentEnd)
        }
        entries.insert(entry, at: position)
    }

    /// Moves a tile to another section (or position in its own), keeping its line's text.
    public mutating func moveTile(id: Tile.ID, toSection section: String?, at index: Int? = nil) {
        guard let tile = board.tile(id: id) else { return }
        removeTile(id: id)
        insertTile(tile, inSection: section, at: index)
    }

    /// Adds an empty `## title` section at the end of the file.
    public mutating func addSection(_ title: String) {
        appendSection(title, with: [])
    }

    public mutating func renameSection(id: UUID, to title: String) {
        guard let i = entries.firstIndex(where: { if case .heading(let hid, _, _) = $0 { hid == id } else { false } }) else { return }
        entries[i] = .heading(id: id, title: title, raw: "## \(title)" + Self.carriageReturn(of: entries[i].raw))
    }

    /// Removes a section's heading and tiles and returns the tiles. Its other lines stay where they are.
    @discardableResult
    public mutating func removeSection(id: UUID) -> [Tile] {
        guard id != topSectionID, let bounds = sectionBounds().first(where: { $0.id == id }) else { return [] }
        var removed: [Tile] = []
        for i in bounds.range.reversed() {
            if case .tile(let tile, _) = entries[i] {
                removed.insert(tile, at: 0)
                entries.remove(at: i)
            }
        }
        entries.remove(at: bounds.range.lowerBound - 1)
        return removed
    }

    /// Sets `tileSize:` in the frontmatter, creating the frontmatter when there is none.
    public mutating func setDefaultSize(_ size: TileSize) {
        let line = "tileSize: \(size.rawValue)"
        if let i = frontmatterKeyRange.first(where: { Self.frontmatterValue(entries[$0].raw, key: "tileSize") != nil }) {
            entries[i] = .text(line + Self.carriageReturn(of: entries[i].raw))
        } else if frontmatterCount > 0 {
            entries.insert(.text(line + carriageReturn), at: frontmatterCount - 1)
            frontmatterCount += 1
        } else {
            let block = ["---", "lattice: \(kind.rawValue)", line, "---"].map { Entry.text($0 + carriageReturn) }
            entries.insert(contentsOf: block, at: 0)
            frontmatterCount = block.count
        }
    }

    // MARK: - Layout helpers

    var frontmatterKeyRange: Range<Int> {
        frontmatterCount >= 2 ? 1..<(frontmatterCount - 1) : 0..<0
    }

    /// Where content ends: before the empty entry a trailing newline leaves.
    var contentEnd: Int {
        entries.count > frontmatterCount && entries.last?.raw == "" ? entries.count - 1 : entries.count
    }

    func index(ofTile id: Tile.ID) -> Int? {
        entries.firstIndex { if case .tile(let tile, _) = $0 { tile.id == id } else { false } }
    }

    func sectionBounds() -> [SectionBounds] {
        var result: [SectionBounds] = []
        var current: (id: UUID, title: String?, start: Int) = (topSectionID, nil, frontmatterCount)
        for i in frontmatterCount..<entries.count {
            if case .heading(let id, let title, _) = entries[i] {
                result.append(SectionBounds(id: current.id, title: current.title, range: current.start..<i))
                current = (id, title, i + 1)
            }
        }
        result.append(SectionBounds(id: current.id, title: current.title, range: current.start..<entries.count))
        return result
    }

    private mutating func appendSection(_ title: String, with tiles: [Entry]) {
        let end = contentEnd
        var block: [Entry] = []
        if end > frontmatterCount, !Self.clean(entries[end - 1].raw).isEmpty {
            block.append(.text(carriageReturn))
        }
        block.append(.heading(id: UUID(), title: title, raw: "## \(title)" + carriageReturn))
        block += tiles
        entries.insert(contentsOf: block, at: end)
    }

    // MARK: - Writing a tile line

    static let pathAllowed: CharacterSet = {
        var set = CharacterSet.urlPathAllowed
        set.remove(charactersIn: "()")
        return set
    }()

    func line(for tile: Tile) -> String {
        var attributes: [String] = []
        if let color = tile.color { attributes.append("color=\(color.serialized)") }
        if let size = tile.size { attributes.append("size=\(size.rawValue)") }
        if tile.icon != .auto { attributes.append(Self.token("icon", tile.icon.serialized)) }
        if let desc = tile.desc { attributes.append("desc=\(Self.quote(desc))") }
        let target: String
        switch tile.target {
        case .web(let url):
            target = Self.encodeParentheses(url.absoluteString)
        case .copiedFile(let path):
            target = path.addingPercentEncoding(withAllowedCharacters: Self.pathAllowed) ?? path
        case .linkedFile(let url):
            target = Self.encodeParentheses(url.absoluteString)
            attributes.append("linked")
        }
        attributes += tile.extras
        let comment = attributes.isEmpty ? "" : " <!-- lattice: \(attributes.joined(separator: " ")) -->"
        return "- [\(Self.escape(tile.title))](\(target))\(comment)"
    }

    static func encodeParentheses(_ text: String) -> String {
        text.replacingOccurrences(of: "(", with: "%28").replacingOccurrences(of: ")", with: "%29")
    }

    static func escape(_ title: String) -> String {
        title.replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "[", with: "\\[")
            .replacingOccurrences(of: "]", with: "\\]")
    }

    static func unescape(_ text: String) -> String {
        text.replacing(#/\\(.)/#) { String($0.1) }
    }

    static func quote(_ value: String) -> String {
        "\"" + value.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") + "\""
    }

    static func token(_ key: String, _ value: String?) -> String {
        guard let value else { return key }
        let plain = !value.isEmpty && !value.contains(where: { $0.isWhitespace || $0 == "\"" })
        return plain ? "\(key)=\(value)" : "\(key)=\(quote(value))"
    }

    // MARK: - Reading a line

    static func clean(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func indent(of raw: String) -> String {
        String(raw.prefix { $0 == " " || $0 == "\t" })
    }

    static func carriageReturn(of raw: String) -> String {
        raw.hasSuffix("\r") ? "\r" : ""
    }

    static func frontmatterValue(_ raw: String, key: String) -> String? {
        let line = clean(raw)
        guard line.hasPrefix(key + ":") else { return nil }
        return clean(String(line.dropFirst(key.count + 1)))
    }

    static func parse(_ raw: String, kind: BoardKind) -> Entry {
        let line = raw.hasSuffix("\r") ? String(raw.dropLast()) : raw
        if let match = line.wholeMatch(of: #/##[ \t]+(.*?)[ \t]*/#), !match.1.isEmpty {
            return .heading(id: UUID(), title: String(match.1), raw: raw)
        }
        if let match = line.wholeMatch(of: #/[ \t]*[-*+][ \t]+\[((?:\\.|[^\]\\])*)\]\(([^()\s]+)\)[ \t]*(?:<!--[ \t]*lattice:(.*?)-->)?[ \t]*/#),
           let tile = makeTile(title: unescape(String(match.1)), target: String(match.2),
                               attributes: match.3.map { attributes(String($0)) } ?? [], kind: kind) {
            return .tile(tile, raw: raw)
        }
        if kind == .links, let match = line.wholeMatch(of: #/[ \t]*(?:[-*+][ \t]+)?<?(https?://[^\s<>]+)>?[ \t]*/#),
           let url = URL(string: String(match.1)) {
            return .tile(Tile(title: "", target: .web(url)), raw: raw)
        }
        return .text(raw)
    }

    static func attributes(_ text: String) -> [(key: String, value: String?)] {
        text.matches(of: #/([A-Za-z][\w-]*)(?:=("(?:\\.|[^"\\])*"|[^\s"]+))?/#).map { match in
            let value = match.2.map { raw -> String in
                raw.hasPrefix("\"") ? unescape(String(raw.dropFirst().dropLast())) : String(raw)
            }
            return (String(match.1), value)
        }
    }

    static func makeTile(title: String, target: String, attributes: [(key: String, value: String?)], kind: BoardKind) -> Tile? {
        let tileTarget: TileTarget
        switch kind {
        case .links:
            guard let url = URL(string: target) else { return nil }
            tileTarget = .web(url)
        case .files:
            if target.hasPrefix("file://") {
                guard let url = URL(string: target) else { return nil }
                tileTarget = .linkedFile(url)
            } else {
                tileTarget = .copiedFile(relativePath: target.removingPercentEncoding ?? target)
            }
        }
        var tile = Tile(title: title, target: tileTarget)
        for (key, value) in attributes {
            switch (key, value) {
            case ("color", let v?) where TileColor(parsing: v) != nil: tile.color = TileColor(parsing: v)
            case ("size", let v?) where TileSize(rawValue: v) != nil: tile.size = TileSize(rawValue: v)
            case ("icon", let v?) where TileIcon(parsing: v) != nil: tile.icon = TileIcon(parsing: v) ?? .auto
            case ("desc", let v?): tile.desc = v
            case ("linked", nil): break // implied by the file:// target
            default: tile.extras.append(token(key, value))
            }
        }
        return tile
    }
}
```

- [ ] **Step 5: Run and confirm pass**, then commit: `git add Sources/LatticeKit Tests/LatticeKitTests && git commit -m "LatticeKit: TileFile reads and writes _links.md and _files.md line by line"`

---

### Task 2: Vault

**Files:** create `SampleVault/…`, `Sources/LatticeKit/Vault.swift`; test `Tests/LatticeKitTests/VaultTests.swift`.

- [ ] **Step 1: Create the fixture vault**

```bash
cd /Users/srife/Projects/Lattice && mkdir -p SampleVault/Lattice/files SampleVault/Onboarding SampleVault/Team SampleVault/Ideas
cat > SampleVault/Lattice/_links.md <<'EOF'
---
lattice: links
tileSize: medium
---

- [Repository](https://github.example/lattice) <!-- lattice: icon=symbol:chevron.left.forwardslash.chevron.right -->

## Environments
- [Dev](https://dev.lattice.example) <!-- lattice: color=green -->
- [Test](https://test.lattice.example) <!-- lattice: color=yellow -->
- [Prod](https://lattice.example) <!-- lattice: color=red size=large desc="careful!" -->
This line is a note to myself, not a link.

## Docs
- [Spec](https://wiki.example/lattice-spec) <!-- lattice: icon=emoji:📘 pinned=yes -->
EOF
cat > SampleVault/Lattice/_files.md <<'EOF'
---
lattice: files
---

## Runbooks
- [Runbook](files/runbook.pdf) <!-- lattice: color=red desc="on-call" -->
EOF
printf '%%PDF-1.4 placeholder\n' > SampleVault/Lattice/files/runbook.pdf
printf 'placeholder\n' > "SampleVault/Lattice/files/Q4 roadmap.docx"
printf '# Deploy steps\n\n- [x] Merge\n- [ ] Release\n\nSee [[architecture]].\n' > SampleVault/Lattice/deploy-steps.md
printf '# Architecture\n\nNative shell, CodeMirror editor.\n' > SampleVault/Lattice/architecture.md
printf -- '- [HR portal](https://hr.example) <!-- lattice: color=blue -->\n' > SampleVault/Onboarding/_links.md
printf '# First week\n\n- [ ] Request accounts\n' > SampleVault/Onboarding/first-week.md
printf '# One-on-ones\n' > SampleVault/Team/one-on-ones.md
printf '# AI features\n' > SampleVault/Ideas/ai-features.md
printf 'Two\n' > "SampleVault/Ideas/note 2.md"
printf 'Ten\n' > "SampleVault/Ideas/note 10.md"
```

- [ ] **Step 2: Write the failing tests** — `Tests/LatticeKitTests/VaultTests.swift`

```swift
import Foundation
import Testing
@testable import LatticeKit

/// A temp copy of SampleVault/ with a test Trash folder, so tests never touch the real Trash.
@MainActor
private func sampleVault() throws -> (vault: Vault, root: URL, trash: URL) {
    let source = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appending(path: "SampleVault")
    let base = FileManager.default.temporaryDirectory.appending(path: "LatticeTests-\(UUID().uuidString)")
    let dir = base.appending(path: "Vault")
    let trash = base.appending(path: "Trash")
    try FileManager.default.createDirectory(at: trash, withIntermediateDirectories: true)
    try FileManager.default.copyItem(at: source, to: dir)
    let vault = Vault(root: dir) { url in
        let target = trash.appending(path: url.lastPathComponent)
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
    #expect(vault.externalChanges(paths, now: .now.addingTimeInterval(5)).contains(own))
}
```

- [ ] **Step 3: Run and confirm failure** — expected: `cannot find 'Vault' in scope`.

- [ ] **Step 4: Implement** — `Sources/LatticeKit/Vault.swift`

```swift
import Foundation

/// Ordering and window state kept in `.lattice/state.json` (spec §4).
public struct VaultState: Codable, Equatable, Sendable {
    public var topicOrder: [String] = []
    public var noteOrder: [String: [String]] = [:]
    public var expanded: [String] = []

    public init() {}

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        topicOrder = try c.decodeIfPresent([String].self, forKey: .topicOrder) ?? []
        noteOrder = try c.decodeIfPresent([String: [String]].self, forKey: .noteOrder) ?? [:]
        expanded = try c.decodeIfPresent([String].self, forKey: .expanded) ?? []
    }
}

/// Reads and writes the vault folder: the only part of Lattice that touches the disk (spec §6).
@MainActor
public final class Vault {
    /// Moves an item to the Trash and returns where it went.
    public typealias Trash = (URL) throws -> URL?

    /// How long a path Lattice wrote counts as its own change.
    static let ownWriteWindow: TimeInterval = 2

    public let root: URL
    public private(set) var state: VaultState
    private let trash: Trash
    private var recentWrites: [String: Date] = [:]
    private var fileManager: FileManager { .default }

    /// `trash` defaults to the macOS Trash; tests pass their own.
    public init(root: URL, trash: Trash? = nil) {
        let resolved = Self.canonical(root)
        self.root = resolved
        self.trash = trash ?? { url in
            var result: NSURL?
            try FileManager.default.trashItem(at: url, resultingItemURL: &result)
            return result as URL?
        }
        state = Self.readState(resolved.appending(path: ".lattice/state.json"))
    }

    // MARK: - Paths

    var stateURL: URL { root.appending(path: ".lattice/state.json") }

    public func topicURL(_ topic: Topic.ID) -> URL {
        root.appending(path: topic, directoryHint: .isDirectory)
    }

    public func noteURL(_ note: Note.ID, in topic: Topic.ID) -> URL {
        topicURL(topic).appending(path: note)
    }

    public func boardURL(_ kind: BoardKind, in topic: Topic.ID) -> URL {
        topicURL(topic).appending(path: kind == .links ? "_links.md" : "_files.md")
    }

    // MARK: - Reading

    /// Topic folders in saved order, then any others by name.
    public func topicNames() throws -> [Topic.ID] {
        let items = try fileManager.contentsOfDirectory(at: root, includingPropertiesForKeys: [.isDirectoryKey],
                                                        options: [.skipsHiddenFiles])
        return Self.ordered(items.filter(Self.isDirectory).map(\.lastPathComponent), saved: state.topicOrder)
    }

    /// A topic's notes in saved order, then any others by name.
    public func noteNames(in topic: Topic.ID) throws -> [Note.ID] {
        let items = try fileManager.contentsOfDirectory(at: topicURL(topic), includingPropertiesForKeys: [.isDirectoryKey],
                                                        options: [.skipsHiddenFiles])
        let names = items
            .filter { !Self.isDirectory($0) && $0.pathExtension.lowercased() == "md" }
            .map(\.lastPathComponent)
            .filter { $0 != "_links.md" && $0 != "_files.md" }
        return Self.ordered(names, saved: state.noteOrder[topic] ?? [])
    }

    public func readNote(_ note: Note.ID, in topic: Topic.ID) throws -> String {
        try String(contentsOf: noteURL(note, in: topic), encoding: .utf8)
    }

    /// The topic's `_links.md` or `_files.md`, or an empty one. For Files, copies in
    /// `files/` that the file doesn't list are added to the top section (spec §3 item 7).
    public func readTileFile(_ kind: BoardKind, in topic: Topic.ID) throws -> TileFile {
        let url = boardURL(kind, in: topic)
        var file = fileManager.fileExists(atPath: url.path)
            ? TileFile(kind: kind, text: try String(contentsOf: url, encoding: .utf8))
            : TileFile.empty(kind: kind)
        guard kind == .files else { return file }
        let filesDir = topicURL(topic).appending(path: "files", directoryHint: .isDirectory)
        let present = ((try? fileManager.contentsOfDirectory(atPath: filesDir.path)) ?? [])
            .filter { !$0.hasPrefix(".") }
            .sorted { $0.localizedStandardCompare($1) == .orderedAscending }
        let listed = Set(file.board.allTiles.compactMap { tile -> String? in
            if case .copiedFile(let path) = tile.target { (path as NSString).lastPathComponent } else { nil }
        })
        for name in present where !listed.contains(name) {
            file.insertTile(Tile(title: (name as NSString).deletingPathExtension,
                                 target: .copiedFile(relativePath: "files/\(name)")), inSection: nil)
        }
        return file
    }

    /// Every topic with its notes and boards.
    public func loadTopics() throws -> [Topic] {
        try topicNames().map { id in
            Topic(name: id,
                  notes: try noteNames(in: id).map { Note(fileName: $0, body: try readNote($0, in: id)) },
                  links: try readTileFile(.links, in: id).board,
                  files: try readTileFile(.files, in: id).board)
        }
    }

    // MARK: - Writing files

    public func writeNote(_ body: String, note: Note.ID, in topic: Topic.ID) throws {
        try write(Data(body.utf8), to: noteURL(note, in: topic))
    }

    public func writeTileFile(_ file: TileFile, in topic: Topic.ID) throws {
        try write(Data(file.text.utf8), to: boardURL(file.kind, in: topic))
    }

    // MARK: - Topics

    @discardableResult
    public func createTopic(named name: String) throws -> Topic.ID {
        let order = try topicNames()
        let id = uniqueName(Self.sanitize(name), in: root)
        try fileManager.createDirectory(at: topicURL(id), withIntermediateDirectories: false)
        recordWrite(topicURL(id))
        state.topicOrder = order + [id]
        try saveState()
        return id
    }

    @discardableResult
    public func renameTopic(_ id: Topic.ID, to name: String) throws -> Topic.ID {
        let newID = uniqueName(Self.sanitize(name), in: root, allowing: id)
        guard newID != id else { return id }
        try move(topicURL(id), to: topicURL(newID))
        state.topicOrder = state.topicOrder.map { $0 == id ? newID : $0 }
        if let notes = state.noteOrder.removeValue(forKey: id) { state.noteOrder[newID] = notes }
        state.expanded = state.expanded.map { $0 == id ? newID : $0 }
        try saveState()
        return newID
    }

    /// Moves the topic folder to the Trash; returns where it went.
    @discardableResult
    public func trashTopic(_ id: Topic.ID) throws -> URL? {
        let url = topicURL(id)
        let trashed = try trash(url)
        recordWrite(url)
        state.topicOrder.removeAll { $0 == id }
        state.noteOrder[id] = nil
        state.expanded.removeAll { $0 == id }
        try saveState()
        return trashed
    }

    public func moveTopic(_ id: Topic.ID, to index: Int) throws {
        state.topicOrder = Self.moving(id, to: index, in: try topicNames())
        try saveState()
    }

    // MARK: - Notes

    /// Creates `<title>.md` (" 2", " 3"… on a clash) at the end of the topic.
    @discardableResult
    public func createNote(titled title: String, in topic: Topic.ID, body: String = "") throws -> Note.ID {
        let order = try noteNames(in: topic)
        let id = uniqueName(Self.noteBase(title), extension: "md", in: topicURL(topic))
        try write(Data(body.utf8), to: noteURL(id, in: topic))
        state.noteOrder[topic] = order + [id]
        try saveState()
        return id
    }

    @discardableResult
    public func renameNote(_ id: Note.ID, in topic: Topic.ID, to title: String) throws -> Note.ID {
        let newID = uniqueName(Self.noteBase(title), extension: "md", in: topicURL(topic), allowing: id)
        guard newID != id else { return id }
        let order = try noteNames(in: topic)
        try move(noteURL(id, in: topic), to: noteURL(newID, in: topic))
        state.noteOrder[topic] = order.map { $0 == id ? newID : $0 }
        try saveState()
        return newID
    }

    /// Moves a note to the end of another topic.
    @discardableResult
    public func moveNote(_ id: Note.ID, from source: Topic.ID, to destination: Topic.ID) throws -> Note.ID {
        let newID = uniqueName((id as NSString).deletingPathExtension, extension: "md", in: topicURL(destination))
        let sourceOrder = try noteNames(in: source)
        let destinationOrder = try noteNames(in: destination)
        try move(noteURL(id, in: source), to: noteURL(newID, in: destination))
        state.noteOrder[source] = sourceOrder.filter { $0 != id }
        state.noteOrder[destination] = destinationOrder + [newID]
        try saveState()
        return newID
    }

    /// Moves the note to the Trash; returns where it went.
    @discardableResult
    public func trashNote(_ id: Note.ID, in topic: Topic.ID) throws -> URL? {
        let url = noteURL(id, in: topic)
        let trashed = try trash(url)
        recordWrite(url)
        state.noteOrder[topic]?.removeAll { $0 == id }
        try saveState()
        return trashed
    }

    public func moveNoteInOrder(_ id: Note.ID, in topic: Topic.ID, to index: Int) throws {
        state.noteOrder[topic] = Self.moving(id, to: index, in: try noteNames(in: topic))
        try saveState()
    }

    // MARK: - Changes from outside

    /// The FileWatcher paths that are real outside changes: inside the vault, not
    /// hidden (`.lattice/`), not an atomic-save temporary file, and not written by Lattice in the last 2 s.
    public func externalChanges(_ paths: [String], now: Date = .now) -> [String] {
        recentWrites = recentWrites.filter { now.timeIntervalSince($0.value) < Self.ownWriteWindow }
        let prefix = root.path + "/"
        return paths.filter { path in
            guard path.hasPrefix(prefix) else { return false }
            let relative = path.dropFirst(prefix.count)
            guard !relative.split(separator: "/").contains(where: { $0.hasPrefix(".") }) else { return false }
            // Atomic saves write a short-lived "name.sb-xxxxxxxx-XXXXXX" file next to the real one.
            guard relative.split(separator: "/").last?.contains(#/\.sb-[0-9a-f]+-\w+$/#) != true else { return false }
            return recentWrites[path] == nil
        }
    }

    // MARK: - Helpers

    private func write(_ data: Data, to url: URL) throws {
        try fileManager.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: url, options: .atomic)
        recordWrite(url)
    }

    private func move(_ source: URL, to destination: URL) throws {
        try fileManager.moveItem(at: source, to: destination)
        recordWrite(source)
        recordWrite(destination)
    }

    private func recordWrite(_ url: URL) {
        recentWrites[url.path] = .now  // built from the canonical root; standardizing would strip /private
    }

    private func saveState() throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try write(try encoder.encode(state), to: stateURL)
    }

    /// The real path (symlinks resolved, `/private` kept), matching the paths FSEvents reports.
    /// `URL.resolvingSymlinksInPath()` strips `/private`, so it can't be used here.
    public nonisolated static func canonical(_ url: URL) -> URL {
        guard let real = realpath(url.path, nil) else { return url.absoluteURL }
        defer { free(real) }
        return URL(fileURLWithPath: String(cString: real), isDirectory: true)
    }

    static func readState(_ url: URL) -> VaultState {
        guard let data = try? Data(contentsOf: url),
              let state = try? JSONDecoder().decode(VaultState.self, from: data) else { return VaultState() }
        return state
    }

    static func isDirectory(_ url: URL) -> Bool {
        (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true
    }

    /// Saved names that still exist, in saved order, then the rest in natural name order.
    static func ordered(_ names: [String], saved: [String]) -> [String] {
        let present = Set(names)
        var seen = Set<String>()
        let kept = saved.filter { present.contains($0) && seen.insert($0).inserted }
        let rest = names.filter { !seen.contains($0) }.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
        return kept + rest
    }

    static func moving(_ name: String, to index: Int, in order: [String]) -> [String] {
        guard let from = order.firstIndex(of: name) else { return order }
        var result = order
        result.remove(at: from)
        result.insert(name, at: min(max(index, 0), result.count))
        return result
    }

    /// Replaces `/` and `:` with `-`, trims spaces and leading dots; "Untitled" when nothing is left.
    static func sanitize(_ name: String) -> String {
        var cleaned = name.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        while cleaned.hasPrefix(".") { cleaned.removeFirst() }
        cleaned = cleaned.trimmingCharacters(in: .whitespacesAndNewlines)
        return cleaned.isEmpty ? "Untitled" : cleaned
    }

    static func noteBase(_ title: String) -> String {
        let cleaned = sanitize(title)
        return cleaned.lowercased().hasSuffix(".md") ? sanitize(String(cleaned.dropLast(3))) : cleaned
    }

    /// `base`, or `base 2`, `base 3`… so nothing in `directory` is overwritten. `allowing`
    /// is the item's current name, which may be reused (or re-cased).
    func uniqueName(_ base: String, extension ext: String? = nil, in directory: URL, allowing current: String? = nil) -> String {
        var n = 1
        while true {
            let candidate = (n == 1 ? base : "\(base) \(n)") + (ext.map { ".\($0)" } ?? "")
            if let current, candidate.lowercased() == current.lowercased() { return candidate }
            if !fileManager.fileExists(atPath: directory.appending(path: candidate).path) { return candidate }
            n += 1
        }
    }
}
```

- [ ] **Step 5: Run and confirm pass**, then commit: `git add SampleVault Sources/LatticeKit Tests/LatticeKitTests && git commit -m "LatticeKit: Vault reads and writes topics, notes, boards, and saved order"`

---

### Task 3: FileWatcher

**Files:** create `Sources/LatticeKit/FileWatcher.swift`; test `Tests/LatticeKitTests/FileWatcherTests.swift`.

- [ ] **Step 1: Write the failing tests** — `Tests/LatticeKitTests/FileWatcherTests.swift`

```swift
import Foundation
import Testing
@testable import LatticeKit

/// Paths a FileWatcher reported, collected across threads.
private final class Collected: @unchecked Sendable {
    private let lock = NSLock()
    private var paths: [String] = []
    func add(_ new: [String]) { lock.withLock { paths += new } }
    var all: [String] { lock.withLock { paths } }
}

private func waitFor(_ condition: @Sendable () -> Bool) async throws {
    for _ in 0..<50 where !condition() {
        try await Task.sleep(for: .milliseconds(100))
    }
}

@Test func reportsFilesWrittenInTheFolder() async throws {
    let dir = FileManager.default.temporaryDirectory.appending(path: "LatticeWatch-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    let collected = Collected()
    let watcher = FileWatcher(root: dir, latency: 0.1) { collected.add($0) }
    watcher.start()
    defer { watcher.stop() }
    try await Task.sleep(for: .milliseconds(300))
    try "hello".write(to: dir.appending(path: "note.md"), atomically: false, encoding: .utf8)
    try await waitFor { collected.all.contains { $0.hasSuffix("/note.md") } }
    #expect(collected.all.contains { $0.hasSuffix("/note.md") })
}

@MainActor @Test func vaultFiltersItsOwnWritesFromWatcherEvents() async throws {
    let dir = FileManager.default.temporaryDirectory.appending(path: "LatticeWatch-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: dir.appending(path: "Lattice"), withIntermediateDirectories: true)
    let vault = Vault(root: dir)
    let collected = Collected()
    let watcher = FileWatcher(root: vault.root, latency: 0.1) { collected.add($0) }
    watcher.start()
    defer { watcher.stop() }
    try await Task.sleep(for: .milliseconds(300))
    try vault.writeNote("# Mine", note: "mine.md", in: "Lattice")
    _ = try vault.createNote(titled: "also mine", in: "Lattice")
    try "outside".write(to: vault.root.appending(path: "Lattice/outside.md"), atomically: true, encoding: .utf8)
    try await waitFor { collected.all.contains { $0.hasSuffix("/outside.md") } }
    let external = vault.externalChanges(collected.all)
    #expect(external.contains { $0.hasSuffix("/outside.md") })
    #expect(Set(external.map { ($0 as NSString).lastPathComponent }).isSubset(of: ["outside.md", "Lattice"]))
}
```

- [ ] **Step 2: Run and confirm failure** — expected: `cannot find 'FileWatcher' in scope`.

- [ ] **Step 3: Implement** — `Sources/LatticeKit/FileWatcher.swift`

```swift
import CoreServices
import Foundation

/// Watches a folder tree with FSEvents and reports changed file paths in batches
/// (spec §6). `onChange` runs on a background queue; hop to the main actor to use it.
public final class FileWatcher: @unchecked Sendable {
    private let root: URL
    private let latency: CFTimeInterval
    private let onChange: @Sendable ([String]) -> Void
    private let queue = DispatchQueue(label: "Lattice.FileWatcher")
    private var stream: FSEventStreamRef?

    public init(root: URL, latency: CFTimeInterval = 0.3, onChange: @escaping @Sendable ([String]) -> Void) {
        self.root = Vault.canonical(root)
        self.latency = latency
        self.onChange = onChange
    }

    public func start() {
        guard stream == nil else { return }
        var context = FSEventStreamContext(version: 0, info: Unmanaged.passUnretained(self).toOpaque(),
                                           retain: nil, release: nil, copyDescription: nil)
        let callback: FSEventStreamCallback = { _, info, _, paths, _, _ in
            guard let info else { return }
            let watcher = Unmanaged<FileWatcher>.fromOpaque(info).takeUnretainedValue()
            let list = (unsafeBitCast(paths, to: NSArray.self) as? [String]) ?? []
            watcher.onChange(Array(Set(list)).sorted())
        }
        let flags = FSEventStreamCreateFlags(kFSEventStreamCreateFlagFileEvents | kFSEventStreamCreateFlagUseCFTypes
                                             | kFSEventStreamCreateFlagNoDefer)
        guard let created = FSEventStreamCreate(nil, callback, &context, [root.path] as CFArray,
                                                FSEventStreamEventId(kFSEventStreamEventIdSinceNow), latency, flags) else { return }
        FSEventStreamSetDispatchQueue(created, queue)
        FSEventStreamStart(created)
        stream = created
    }

    public func stop() {
        guard let stream else { return }
        FSEventStreamStop(stream)
        FSEventStreamInvalidate(stream)
        FSEventStreamRelease(stream)
        self.stream = nil
    }

    deinit { stop() }
}
```

- [ ] **Step 4: Run and confirm pass**, then commit: `git add Sources/LatticeKit Tests/LatticeKitTests && git commit -m "LatticeKit: FileWatcher reports outside changes; Vault ignores its own writes"`

---

### Task 4: Wrap-up

- [ ] **Step 1:** Run the whole suite, `./build.sh` (the app must still build with `Tile.extras`), and `tools/selftest.sh`. Expected: all pass, no warnings.
- [ ] **Step 2:** In `CLAUDE.md`, change the M1 status line to: `**Status:** M1 prototype UI on in-memory sample data; M2 vault core (TileFile, Vault, FileWatcher) in LatticeKit, not yet wired to the UI (M3). \`SampleVault/\` is the test and demo vault.`
- [ ] **Step 3:** Commit: `git commit -am "Docs: M2 status"`
