import SwiftUI
import LatticeKit

struct ContentView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openSettings) private var openSettings
    @Environment(\.undoManager) private var undoManager

    var body: some View {
        Group {
            if model.showsWelcome || model.store == nil { WelcomeView().banner() } else { main }
        }
        .modifier(Prompts())
        .onAppear { model.undoManager = undoManager }
        .task {
            SelfTest.runIfRequested(model: model)
            Perf.runIfRequested(model: model)
            Snapshot.runIfRequested(model: model, openSettings: openSettings)
        }
    }

    private var main: some View {
        NavigationSplitView {
            SidebarView()
                .navigationSplitViewColumnWidth(min: 200, ideal: 240, max: 360)
        } detail: {
            DetailView().banner()
        }
        .overlay { if model.isSearchPresented { SearchPanel() } }
    }
}

/// The right-hand pane: whatever the sidebar selected.
struct DetailView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        switch model.selection {
        case .links(let id)?:
            board(id, .links)
        case .files(let id)?:
            board(id, .files)
        case .note(let topicID, let noteID)?:
            if let topic = model.topic(topicID), let note = topic.notes.first(where: { $0.id == noteID }) {
                NoteEditorView(controller: model.editor)
                    .navigationTitle(note.title)
                    .navigationSubtitle(topic.name)
            } else {
                missing
            }
        case .recentlyDeleted?:
            RecentlyDeletedView()
        case nil where model.sidebarSelection.count > 1:
            let notes = model.sidebarSelection.filter { if case .note = $0 { true } else { false } }.count
            ContentUnavailableView(notes == model.sidebarSelection.count ? "\(notes) Notes Selected" : "\(model.sidebarSelection.count) Items Selected",
                                   systemImage: "doc.on.doc",
                                   description: Text(notes > 0 ? "Press Delete to move them to the Trash." : "Choose one item to see it."))
        case nil where model.topics.isEmpty:
            ContentUnavailableView {
                Label("No Topics Yet", systemImage: "square.stack")
            } description: {
                Text("A topic holds the links, files, and notes for one subject.")
            } actions: {
                Button("New Topic") { model.ask(.newTopic) }
                    .buttonStyle(.borderedProminent)
            }
        case nil:
            ContentUnavailableView("Choose a Topic", systemImage: "sidebar.left",
                                   description: Text("Open a topic in the sidebar to see its links, files, and notes."))
        }
    }

    @ViewBuilder
    private func board(_ id: Topic.ID, _ kind: BoardKind) -> some View {
        if let topic = model.topic(id) {
            TileBoardView(topic: topic, kind: kind)
        } else {
            missing
        }
    }

    private var missing: some View {
        ContentUnavailableView("Not Found", systemImage: "questionmark.folder")
    }
}
