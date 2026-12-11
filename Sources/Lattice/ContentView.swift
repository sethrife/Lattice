import SwiftUI
import LatticeKit

struct ContentView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        NavigationSplitView {
            SidebarView()
                .navigationSplitViewColumnWidth(min: 200, ideal: 240, max: 360)
        } detail: {
            DetailView()
        }
        .task {
            SelfTest.runIfRequested(model: model)
            Snapshot.runIfRequested(model: model, openSettings: openSettings)
        }
    }
}

/// The right-hand pane: whatever the sidebar selected.
struct DetailView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        switch model.selection {
        case .links(let id)?:
            Text("Links for \(id)")
        case .files(let id)?:
            Text("Files for \(id)")
        case .note(let topicID, let noteID)?:
            Text("Note \(noteID) in \(topicID)")
        case .recentlyDeleted?:
            Text("Recently Deleted")
        case nil:
            ContentUnavailableView("Choose a Topic", systemImage: "sidebar.left",
                                   description: Text("Open a topic in the sidebar to see its links, files, and notes."))
        }
    }
}
