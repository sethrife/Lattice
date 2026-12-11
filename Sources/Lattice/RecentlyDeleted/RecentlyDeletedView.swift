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
