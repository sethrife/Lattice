import AppKit
import IOKit.pwr_mgt
import SwiftUI
import LatticeKit

/// Every screen the look-and-feel review covers. Snapshot mode walks through each.
enum PrototypeScreen: String, CaseIterable {
    case welcome
    case vaultMissing = "vault-missing"
    case links
    case linksSmall = "links-small"
    case linksLarge = "links-large"
    case files
    case note
    case noteEditing = "note-editing"
    case search
    case editor
    case addLink = "add-link"
    case recentlyDeleted = "recently-deleted"
    case tilesSelected = "tiles-selected"
    case banner
    case notesSelected = "notes-selected"
    case empty
    case sectionDrop = "section-drop"
    case emptyVault = "empty-vault"

    /// Puts the model into this screen's state, starting from a fresh copy of the sample vault
    /// with the Lattice topic open.
    func apply(to model: AppModel) {
        Snapshot.dropSection = nil
        model.openSampleVault()
        model.setExpanded("Ideas", false)
        model.setExpanded("Lattice", true)
        model.selection = .links("Lattice")
        switch self {
        case .welcome:
            model.showsWelcome = true
        case .vaultMissing:
            model.closeVault(missing: "~/Documents/Work Notes")
        case .links:
            break
        case .linksSmall:
            model.setDefaultSize(.small, for: .links, in: "Lattice")
        case .linksLarge:
            model.setDefaultSize(.large, for: .links, in: "Lattice")
        case .files:
            model.selection = .files("Lattice")
        case .note, .noteEditing:
            model.selection = .note("Lattice", "deploy-steps.md")
        case .search:
            model.isSearchPresented = true
            model.searchQuery = "deploy"
        case .editor:
            model.editingTileID = model.tileID(titled: "Prod", kind: .links, in: "Lattice")
        case .addLink:
            model.addLinkDraft = "https://status.lattice.example"
            model.isAddingLink = true
        case .recentlyDeleted:
            for title in ["Dev", "Spec"] {
                if let id = model.tileID(titled: title, kind: .links, in: "Lattice") {
                    model.deleteTile(id, kind: .links, in: "Lattice")
                }
            }
            model.selection = .recentlyDeleted
        case .tilesSelected:
            let order = model.topic("Lattice")?.links.allTiles.map(\.id) ?? []
            for title in ["Dev", "Prod"] {
                if let tile = model.topic("Lattice")?.links.allTiles.first(where: { $0.title == title }) {
                    model.clickTile(tile, kind: .links, in: "Lattice", order: order, modifiers: .command)
                }
            }
        case .banner:
            model.banner = Banner(title: "Couldn’t save “deploy-steps”",
                                  message: "You don’t have permission to save the file “deploy-steps.md” in the folder “Lattice”. Your text is kept, and Lattice tries again when you type or click Retry.",
                                  retry: {})
        case .notesSelected:
            model.sidebarSelection = [.note("Lattice", "architecture.md"), .note("Lattice", "deploy-steps.md")]
        case .empty:
            model.setExpanded("Ideas", true)
            model.selection = .links("Ideas")
        case .sectionDrop:
            // An empty section, and Environments as if a link were dragged over it.
            try? model.store?.addSection("Reading", kind: .links, in: "Lattice")
            Snapshot.dropSection = "Environments"
        case .emptyVault:
            let folder = FileManager.default.temporaryDirectory.appending(path: "Lattice-empty-\(UUID().uuidString)")
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            _ = model.openVault(folder, remember: false)
        }
    }
}

/// Screenshot mode for agents and the look-and-feel review.
///   APP_SNAPSHOT=/tmp/Lattice-shots ~/Applications/Lattice.app/Contents/MacOS/Lattice   (tools/snap.sh)
/// writes <screen>-light.png and <screen>-dark.png for every PrototypeScreen, the
/// tile editor popover as editor-popover-<mode>.png, and settings-<tab>-<mode>.png, then quits.
/// APP_SNAPSHOT_PAGES=links,files limits the screens. Add "settings" to include Settings.
enum Snapshot {
    /// The section drawn as if something were dragged over it (the section-drop screen).
    static var dropSection: String?

    static var isRequested: Bool {
        !(ProcessInfo.processInfo.environment["APP_SNAPSHOT"] ?? "").isEmpty
    }

