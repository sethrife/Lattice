import AppKit
import SwiftUI

/// First launch: explains the vault and asks for a folder. When the remembered
/// vault can't be found, asks to locate it instead. Lattice never makes a vault silently.
struct WelcomeView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(spacing: Space.xl) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 96, height: 96)
            Text(model.missingVaultPath == nil ? "Welcome to Lattice" : "Can’t Find Your Vault")
                .font(.largeTitle.bold())
            Text(message)
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
                .frame(maxWidth: 440)
            Button(model.missingVaultPath == nil ? "Choose Vault Folder…" : "Locate Vault…") { model.chooseVault() }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
        }
        .padding(Space.section)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .gridArea("welcome")
    }

    private var message: String {
        if let path = model.missingVaultPath {
            "Lattice can’t find \(path). It may have been moved, renamed, or deleted. Locate it, or choose another folder."
        } else {
            "Lattice keeps your notes, links, and files as plain files in a folder you choose. Pick an existing folder, like an Obsidian vault, or start a new one."
        }
    }
}
