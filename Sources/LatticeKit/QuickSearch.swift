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
                let detail = line.map { plainLine(String($0)) } ?? topic.name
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

    /// A note line without its Markdown block markers ("# ", "- [ ] ", "- ", "> ").
    static func plainLine(_ line: String) -> String {
        var text = line.trimmingCharacters(in: .whitespaces)
        for marker in [/^#{1,6}\s+/, /^[-*+]\s+\[[ xX]\]\s+/, /^[-*+]\s+/, /^>\s*/] {
            text = text.replacing(marker, with: "", maxReplacements: 1)
        }
        return text
    }

    static func matches(_ text: String, _ query: String) -> Bool {
        text.range(of: query, options: [.caseInsensitive, .diacriticInsensitive]) != nil
    }
}
