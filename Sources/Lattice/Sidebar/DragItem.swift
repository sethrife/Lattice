import CoreTransferable
import UniformTypeIdentifiers
import LatticeKit

/// What a drag inside Lattice carries. Its own type (declared in Info.plist)
/// keeps these drags from dropping as text into other apps.
enum DragItem: Codable, Transferable {
    case topic(Topic.ID)
    case note(topic: Topic.ID, note: Note.ID)
    case tile(kind: String, topic: Topic.ID, id: Tile.ID)

    static var transferRepresentation: some TransferRepresentation {
        CodableRepresentation(contentType: .latticeItem)
    }
}

extension UTType {
    nonisolated static let latticeItem = UTType(exportedAs: "com.srife.lattice.item")
}
