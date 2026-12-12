import Foundation

/// `.lattice/deleted-tiles.md` (spec §5.0): deleted link and linked-file tiles in
/// the usual tile line format, under one heading per deletion, topic, and section:
///
///     ## 2026-12-11T14:30:22 · Lattice › Environments
///     - [Prod](https://lattice.corp) <!-- lattice: color=red -->
enum DeletedTilesFile {
    static let header = "# Recently Deleted\n\nDeleted links and linked files. Lattice keeps them here for 30 days.\n"

    static let formatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"
        return formatter
    }()

    /// Entries in file order (oldest first).
    static func parse(_ text: String) -> [DeletedTile] {
        var result: [DeletedTile] = []
        var group: (date: Date, topic: String, section: String?, count: Int)?
        for raw in text.components(separatedBy: "\n") {
            let line = raw.hasSuffix("\r") ? String(raw.dropLast()) : raw
            if let match = line.firstMatch(of: #/^##[ \t]+(\S+)[ \t]+·[ \t]+(.+?)(?:[ \t]+›[ \t]+(.+?))?[ \t]*$/#) {
                group = formatter.date(from: String(match.1)).map { ($0, String(match.2), match.3.map(String.init), 0) }
                continue
            }
            guard let current = group else { continue }
            let kind: BoardKind = line.contains("](file://") ? .files : .links
            guard case .tile(let tile, _) = TileFile.parse(line, kind: kind) else { continue }
            result.append(DeletedTile(removed: RemovedTile(tile: tile, sectionTitle: current.section, index: current.count),
                                      topicID: current.topic, kind: kind, deletedAt: current.date))
            group?.count += 1
        }
        return result
    }

    /// Entries in file order (oldest first); one heading per run of the same deletion, topic, and section.
    static func serialize(_ entries: [DeletedTile]) -> String {
        var text = header
        var lastHeading: String?
        for entry in entries {
            let heading = "\(formatter.string(from: entry.deletedAt)) · \(entry.topicID)" + (entry.removed.sectionTitle.map { " › \($0)" } ?? "")
            if heading != lastHeading {
                text += "\n## \(heading)\n"
                lastHeading = heading
            }
            text += TileFile.empty(kind: entry.kind).line(for: entry.removed.tile) + "\n"
        }
        return text
    }
}
