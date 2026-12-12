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

/// The ⌘K index (spec §6): note titles and bodies, link titles and URLs, file titles
/// and file names, folded for case, accents, and width once. `refresh` reuses every note
/// whose text didn't change, so it's cheap to call before each search.
public final class SearchIndex {
    /// Folded text as UTF-8 bytes. Matching is a byte search (memmem): fast, and exact
    /// on folded text, since UTF-8 matches always start and end on character boundaries.
    struct Folded {
        let bytes: [UInt8]

        init(_ text: String) { bytes = Array(SearchIndex.fold(text).utf8) }

        func contains(_ word: [UInt8]) -> Bool {
            guard !word.isEmpty, bytes.count >= word.count else { return word.isEmpty }
            return bytes.withUnsafeBytes { haystack in
                word.withUnsafeBytes { needle in
                    memmem(haystack.baseAddress, haystack.count, needle.baseAddress, needle.count) != nil
                }
            }
        }
    }

    struct NoteEntry {
        let topic: Topic.ID
        let note: Note.ID
        let title: String
        let body: String
        let foldedTitle: Folded
        let foldedBody: Folded
    }

    struct TileEntry {
        let kind: SearchHit.Kind
        let topic: Topic.ID
        let tile: Tile.ID
        let title: String
        let subtitle: String
        let foldedTitle: Folded
        let foldedLocation: Folded
    }

    private var notes: [NoteEntry] = []
    private var cache: [String: NoteEntry] = [:]
    private var tiles: [TileEntry] = []
    /// How many note bodies were folded; tests check that unchanged notes aren't.
    private(set) var foldedBodies = 0

    public init() {}

    /// Brings the index up to date with `topics`.
    public func refresh(_ topics: [Topic]) {
        var fresh: [String: NoteEntry] = [:]
        var noteList: [NoteEntry] = []
        var tileList: [TileEntry] = []
        for topic in topics {
            for note in topic.notes {
                let key = "\(topic.id)/\(note.id)"
                let entry: NoteEntry
                if let cached = cache[key], cached.body == note.body {
                    entry = cached
                } else {
                    foldedBodies += 1
                    entry = NoteEntry(topic: topic.id, note: note.id, title: note.title, body: note.body,
                                      foldedTitle: Folded(note.title), foldedBody: Folded(note.body))
                }
                fresh[key] = entry
                noteList.append(entry)
            }
            for kind in BoardKind.allCases {
                for tile in topic[kind].allTiles {
                    let location: String = switch tile.target {
                    case .web(let url): url.absoluteString
                    case .copiedFile, .linkedFile: tile.target.fileName ?? ""
                    }
                    tileList.append(TileEntry(kind: kind == .links ? .link : .file, topic: topic.id, tile: tile.id,
                                              title: tile.displayTitle, subtitle: tile.subtitle,
                                              foldedTitle: Folded(tile.displayTitle), foldedLocation: Folded(location)))
                }
            }
        }
        cache = fresh
        notes = noteList
        tiles = tileList
    }

    /// Notes, then links, then files; within each, title matches first. Every word of
    /// the query must appear somewhere in the item.
    public func search(_ query: String, limit: Int = 50) -> [SearchHit] {
        let words = Self.fold(query).split(whereSeparator: \.isWhitespace).map { Array($0.utf8) }
        guard !words.isEmpty else { return [] }
        func hasAll(_ text: Folded) -> Bool { words.allSatisfy(text.contains) }

        var titleNotes: [NoteEntry] = [], bodyNotes: [NoteEntry] = []
        for entry in notes {
            if hasAll(entry.foldedTitle) { titleNotes.append(entry) }
            else if words.allSatisfy({ entry.foldedTitle.contains($0) || entry.foldedBody.contains($0) }) { bodyNotes.append(entry) }
        }
        var titleLinks: [TileEntry] = [], otherLinks: [TileEntry] = [], titleFiles: [TileEntry] = [], otherFiles: [TileEntry] = []
        for entry in tiles {
            let inTitle = hasAll(entry.foldedTitle)
            guard inTitle || words.allSatisfy({ entry.foldedTitle.contains($0) || entry.foldedLocation.contains($0) }) else { continue }
            switch (entry.kind, inTitle) {
            case (.link, true): titleLinks.append(entry)
            case (.link, false): otherLinks.append(entry)
            case (_, true): titleFiles.append(entry)
            case (_, false): otherFiles.append(entry)
            }
        }

        // Snippets only for the results shown.
        var hits: [SearchHit] = []
        for entry in (titleNotes + bodyNotes).prefix(limit) {
            let bodyWords = words.filter { !entry.foldedTitle.contains($0) }
            let wanted = bodyWords.isEmpty ? words : bodyWords
            let line = entry.body.split(whereSeparator: \.isNewline).first { line in
                let folded = Folded(String(line))
                return wanted.contains(where: folded.contains)
            }
            hits.append(SearchHit(kind: .note, topicID: entry.topic, title: entry.title,
                                  detail: line.map { QuickSearch.plainLine(String($0)) } ?? entry.topic,
                                  noteID: entry.note, tileID: nil))
        }
        for entry in (titleLinks + otherLinks + titleFiles + otherFiles).prefix(max(0, limit - hits.count)) {
            hits.append(SearchHit(kind: entry.kind, topicID: entry.topic, title: entry.title, detail: entry.subtitle, noteID: nil, tileID: entry.tile))
        }
        return hits
    }

    static func fold(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
    }
}

/// One-off search over topics, for callers without an index of their own.
public enum QuickSearch {
    public static func search(_ query: String, in topics: [Topic], limit: Int = 50) -> [SearchHit] {
        let index = SearchIndex()
        index.refresh(topics)
        return index.search(query, limit: limit)
    }

    /// A note line without its Markdown block markers ("# ", "- [ ] ", "- ", "> ").
    static func plainLine(_ line: String) -> String {
        var text = line.trimmingCharacters(in: .whitespaces)
        for marker in [/^#{1,6}\s+/, /^[-*+]\s+\[[ xX]\]\s+/, /^[-*+]\s+/, /^>\s*/] {
            text = text.replacing(marker, with: "", maxReplacements: 1)
        }
        return text
    }
}
