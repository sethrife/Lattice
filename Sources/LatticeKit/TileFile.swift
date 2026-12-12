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

    /// Where a removed tile's line was, and its exact text, so undo can put it back byte for byte.
    public struct LinePosition: Sendable, Hashable {
        let entry: Int
        let raw: String
    }

    /// Removes a tile's line, remembering exactly where it was.
    public mutating func removeTileKeepingLine(id: Tile.ID) -> (removed: RemovedTile, line: LinePosition)? {
        guard let i = index(ofTile: id) else { return nil }
        let raw = entries[i].raw
        guard let removed = removeTile(id: id) else { return nil }
        return (removed, LinePosition(entry: i, raw: raw))
    }

    /// Undo: the original line at its original place when that place is still in the tile's
    /// section; otherwise the tile's position in its section, or the end of the top section.
    public mutating func restoreTile(_ removed: RemovedTile, line: LinePosition?) {
        if let line, line.entry >= frontmatterCount, line.entry <= entries.count,
           let bounds = sectionBounds().first(where: { $0.range.lowerBound <= line.entry && line.entry <= $0.range.upperBound }),
           bounds.title == removed.sectionTitle {
            entries.insert(.tile(removed.tile, raw: line.raw), at: line.entry)
            return
        }
        let exists = board.sections.contains { $0.title == removed.sectionTitle }
        insertTile(removed.tile, inSection: exists ? removed.sectionTitle : nil, at: exists ? removed.index : nil)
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

    /// Moves a named section (heading, tiles, and its other lines) past its neighbor:
    /// `by: -1` up, `by: 1` down. The unnamed top section stays first. Named
    /// sections are separated by one blank line afterwards.
    public mutating func moveSection(id: UUID, by offset: Int) {
        let named = Array(sectionBounds().dropFirst())
        guard let from = named.firstIndex(where: { $0.id == id }), named.indices.contains(from + offset) else { return }
        let start = named[0].range.lowerBound - 1
        let end = contentEnd
        var blocks = named.map { bounds -> [Entry] in
            var block = Array(entries[(bounds.range.lowerBound - 1)..<min(bounds.range.upperBound, end)])
            while let last = block.last, case .text = last, Self.clean(last.raw).isEmpty { block.removeLast() }
            return block
        }
        blocks.swapAt(from, from + offset)
        var joined: [Entry] = []
        for (i, block) in blocks.enumerated() {
            if i > 0 { joined.append(.text(carriageReturn)) }
            joined += block
        }
        entries.replaceSubrange(start..<end, with: joined)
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
