import SwiftUI
import LatticeKit

/// Edits one tile in a popover. Every change is applied as you make it.
struct TileEditor: View {
    @Environment(AppModel.self) private var model
    @State var draft: Tile
    let kind: BoardKind
    let topicID: Topic.ID

    enum IconKind: String, CaseIterable, Identifiable {
        case automatic, emoji, symbol
        var id: String { rawValue }
        var title: String { rawValue.capitalized }
    }

    var body: some View {
        Form {
            TextField("Title", text: $draft.title)
            LabeledContent(draft.target.isFile ? "File" : "URL") {
                Text(location)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .textSelection(.enabled)
            }
            TextField("Description", text: descBinding, prompt: Text("Optional"))
            Picker("Size", selection: $draft.size) {
                Text("Topic default").tag(TileSize?.none)
                ForEach(TileSize.allCases, id: \.self) { size in
                    Text(size.rawValue.capitalized).tag(TileSize?.some(size))
                }
            }
            LabeledContent("Color") { ColorSwatches(selection: $draft.color) }
            Picker("Icon", selection: iconKindBinding) {
                ForEach(IconKind.allCases) { Text($0.title).tag($0) }
            }
            if iconKind == .emoji {
                TextField("Emoji", text: iconValueBinding, prompt: Text("📘"))
            } else if iconKind == .symbol {
                TextField("Symbol name", text: iconValueBinding, prompt: Text("doc.text"))
            }
        }
        .formStyle(.grouped)
        .frame(width: 360)
        .fitsContent()
        .noInitialFocus()
        .onChange(of: draft) { _, newValue in
            model.updateTile(newValue, kind: kind, in: topicID)
        }
    }

    private var location: String {
        switch draft.target {
        case .web(let url): url.absoluteString
        case .copiedFile(let path): path
        case .linkedFile(let url): url.path
        }
    }

    private var descBinding: Binding<String> {
        Binding(get: { draft.desc ?? "" }, set: { draft.desc = $0.isEmpty ? nil : $0 })
    }

    private var iconKind: IconKind {
        switch draft.icon {
        case .emoji: .emoji
        case .symbol: .symbol
        case .auto, .file: .automatic
        }
    }

    private var iconKindBinding: Binding<IconKind> {
        Binding(get: { iconKind }, set: { newKind in
            switch newKind {
            case .automatic: draft.icon = .auto
            case .emoji: draft.icon = .emoji("⭐️")
            case .symbol: draft.icon = .symbol("star")
            }
        })
    }

    private var iconValueBinding: Binding<String> {
        Binding(get: {
            switch draft.icon {
            case .emoji(let value), .symbol(let value): value
            case .auto, .file: ""
            }
        }, set: { value in
            guard !value.isEmpty else { return }
            switch draft.icon {
            case .emoji: draft.icon = .emoji(value)
            case .symbol: draft.icon = .symbol(value)
            case .auto, .file: break
            }
        })
    }
}

/// "No color" plus the eleven named colors.
struct ColorSwatches: View {
    @Binding var selection: TileColor?

    var body: some View {
        HStack(spacing: Space.xs) {
            swatch(nil)
            ForEach(NamedTileColor.allCases, id: \.self) { swatch(.named($0)) }
        }
    }

    private func swatch(_ color: TileColor?) -> some View {
        let name = color.map { $0.serialized.capitalized } ?? "No color"
        return Button { selection = color } label: {
            Circle()
                .fill(color?.color ?? Color.clear)
                .overlay {
                    if color == nil {
                        Image(systemName: "circle.slash").foregroundStyle(.secondary)
                    }
                }
                .frame(width: 16, height: 16)
                .padding(2)
                .overlay(Circle().strokeBorder(selection == color ? Palette.accent : .clear, lineWidth: 2))
        }
        .buttonStyle(.plain)
        .help(name)
        .accessibilityLabel(name)
        .accessibilityAddTraits(selection == color ? .isSelected : [])
    }
}
