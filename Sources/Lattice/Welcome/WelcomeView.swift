import AppKit
import SwiftUI

/// First launch: explains the vault and asks for a folder. In M1 the button just shows the sample data.
struct WelcomeView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(spacing: Space.xl) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 96, height: 96)
            Text("Welcome to Lattice")
                .font(.largeTitle.bold())
            Text("Lattice keeps your notes, links, and files as plain files in a folder you choose. Pick an existing folder, like an Obsidian vault, or start a new one.")
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
                .frame(maxWidth: 440)
            Button("Choose Vault Folder…") { model.showsWelcome = false }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
        }
        .padding(Space.section)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .gridArea("welcome")
    }
}
