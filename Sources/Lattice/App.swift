import AppKit
import SwiftUI

// Lattice
//   Lattice                       the app (M1: sample data in memory)
//   APP_SNAPSHOT=<dir> Lattice    save a PNG of every prototype screen and Settings tab in light and dark, then quit
//   Lattice --selftest            run the self-test and quit with 0 or 1 (tools/selftest.sh)
//   APP_ACCENT=<id> Lattice       run with another accent from Theme.all (UI/Theme.swift)
//   APP_GRID=1 Lattice            draw the grid and the layout probes over the window

@main
struct LatticeApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @State private var model = AppModel(topics: SampleVault.topics)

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
                Button("New Note") {}
                    .keyboardShortcut("n")
                    .disabled(true)
                Button("New Topic") {}
                    .keyboardShortcut("n", modifiers: [.command, .shift])
                    .disabled(true)
            }
            CommandGroup(after: .textEditing) {
                Button("Search Everything…") { model.isSearchPresented = true }
                    .keyboardShortcut("k")
            }
            CommandGroup(after: .pasteboard) {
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

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    /// The self-test's result becomes the exit code, after a normal quit.
    func applicationWillTerminate(_ notification: Notification) {
        if SelfTest.requested { exit(SelfTest.exitCode) }
    }
}
