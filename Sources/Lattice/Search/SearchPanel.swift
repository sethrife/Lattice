import SwiftUI
import LatticeKit

/// Floating ⌘K panel. Return opens the result; ⌘Return opens a link or file directly; Escape closes.
struct SearchPanel: View {
    @Environment(AppModel.self) private var model
    @FocusState private var isFocused: Bool
    @State private var selectedIndex = 0

    private var hits: [SearchHit] { QuickSearch.search(model.searchQuery, in: model.topics) }

    var body: some View {
        @Bindable var model = model
        ZStack(alignment: .top) {
            Rectangle()
                .fill(.black.opacity(0.12))
                .ignoresSafeArea()
                .onTapGesture { model.closeSearch() }
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: Space.md) {
                    Image(systemName: "magnifyingglass")
                        .font(.title3)
                        .foregroundStyle(.secondary)
                    TextField("Search notes, links, and files", text: $model.searchQuery)
                        .textFieldStyle(.plain)
                        .font(.title3)
                        .focused($isFocused)
                        .onSubmit { openSelected(directly: false) }
                        .onKeyPress(.downArrow) {
                            selectedIndex = min(selectedIndex + 1, max(hits.count - 1, 0))
                            return .handled
                        }
                        .onKeyPress(.upArrow) {
                            selectedIndex = max(selectedIndex - 1, 0)
                            return .handled
                        }
                        .onKeyPress(.escape) {
                            model.closeSearch()
                            return .handled
                        }
                        .onKeyPress(.return, phases: .down) { press in
                            guard press.modifiers.contains(.command) else { return .ignored }
                            openSelected(directly: true)
                            return .handled
                        }
                }
                .padding(Space.lg)
                if !hits.isEmpty {
                    Divider()
                    results
                } else if !model.searchQuery.trimmingCharacters(in: .whitespaces).isEmpty {
                    Divider()
                    Text("No matches")
                        .foregroundStyle(.secondary)
                        .padding(Space.lg)
                }
            }
            .frame(width: 560)
            .glassEffect(.regular, in: .rect(cornerRadius: 16))
            .padding(.top, 72)
        }
        .onAppear {
            isFocused = true
            selectedIndex = 0
        }
        .onChange(of: model.searchQuery) { selectedIndex = 0 }
    }

    private var results: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(SearchHit.Kind.allCases, id: \.self) { kind in
                    let group = Array(hits.enumerated()).filter { $0.element.kind == kind }
                    if !group.isEmpty {
                        Text(kind.groupTitle)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, Space.lg)
                            .padding(.top, Space.sm)
                            .padding(.bottom, Space.xs)
                        ForEach(group, id: \.element.id) { pair in
                            row(pair.element, isSelected: pair.offset == selectedIndex)
                        }
                    }
                }
            }
            .padding(.bottom, Space.sm)
        }
        .frame(maxHeight: 360)
    }

    private func row(_ hit: SearchHit, isSelected: Bool) -> some View {
        HStack(spacing: Space.md) {
            Image(systemName: hit.kind.symbol)
                .foregroundStyle(.secondary)
                .frame(width: 20)
            VStack(alignment: .leading, spacing: 2) {
                Text(hit.title).lineLimit(1)
                Text(hit.detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: Space.md)
            Text(hit.topicID)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, Space.md)
        .padding(.vertical, Space.sm)
        .background(isSelected ? Palette.accent.opacity(0.18) : Color.clear,
                    in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .padding(.horizontal, Space.sm)
        .contentShape(Rectangle())
        .onTapGesture { model.open(hit) }
    }

    private func openSelected(directly: Bool) {
        guard hits.indices.contains(selectedIndex) else { return }
        let hit = hits[selectedIndex]
        if directly, hit.kind != .note { model.openDirectly(hit) } else { model.open(hit) }
    }
}

extension SearchHit.Kind {
    var groupTitle: String {
        switch self {
        case .note: "Notes"
        case .link: "Links"
        case .file: "Files"
        }
    }

    var symbol: String {
        switch self {
        case .note: "doc.text"
        case .link: "link"
        case .file: "doc"
        }
    }
}
