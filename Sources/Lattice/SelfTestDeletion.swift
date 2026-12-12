import AppKit
import LatticeKit

/// Self-test for deleting (spec §3.8): selecting several tiles and notes, the
/// confirmation, ⌫, undo and redo through the window's undo manager, Recently Deleted
/// on disk, and search through the model's index.
extension SelfTest {
    static func checkDeletion(_ model: AppModel, root: URL) async {
        func wait(_ ms: Int) async { try? await Task.sleep(for: .milliseconds(ms)) }
        func disk(_ path: String) -> String { (try? String(contentsOf: root.appending(path: path), encoding: .utf8)) ?? "" }
        func exists(_ path: String) -> Bool { FileManager.default.fileExists(atPath: root.appending(path: path).path) }

        model.banner = nil
        model.selection = .links("Lattice")
        await wait(300)
        guard let undo = model.undoManager else {
            check("the window has an undo manager", false)
            return
        }
        undo.removeAllActions()
        let window = NSApp.windows.first { $0.canBecomeMain && $0.isVisible }
        check("Edit › Undo and deletes share the window's undo manager", window?.undoManager === undo)
        let tiles = model.topic("Lattice")?.links.allTiles ?? []
        guard tiles.count >= 3 else {
            check("the Lattice board has three links", false)
            return
        }
        let order = tiles.map(\.id)
        let before = disk("Lattice/_links.md")
        let deletedBefore = model.recentlyDeleted.count

        model.clickTile(tiles[0], kind: .links, in: "Lattice", order: order, modifiers: .command)
        model.clickTile(tiles[2], kind: .links, in: "Lattice", order: order, modifiers: .shift)
        check("⌘-click then Shift-click selects a range of tiles", model.selectedTiles == Set(order.prefix(3)))
        model.deleteSelection()
        check("deleting several tiles asks first, naming the count", model.pendingDeletion?.title == "Delete 3 tiles?")
        if let pending = model.pendingDeletion { model.delete(pending.targets) }
        check("the tiles leave _links.md", tiles.prefix(3).allSatisfy { !disk("Lattice/_links.md").contains("[\($0.title)](") })
        check("they go to Recently Deleted", model.recentlyDeleted.count == deletedBefore + 3)
        check("and into .lattice/deleted-tiles.md", disk(".lattice/deleted-tiles.md").contains("[\(tiles[0].title)]("))
        check("the selection clears", model.selectedTiles.isEmpty)

        undo.undo()
        await wait(100)
        let after = disk("Lattice/_links.md")
        let difference = zip(before.components(separatedBy: "\n"), after.components(separatedBy: "\n")).first { $0 != $1 }
        check("Undo puts the tiles back exactly", after == before,
              difference.map { "was “\($0.0)”, now “\($0.1)”" } ?? "\(before.count) vs \(after.count) characters")
        check("and takes them out of Recently Deleted", model.recentlyDeleted.count == deletedBefore)
        undo.redo()
        await wait(100)
        check("Redo deletes them again", disk("Lattice/_links.md") != before && model.recentlyDeleted.count == deletedBefore + 3)
        undo.undo()
        await wait(100)

        guard let first = try? model.store?.createNote(titled: "Delete me", in: "Team"),
              let second = try? model.store?.createNote(titled: "Delete me too", in: "Team") else {
            check("two notes can be made to delete", false)
            return
        }
        model.sidebarSelection = [.note("Team", first), .note("Team", second)]
        check("two selected notes leave the editor empty", model.selection == nil)
        model.deleteSelection()
        check("deleting two notes asks first", model.pendingDeletion?.title == "Delete 2 notes?")
        if let pending = model.pendingDeletion { model.delete(pending.targets) }
        check("both notes go to the Trash", !exists("Team/\(first)") && !exists("Team/\(second)"))
        undo.undo()
        await wait(100)
        check("Undo brings both back", exists("Team/\(first)") && exists("Team/\(second)"))

        model.selection = .note("Team", first)
        await wait(200)
        model.deleteSelection()
        check("one note goes without asking", model.pendingDeletion == nil && !exists("Team/\(first)"))
        undo.undo()
        await wait(100)

        // ⌫ itself, through AppKit, when the window can take keys.
        model.selection = .links("Lattice")
        await wait(200)
        // The confirmation alerts above take a moment to close and hand keys back.
        let main = NSApp.windows.first { $0.canBecomeMain && $0.isVisible }
        NSApp.activate()
        for _ in 0..<20 where main?.isKeyWindow != true {
            main?.makeKeyAndOrderFront(nil)
            await wait(100)
        }
        if let window = main, window.isKeyWindow,
           let tile = model.topic("Lattice")?.links.allTiles.first {
            window.makeFirstResponder(nil)
            model.clickTile(tile, kind: .links, in: "Lattice", order: [tile.id], modifiers: .command)
            for type in [NSEvent.EventType.keyDown, .keyUp] {
                if let event = NSEvent.keyEvent(with: type, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                                windowNumber: window.windowNumber, context: nil, characters: "\u{7F}",
                                                charactersIgnoringModifiers: "\u{7F}", isARepeat: false, keyCode: 51) {
                    NSApp.sendEvent(event)
                }
            }
            await wait(200)
            check("⌫ deletes a selected tile", model.topic("Lattice")?.links.tile(id: tile.id) == nil)
            undo.undo()
            await wait(100)
            check("and Undo brings it back", model.topic("Lattice")?.links.tile(id: tile.id) != nil)
        } else {
            skip("⌫ deletes a selected tile", "Lattice's window wasn't active (macOS keeps focus with the app you're using)")
        }

        check("search finds a note by a word in its body", model.search("agenda").contains { $0.noteID == "agenda.md" })
        model.banner = nil
    }
}
