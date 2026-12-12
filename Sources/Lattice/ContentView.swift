import SwiftUI
import LatticeKit

struct ContentView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        Group {
            if model.showsWelcome || model.store == nil { WelcomeView() } else { main }
        }
        .modifier(Prompts())
        .task {
            SelfTest.runIfRequested(model: model)
            Snapshot.runIfRequested(model: model, openSettings: openSettings)
        }
    }

    private var main: some View {
        NavigationSplitView {
            SidebarView()
                .navigationSplitViewColumnWidth(min: 200, ideal: 240, max: 360)
        } detail: {
            DetailView()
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
