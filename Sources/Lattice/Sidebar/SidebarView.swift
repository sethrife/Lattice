import SwiftUI
import LatticeKit

/// Topics as an expandable tree: each opens to Links, Files, then its notes.
/// Drag a topic onto another to reorder; drag a note onto a note or a topic to move it.
struct SidebarView: View {
    @Environment(AppModel.self) private var model
    @State private var dropTarget: String?

    var body: some View {
        @Bindable var model = model
        List(selection: $model.sidebarSelection) {
            Section("Topics") {
                ForEach(model.topics) { topic in
                    DisclosureGroup(isExpanded: expansion(topic.id)) {
                        Label("Links", systemImage: "pin")
                            .tag(SidebarSelection.links(topic.id))
                        Label("Files", systemImage: "folder")
                            .tag(SidebarSelection.files(topic.id))
                        ForEach(topic.notes) { note in noteRow(note, in: topic) }
                    } label: {
                        topicRow(topic)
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
        .onDeleteCommand { model.deleteSelection() }
        .contextMenu {
            Button("New Topic…") { model.ask(.newTopic) }
        }
        .toolbar {
            ToolbarItem {
                Button("Search", systemImage: "magnifyingglass") { model.isSearchPresented = true }
                    .help("Search everything (Command-K)")
            }
        }
    }

    private func topicRow(_ topic: Topic) -> some View {
        Label(topic.name, systemImage: "square.stack")
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .onTapGesture { model.toggle(topic.id) }
            .dropHighlight(dropTarget == "topic/\(topic.id)")
            .draggable(DragItem.topic(topic.id)) { Label(topic.name, systemImage: "square.stack") }
            .dropDestination(for: DragItem.self) { items, _ in
                model.drop(items, onTopic: topic.id)
            } isTargeted: { setTarget("topic/\(topic.id)", $0) }
            .contextMenu {
                Button("New Note…") { model.ask(.newNote(topic.id)) }
                Button("Rename Topic…") { model.ask(.renameTopic(topic.id)) }
                if let url = model.topicURL(topic.id) {
                    Button("Show in Finder") { model.showInFinder(url) }
                }
                Divider()
                Button("Move Topic to Trash…", role: .destructive) { model.topicToTrash = topic.id }
            }
    }

    private func noteRow(_ note: Note, in topic: Topic) -> some View {
        Label(note.title, systemImage: "doc.text")
            .frame(maxWidth: .infinity, alignment: .leading)
            .dropHighlight(dropTarget == "note/\(topic.id)/\(note.id)")
            .tag(SidebarSelection.note(topic.id, note.id))
            .draggable(DragItem.note(topic: topic.id, note: note.id)) { Label(note.title, systemImage: "doc.text") }
            .dropDestination(for: DragItem.self) { items, _ in
                model.drop(items, onNote: note.id, in: topic.id)
            } isTargeted: { setTarget("note/\(topic.id)/\(note.id)", $0) }
            .contextMenu {
                Button("Rename Note…") { model.ask(.renameNote(topic.id, note.id)) }
                if let url = model.noteURL(note.id, in: topic.id) {
                    Button("Show in Finder") { model.showInFinder(url) }
                }
                Divider()
                Button("Move to Trash", role: .destructive) { model.trashNote(note.id, in: topic.id) }
            }
    }

    private func setTarget(_ id: String, _ isTargeted: Bool) {
        if isTargeted { dropTarget = id } else if dropTarget == id { dropTarget = nil }
    }

    private func expansion(_ id: Topic.ID) -> Binding<Bool> {
        Binding(get: { model.isExpanded(id) }, set: { model.setExpanded(id, $0) })
    }
}
