import AppKit
import Quartz
import SwiftUI

// Lattice
//   Lattice                       the app, on the vault folder chosen at first launch
//   APP_VAULT=<dir> Lattice       open that folder as the vault, without remembering it
//   APP_SAMPLE_VAULT=<dir>        snapshot and self-test runs work on temp copies of this vault
//   APP_SNAPSHOT=<dir> Lattice    save a PNG of every prototype screen and Settings tab in light and dark, then quit
//   Lattice --selftest            run the self-test and quit with 0 or 1 (tools/selftest.sh)
//   APP_ACCENT=<id> Lattice       run with another accent from Theme.all (UI/Theme.swift)
//   APP_GRID=1 Lattice            draw the grid and the layout probes over the window

@main
struct LatticeApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @State private var model = AppModel()

    var body: some Scene {
        Window("Lattice", id: "main") {
            ContentView()
                .environment(model)
                .themed()
                .overlay { if GridOverlay.enabled { GridOverlay() } }
                .frame(minWidth: 760, minHeight: 480)
        }
        .defaultSize(width: 1100, height: 720)
        .windowToolbarStyle(.unified)
        .commands {
            SidebarCommands()
            ToolbarCommands()
            CommandGroup(replacing: .newItem) {
                Button("New Note…") { if let id = model.currentTopicID { model.ask(.newNote(id)) } }
                    .keyboardShortcut("n")
                    .disabled(model.currentTopicID == nil)
                Button("New Topic…") { model.ask(.newTopic) }
                    .keyboardShortcut("n", modifiers: [.command, .shift])
                    .disabled(model.store == nil)
                Button("New Section…") {
                    if let id = model.currentTopicID, let kind = model.selection?.boardKind { model.ask(.newSection(id, kind)) }
                }
                .keyboardShortcut("n", modifiers: [.command, .option])
                .disabled(model.selection?.boardKind == nil)
                Button("Add Link…") { model.beginAddLink() }
                    .keyboardShortcut("l")
                    .disabled(model.currentTopicID == nil)
                Button("Add Files…") { model.chooseFiles() }
                    .keyboardShortcut("a", modifiers: [.command, .shift])
                    .disabled(model.currentTopicID == nil)
                Button("Quick Look") {
                    if let hovered = model.hoveredFile { model.quickLook(hovered.tile, in: hovered.topic) } else { NSSound.beep() }
                }
                .keyboardShortcut("y")
                Divider()
                Button("Open Vault…") { model.chooseVault() }
                    .keyboardShortcut("o")
            }
            CommandGroup(after: .textEditing) {
                Button("Search Everything…") { model.isSearchPresented = true }
                    .keyboardShortcut("k")
            }
            CommandGroup(after: .pasteboard) {
                Divider()
                Button("Rename Note…") {
                    if let (topic, note) = model.selectedNote { model.ask(.renameNote(topic, note)) }
                }
                .keyboardShortcut("r", modifiers: [.command, .shift])
                .disabled(model.selectedNote == nil)
                Button("Rename Topic…") { if let id = model.currentTopicID { model.ask(.renameTopic(id)) } }
                    .keyboardShortcut("r", modifiers: [.command, .option])
                    .disabled(model.currentTopicID == nil)
                Button("Delete") { model.deleteSelection() }
                    .keyboardShortcut(.delete, modifiers: .command)
                    .disabled(model.deletionTargets.isEmpty)
                Divider()
                Button("Recently Deleted") {
                    model.showsWelcome = false
                    model.selection = .recentlyDeleted
                }
            }
        }

        Settings {
            SettingsView()
                .environment(model)
                .themed()
        }
        .windowResizability(.contentSize)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // Started from a terminal, the process is not a foreground app yet.
        NSApp.setActivationPolicy(.regular)
        NSApp.activate()
    }

    // Quick Look: the panel asks the responder chain, which ends here, for its files.
    // AppKit calls these on the main thread.
    nonisolated override func acceptsPreviewPanelControl(_ panel: QLPreviewPanel!) -> Bool { true }

    nonisolated override func beginPreviewPanelControl(_ panel: QLPreviewPanel!) {
        MainActor.assumeIsolated { panel.dataSource = QuickLookController.shared }
    }

    nonisolated override func endPreviewPanelControl(_ panel: QLPreviewPanel!) {
        MainActor.assumeIsolated { panel.dataSource = nil }
    }

    /// Quitting with text that couldn't be saved asks first.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard !AppModel.isTestRun, let model = AppModel.shared else { return .terminateNow }
        model.editor.flush()
        guard model.editor.hasUnsavedChanges else { return .terminateNow }
        let alert = NSAlert()
        alert.messageText = "Some notes couldn’t be saved"
        alert.informativeText = "Lattice couldn’t save \(model.editor.unsavedTitles.map { "“\($0)”" }.joined(separator: ", ")). If you quit now, the changes are lost."
        alert.addButton(withTitle: "Don’t Quit")
        alert.addButton(withTitle: "Quit Anyway")
        return alert.runModal() == .alertFirstButtonReturn ? .terminateCancel : .terminateNow
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    /// The self-test's result becomes the exit code, after a normal quit.
    func applicationWillTerminate(_ notification: Notification) {
        if SelfTest.requested { exit(SelfTest.exitCode) }
        if Perf.requested { exit(Perf.exitCode) }
    }
}
