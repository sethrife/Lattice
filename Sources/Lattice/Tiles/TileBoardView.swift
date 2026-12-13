import AppKit
import SwiftUI
import LatticeKit

/// A topic's Links or Files grid: sections of tiles that wrap to the window width,
/// each in a box as wide as its tiles (one tile wide when empty).
/// Drag a tile onto another to put it there, or onto a section to move it to the end;
/// the section's box lights up while a drag is anywhere over it.
struct TileBoardView: View {
    @Environment(AppModel.self) private var model
    let topic: Topic
    let kind: BoardKind
    @State private var dropTarget: String?

    private var board: TileBoard { topic[kind] }
    private var namedSections: [TileSection] { board.sections.filter { $0.title != nil } }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.section) {
                ForEach(board.sections) { section in
                    if section.title != nil || !section.tiles.isEmpty { sectionView(section) }
                }
            }
            .padding(Space.margin)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .onTapGesture { model.clearTileSelection() }
            .gridArea("board")
        }
        .overlay { if board.allTiles.isEmpty && namedSections.isEmpty { emptyState } }
        .dropDestination(for: BoardDrop.self) { (drops: [BoardDrop], _: CGPoint) -> Bool in
            model.drop(drops, kind: kind, in: topic.id, section: nil, onto: nil)
        }
        .contextMenu {
            Button("New Section…") { model.ask(.newSection(topic.id, kind)) }
        }
        .task(id: topic.id) { if kind == .files { model.findMovedFiles(in: topic.id) } }
        .navigationTitle(topic.name)
        .navigationSubtitle(kind == .links ? "Links" : "Files")
        .toolbar { toolbar }
    }

    private func sectionView(_ section: TileSection) -> some View {
        let isTargeted = dropTarget == "section/\(section.id)"
            || section.tiles.contains { dropTarget == "tile/\($0.id)" }
            || Snapshot.dropSection.map { $0 == section.title } == true
        let shape = RoundedRectangle(cornerRadius: TileMetrics.sectionRadius(board.defaultSize), style: .continuous)
        return VStack(alignment: .leading, spacing: Space.sm) {
            if let title = section.title {
                Text(title)
                    .font(.headline)
                    .foregroundStyle(.secondary)
                    .gridProbe("section-\(title)", area: "board")
                    .contextMenu { sectionMenu(section) }
            }
            Group {
                if section.tiles.isEmpty {
                    Text(kind == .links ? "Drag links here" : "Drag files here")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .frame(minWidth: TileMetrics.width(board.defaultSize), minHeight: TileMetrics.height(.small))
                } else {
                    FlowLayout(spacing: Space.md) {
                        ForEach(section.tiles) { tile in tileButton(tile, in: section) }
                    }
                }
            }
            .padding(TileMetrics.sectionPadding)
            .background { shape.fill(isTargeted ? Palette.accent.opacity(TileMetrics.dropTintOpacity) : TileMetrics.sectionFill) }
            .overlay {
                shape.strokeBorder(isTargeted ? Palette.accent : TileMetrics.sectionBorder,
                                   lineWidth: isTargeted ? TileMetrics.dropLineWidth : TileMetrics.sectionLineWidth)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .dropDestination(for: BoardDrop.self) { drops, _ in
            model.drop(drops, kind: kind, in: topic.id, section: section.title, onto: nil)
        } isTargeted: { setTarget("section/\(section.id)", $0) }
    }

    @ViewBuilder
    private func sectionMenu(_ section: TileSection) -> some View {
        let index = namedSections.firstIndex { $0.id == section.id } ?? 0
        Button("Rename Section…") { model.ask(.renameSection(topic.id, kind, section.id)) }
        Button("Move Section Up") { model.moveSection(section.id, by: -1, kind: kind, in: topic.id) }
            .disabled(index == 0)
        Button("Move Section Down") { model.moveSection(section.id, by: 1, kind: kind, in: topic.id) }
            .disabled(index == namedSections.count - 1)
        Divider()
        Button("Delete Section", role: .destructive) { model.removeSection(section.id, kind: kind, in: topic.id) }
            .help("Removes the heading. Its tiles move to the top of the board.")
    }

    private func tileButton(_ tile: Tile, in section: TileSection) -> some View {
        let size = tile.effectiveSize(boardDefault: board.defaultSize)
        let fileURL = model.fileURL(for: tile, in: topic.id)
        let isMissing = fileURL != nil && model.isMissing(tile, in: topic.id)
        return Button {
            model.clickTile(tile, kind: kind, in: topic.id, order: board.allTiles.map(\.id))
        } label: {
            TileView(tile: tile, size: size,
                     isHighlighted: model.highlightedTileID == tile.id || dropTarget == "tile/\(tile.id)",
                     isSelected: model.isSelected(tile, kind: kind, in: topic.id),
                     fileURL: fileURL, isMissing: isMissing)
        }
        .buttonStyle(.plain)
        .onHover { inside in
            guard fileURL != nil else { return }
            if inside { model.hoveredFile = (topic.id, tile) } else if model.hoveredFile?.tile.id == tile.id { model.hoveredFile = nil }
        }
        .draggable(DragItem.tile(kind: kind.rawValue, topic: topic.id, id: tile.id)) {
            TileView(tile: tile, size: size)
        }
        .dropDestination(for: BoardDrop.self) { drops, _ in
            model.drop(drops, kind: kind, in: topic.id, section: section.title, onto: tile.id)
        } isTargeted: { setTarget("tile/\(tile.id)", $0) }
        .contextMenu { tileMenu(tile, isMissing: isMissing) }
        .popover(isPresented: editingBinding(tile.id), arrowEdge: .bottom) {
            TileEditor(draft: tile, kind: kind, topicID: topic.id)
        }
    }

    @ViewBuilder
    private func tileMenu(_ tile: Tile, isMissing: Bool) -> some View {
        if isMissing {
            if case .linkedFile = tile.target {
                Button("Locate…") { model.locateFile(tile, in: topic.id) }
            }
            Button("Edit…") { model.editingTileID = tile.id }
            Divider()
            Button("Remove", role: .destructive) { model.deleteTile(tile.id, kind: kind, in: topic.id) }
        } else {
            Button("Open") { model.open(tile, in: topic.id) }
            if let url = tile.webURL {
                Button("Edit…") { model.editingTileID = tile.id }
                Button("Copy URL") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(url.absoluteString, forType: .string)
                }
            } else if let url = model.fileURL(for: tile, in: topic.id) {
                Button("Quick Look") { model.quickLook(tile, in: topic.id) }
                Button("Edit…") { model.editingTileID = tile.id }
                Button("Rename…") { model.ask(.renameFile(topic.id, tile.id)) }
                Button("Show in Finder") { model.showInFinder(url) }
                if case .copiedFile = tile.target {
                    Button("Replace with Newer Version…") { model.replaceFile(tile, in: topic.id) }
                }
            }
            Divider()
            Button("Delete", role: .destructive) { model.deleteTile(tile.id, kind: kind, in: topic.id) }
        }
    }

    private func setTarget(_ id: String, _ isTargeted: Bool) {
        if isTargeted { dropTarget = id } else if dropTarget == id { dropTarget = nil }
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
            if kind == .links {
                Button("Add Link", systemImage: "plus") { model.beginAddLink() }
                    .help("Add a link (Command-L)")
                    .popover(isPresented: addingBinding, arrowEdge: .bottom) {
                        AddLinkView(topicID: topic.id)
                    }
            } else {
                Button("Add Files", systemImage: "plus") { model.chooseFiles() }
                    .help("Add files (Shift-Command-A)")
            }
        }
    }

    private var addingBinding: Binding<Bool> {
        Binding(get: { model.isAddingLink }, set: { model.isAddingLink = $0 })
    }

    private var sizeBinding: Binding<TileSize> {
        Binding(get: { board.defaultSize }, set: { model.setDefaultSize($0, for: kind, in: topic.id) })
    }

    private var emptyState: some View {
        ContentUnavailableView(
            kind == .links ? "No Links Yet" : "No Files Yet",
            systemImage: kind == .links ? "pin" : "folder",
            description: Text(kind == .links ? "Click + or drag in a link from your browser." : "Drag files here, or click + to add one.")
        )
    }
}

/// The Add Link popover: a URL field, filled in from a copied URL. Return adds it.
struct AddLinkView: View {
    @Environment(AppModel.self) private var model
    let topicID: Topic.ID
    @FocusState private var isFocused: Bool

    var body: some View {
        @Bindable var model = model
        VStack(alignment: .trailing, spacing: Space.md) {
            TextField("URL", text: $model.addLinkDraft, prompt: Text("https://example.com"))
                .textFieldStyle(.roundedBorder)
                .focused($isFocused)
                .onSubmit(add)
            HStack(spacing: Space.sm) {
                Button("Cancel") { model.isAddingLink = false }
                    .keyboardShortcut(.cancelAction)
                Button("Add Link", action: add)
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
                    .disabled(AppModel.linkURL(from: model.addLinkDraft) == nil)
            }
        }
        .padding(Space.lg)
        .frame(width: 360)
        .onAppear { if !AppModel.isTestRun { isFocused = true } }
    }

    private func add() {
        model.addLink(model.addLinkDraft, in: topicID)
    }
}
