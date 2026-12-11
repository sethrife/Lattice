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
        .popover(isPresented: editingBinding(tile.id), arrowEdge: .bottom) {
            TileEditor(draft: tile, kind: kind, topicID: topic.id)
        }
    }

    private func editingBinding(_ id: Tile.ID) -> Binding<Bool> {
        Binding(get: { model.editingTileID == id },
                set: { if !$0, model.editingTileID == id { model.editingTileID = nil } })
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
