import CoreTransferable
import Foundation

/// Anything that can be dropped on a board: a tile being dragged, a link from a
/// browser, or files from Finder. One type, so every drop target takes all three.
enum BoardDrop: Transferable {
    case item(DragItem)
    case url(URL)

    static var transferRepresentation: some TransferRepresentation {
        ProxyRepresentation(importing: { (item: DragItem) in BoardDrop.item(item) })
        ProxyRepresentation(importing: { (url: URL) in BoardDrop.url(url) })
    }
}
