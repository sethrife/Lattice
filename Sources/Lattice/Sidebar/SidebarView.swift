import SwiftUI
import LatticeKit

/// Topics as an expandable tree: each opens to Links, Files, then its notes.
/// Drag a topic onto another to reorder; drag a note onto a note or a topic to move it.
/// At the bottom: New Topic, always there, and New Note and Add Link while a topic is selected.
struct SidebarView: View {
    @Environment(AppModel.self) private var model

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
                        ForEach(topic.notes) { note in
                            NoteRow(topicID: topic.id, noteID: note.id, title: note.title)
                                .tag(SidebarSelection.note(topic.id, note.id))
                        }
                    } label: {
                        TopicRow(topicID: topic.id)
                    }
                }
            }
            Section {
                Label("Recently Deleted", systemImage: "trash")
                    .badge(model.recentlyDeleted.count)
                    .tag(SidebarSelection.recentlyDeleted)
            }
        }
        .id(model.store?.vault.root) // a new vault gets a new list: no rows left over from the last one
        .listStyle(.sidebar)
        .safeAreaInset(edge: .bottom, spacing: 0) { addButtons }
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

    /// New Topic, always there; New Note and Add Link beside it while a topic is selected.
    private var addButtons: some View {
        HStack(spacing: Space.md) {
            Button("New Topic", systemImage: "rectangle.stack.badge.plus") { model.ask(.newTopic) }
                .disabled(model.store == nil)
                .help("New Topic (Shift-Command-N)")
            if let id = model.currentTopicID {
                Button("New Note", systemImage: "doc.badge.plus") { model.ask(.newNote(id)) }
                    .help("New Note in “\(id)” (Command-N)")
                Button("Add Link", systemImage: "link.badge.plus") { model.beginAddLink() }
                    .help("Add Link to “\(id)” (Command-L)")
            }
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.borderless)
        .imageScale(.large)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, Space.lg)
        .padding(.vertical, Space.md)
    }

    private func expansion(_ id: Topic.ID) -> Binding<Bool> {
        Binding(get: { model.isExpanded(id) }, set: { model.setExpanded(id, $0) })
    }
}

/// A topic's row: click to expand, drag to reorder, drop a note to move it here.
/// Its own view, so a 2,000-note sidebar only redraws rows that changed.
private struct TopicRow: View {
    @Environment(AppModel.self) private var model
    let topicID: Topic.ID
    @State private var isTargeted = false

    var body: some View {
        Label(topicID, systemImage: "square.stack")
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .onTapGesture { model.toggle(topicID) }
            .dropHighlight(isTargeted)
            .draggable(DragItem.topic(topicID)) { Label(topicID, systemImage: "square.stack") }
            .dropDestination(for: DragItem.self) { items, _ in
                model.drop(items, onTopic: topicID)
            } isTargeted: { isTargeted = $0 }
            .contextMenu {
                Button("New Note…") { model.ask(.newNote(topicID)) }
                Button("Rename Topic…") { model.ask(.renameTopic(topicID)) }
                Button("Show in Finder") { if let url = model.topicURL(topicID) { model.showInFinder(url) } }
                Divider()
                Button("Move Topic to Trash…", role: .destructive) { model.topicToTrash = topicID }
            }
    }
}

/// A note's row: drag onto a note or a topic to move it.
private struct NoteRow: View {
    @Environment(AppModel.self) private var model
    let topicID: Topic.ID
    let noteID: Note.ID
    let title: String
    @State private var isTargeted = false

    var body: some View {
        Label(title, systemImage: "doc.text")
            .frame(maxWidth: .infinity, alignment: .leading)
            .dropHighlight(isTargeted)
            .draggable(DragItem.note(topic: topicID, note: noteID)) { Label(title, systemImage: "doc.text") }
            .dropDestination(for: DragItem.self) { items, _ in
                model.drop(items, onNote: noteID, in: topicID)
            } isTargeted: { isTargeted = $0 }
            .contextMenu {
                Button("Rename Note…") { model.ask(.renameNote(topicID, noteID)) }
                Button("Show in Finder") { if let url = model.noteURL(noteID, in: topicID) { model.showInFinder(url) } }
                Divider()
                Button("Move to Trash", role: .destructive) { model.trashNote(noteID, in: topicID) }
            }
    }
}
