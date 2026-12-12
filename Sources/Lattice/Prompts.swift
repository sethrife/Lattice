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
