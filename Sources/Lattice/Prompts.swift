import SwiftUI
import LatticeKit

/// The window's alerts: naming a new or renamed item, confirming a topic's
/// trip to the Trash, and errors.
struct Prompts: ViewModifier {
    @Environment(AppModel.self) private var model

    func body(content: Content) -> some View {
        @Bindable var model = model
        content
            .alert(model.namePrompt?.title ?? "", isPresented: isPresent(\.namePrompt), presenting: model.namePrompt) { prompt in
                TextField("Name", text: $model.nameDraft)
                Button(prompt.actionTitle) { model.submit(prompt) }
                    .keyboardShortcut(.defaultAction)
                Button("Cancel", role: .cancel) { model.namePrompt = nil }
            }
            .alert("Move “\(model.topicToTrash ?? "")” to the Trash?", isPresented: isPresent(\.topicToTrash), presenting: model.topicToTrash) { id in
                Button("Move to Trash", role: .destructive) { model.trashTopic(id) }
                Button("Cancel", role: .cancel) { model.topicToTrash = nil }
            } message: { _ in
                Text("The topic’s folder and everything in it go to the Trash.")
            }
            .alert("“\(model.missingWikiLink ?? "")” doesn’t exist yet", isPresented: isPresent(\.missingWikiLink), presenting: model.missingWikiLink) { _ in
                Button("Create Note") { model.createNoteForWikiLink() }
                    .keyboardShortcut(.defaultAction)
                Button("Cancel", role: .cancel) { model.missingWikiLink = nil }
            } message: { _ in
                Text("Create it in “\(model.currentTopicID ?? "")”?")
            }
            .alert(model.largeFilesPrompt?.title ?? "", isPresented: isPresent(\.largeFilesPrompt), presenting: model.largeFilesPrompt) { prompt in
                Button("Copy into Vault") { model.resolveLargeFiles(prompt, mode: .copy) }
                    .keyboardShortcut(.defaultAction)
                Button(prompt.large.count == 1 ? "Link to Original" : "Link to Originals") { model.resolveLargeFiles(prompt, mode: .link) }
                Button("Cancel", role: .cancel) { model.resolveLargeFiles(prompt, mode: nil) }
            } message: { prompt in
                Text(prompt.large.count == 1
                     ? "Copy it into the vault, or link to the original where it is? A link stops working if the original is deleted."
                     : "Copy them into the vault, or link to the originals where they are? A link stops working if the original is deleted.")
            }
            .alert("Can’t find “\(model.missingTile?.tile.displayTitle ?? "")”", isPresented: isPresent(\.missingTile), presenting: model.missingTile) { missing in
                if case .linkedFile = missing.tile.target {
                    Button("Locate…") { model.locateFile(missing.tile, in: missing.topic) }
                        .keyboardShortcut(.defaultAction)
                }
                Button("Remove", role: .destructive) {
                    model.missingTile = nil
                    model.deleteTile(missing.tile.id, kind: .files, in: missing.topic)
                }
                Button("Cancel", role: .cancel) { model.missingTile = nil }
            } message: { missing in
                Text("“\(missing.tile.target.fileName ?? "")” was moved or deleted.")
            }
            .alert(model.pendingDeletion?.title ?? "", isPresented: isPresent(\.pendingDeletion), presenting: model.pendingDeletion) { pending in
                Button("Delete", role: .destructive) { model.delete(pending.targets) }
                Button("Cancel", role: .cancel) { model.pendingDeletion = nil }
            } message: { pending in
                Text(pending.message)
            }
            .confirmationDialog("Restore to which topic?", isPresented: isPresent(\.restoreChoice), presenting: model.restoreChoice) { choice in
                ForEach(model.topics) { topic in
                    Button(topic.name) { model.restore(choice.ids, to: topic.id) }
                }
                Button("Cancel", role: .cancel) { model.restoreChoice = nil }
            } message: { choice in
                Text("The topic “\(choice.topicName)” no longer exists.")
            }
            .alert(model.alert?.title ?? "", isPresented: isPresent(\.alert), presenting: model.alert) { _ in
                Button("OK") { model.alert = nil }
            } message: { alert in
                Text(alert.message)
            }
    }

    private func isPresent<T>(_ keyPath: ReferenceWritableKeyPath<AppModel, T?>) -> Binding<Bool> {
        Binding(get: { model[keyPath: keyPath] != nil }, set: { if !$0 { model[keyPath: keyPath] = nil } })
    }
}
