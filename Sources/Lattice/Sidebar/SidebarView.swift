import SwiftUI
import LatticeKit

/// Topics as an expandable tree: each opens to Links, Files, then its notes.
struct SidebarView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        List(selection: $model.selection) {
            Section("Topics") {
                ForEach(model.topics) { topic in
                    DisclosureGroup(isExpanded: expansion(topic.id)) {
                        Label("Links", systemImage: "pin")
                            .tag(SidebarSelection.links(topic.id))
                        Label("Files", systemImage: "folder")
                            .tag(SidebarSelection.files(topic.id))
                        ForEach(topic.notes) { note in
                            Label(note.title, systemImage: "doc.text")
                                .tag(SidebarSelection.note(topic.id, note.id))
                        }
                    } label: {
                        Label(topic.name, systemImage: "square.stack")
                            .contentShape(Rectangle())
                            .onTapGesture { model.toggle(topic.id) }
                    }
                }
            }
            Section {
                Label("Recently Deleted", systemImage: "trash")
                    .badge(model.recentlyDeleted.count)
                    .tag(SidebarSelection.recentlyDeleted)
            }
        }
        .listStyle(.sidebar)
        .toolbar {
            ToolbarItem {
                Button("Search", systemImage: "magnifyingglass") { model.isSearchPresented = true }
                    .help("Search everything (Command-K)")
            }
        }
    }

    private func expansion(_ id: Topic.ID) -> Binding<Bool> {
        Binding(get: { model.isExpanded(id) }, set: { model.setExpanded(id, $0) })
    }
}