    static func runIfRequested(model: AppModel, openSettings: OpenSettingsAction) {
        let env = ProcessInfo.processInfo.environment
        guard let dir = env["APP_SNAPSHOT"], !dir.isEmpty else { return }
        let only = env["APP_SNAPSHOT_PAGES"].map { Set($0.split(separator: ",").map(String.init)) }
        Task {
            // A sleeping display gives screencapture nothing. Declaring user
            // activity wakes it; the assertion keeps it on until the run quits.
            var activity: IOPMAssertionID = 0
            IOPMAssertionDeclareUserActivity("Snapshots" as CFString, kIOPMUserActiveLocal, &activity)
            var awake: IOPMAssertionID = 0
            IOPMAssertionCreateWithName(kIOPMAssertionTypePreventUserIdleDisplaySleep as CFString,
                                        IOPMAssertionLevel(kIOPMAssertionLevelOn), "Snapshots" as CFString, &awake)
            try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
            try? await Task.sleep(for: .seconds(1.5))
            for mode in ["light", "dark"] {
                NSApp.appearance = NSAppearance(named: mode == "light" ? .aqua : .darkAqua)
                for screen in PrototypeScreen.allCases where only?.contains(screen.rawValue) ?? true {
                    screen.apply(to: model)
                    try? await Task.sleep(for: .seconds(0.8))
                    if screen == .files { try? await Task.sleep(for: .seconds(1)) } // Quick Look thumbnails
                    if screen == .note || screen == .noteEditing {
                        for _ in 0..<50 where !model.editor.isReady { try? await Task.sleep(for: .milliseconds(100)) }
                        try? await Task.sleep(for: .seconds(0.6))
                        if screen == .noteEditing {
                            model.editor.focus(line: 3)
                            try? await Task.sleep(for: .seconds(0.5))
                        }
                    }
                    capture(to: "\(dir)/\(screen.rawValue)-\(mode).png")
                    if screen == .editor || screen == .addLink {
                        let popover = NSApp.windows.first { $0.isVisible && String(describing: type(of: $0)).contains("Popover") }
                        if let popover { capture(to: "\(dir)/\(screen.rawValue)-popover-\(mode).png", window: popover) }
                    }
                }
            }
            PrototypeScreen.links.apply(to: model)
            if only == nil || only?.contains("settings") == true {
                let main = NSApp.windows.first { $0.canBecomeMain && !$0.isSheet }
                openSettings()
                try? await Task.sleep(for: .seconds(1))
                for mode in ["light", "dark"] {
                    NSApp.appearance = NSAppearance(named: mode == "light" ? .aqua : .darkAqua)
                    for tab in SettingsTab.allCases {
                        model.settingsTab = tab
                        try? await Task.sleep(for: .seconds(0.8))
                        let settings = NSApp.windows.first { $0.isVisible && $0 !== main && !$0.isSheet }
                        capture(to: "\(dir)/settings-\(tab.rawValue)-\(mode).png", window: settings)
                    }
                }
            }
            model.removeSampleCopy()
            print("SNAPSHOT done \(dir)")
            // An open sheet refuses terminate, and the run would wait forever.
            for window in NSApp.windows { if let sheet = window.attachedSheet { window.endSheet(sheet) } }
            NSApp.terminate(nil)
        }
    }

    /// Captures the real window with screencapture, so glass, sidebars, and
    /// materials look exactly as on screen. That needs Screen Recording
    /// permission for the app that started this one (your terminal, or Claude).
    /// Without it, falls back to drawing the view hierarchy, which leaves
    /// sidebars and glass blank.
    private static func capture(to path: String, window: NSWindow? = nil) {
        if NSApp.isHidden { NSApp.unhideWithoutActivation() }
        guard let window = window ?? NSApp.windows.first(where: { $0.canBecomeMain && !$0.isSheet }) else {
            print("SNAPSHOT no window")
            return
        }
        NSApp.activate()
        if window.canBecomeKey { window.makeKeyAndOrderFront(nil) }
        let size = window.contentView?.bounds.size ?? .zero
        GridProbes.shared.write(to: path.replacingOccurrences(of: ".png", with: "-layout.json"), window: size)
        try? FileManager.default.removeItem(atPath: path)
        for _ in 1...3 {
            let shot = Process()
            shot.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
            shot.arguments = ["-x", "-o", "-l", String(window.windowNumber), path]
            try? shot.run()
            shot.waitUntilExit()
            if FileManager.default.fileExists(atPath: path) {
                print("SNAPSHOT \(path)")
                return
            }
            Thread.sleep(forTimeInterval: 0.5)
        }
        guard let view = window.contentView?.superview ?? window.contentView,
              let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
        view.cacheDisplay(in: view.bounds, to: rep)
        if let data = rep.representation(using: .png, properties: [:]) {
            try? data.write(to: URL(fileURLWithPath: path))
            print("SNAPSHOT \(path) (fallback: no Screen Recording permission, sidebars and glass are blank)")
        }
    }
}
