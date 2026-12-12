import AppKit
import LatticeKit

/// Self-test for the Files board: copy, collisions, the 50 MB question, linking,
/// moved and missing files, rename, replace, thumbnails, and Quick Look.
extension SelfTest {
    /// Decodes a drag's item provider into the type the boards' drop targets take.
    private static func load(_ provider: NSItemProvider) async -> BoardDrop? {
        await withCheckedContinuation { continuation in
            _ = provider.loadTransferable(type: BoardDrop.self) { result in
                continuation.resume(returning: try? result.get())
            }
        }
    }

    static func checkFiles(_ model: AppModel, root: URL) async {
        func wait(_ ms: Int) async { try? await Task.sleep(for: .milliseconds(ms)) }
        func exists(_ path: String) -> Bool { FileManager.default.fileExists(atPath: root.appending(path: path).path) }
        func tile(_ title: String, in topic: String = "Lattice") -> Tile? {
            model.topic(topic)?.files.allTiles.first { $0.title == title }
        }
        let outside = FileManager.default.temporaryDirectory.appending(path: "Lattice-selftest-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: outside, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: outside) }
        func make(_ name: String, bytes: Int = 16, size: Int? = nil) -> URL {
            let url = outside.appending(path: name)
            try? Data(repeating: 7, count: bytes).write(to: url)
            if let size, let handle = try? FileHandle(forWritingTo: url) {
                try? handle.truncate(atOffset: UInt64(size))
                try? handle.close()
            }
            return url
        }

        // Real drag payloads, decoded the way dropDestination does: a file from Finder, and a tile.
        if let provider = NSItemProvider(contentsOf: make("from-finder.pdf")),
           case .url(let url)? = await load(provider) {
            check("a file dragged from Finder arrives as a file URL", url.lastPathComponent == "from-finder.pdf")
        } else {
            check("a file dragged from Finder arrives as a file URL", false)
        }
        let tileProvider = NSItemProvider()
        let tileID = UUID()
        tileProvider.register(DragItem.tile(kind: "files", topic: "Lattice", id: tileID))
        if case .item(.tile(_, _, let id))? = await load(tileProvider) {
            check("a dragged tile arrives as a tile, not a URL", id == tileID)
        } else {
            check("a dragged tile arrives as a tile, not a URL", false)
        }

        model.selection = .files("Lattice")
        await wait(300)
        if let allHands = tile("All-hands recording") {
            check("a linked file that isn't there shows as missing", model.isMissing(allHands, in: "Lattice"))
            model.open(allHands, in: "Lattice")
            check("opening a missing file offers Locate and Remove", model.missingTile?.tile.id == allHands.id)
            model.missingTile = nil
        } else {
            check("the sample has a linked file", false)
        }

        let notes = make("notes.txt")
        _ = model.drop([.url(notes)], kind: .files, in: "Lattice", section: "Planning", onto: nil)
        let planning = model.topic("Lattice")?.files.sections.first { $0.title == "Planning" }?.tiles.map(\.title)
        check("dropping a file on a section copies it there", planning?.last == "notes" && exists("Lattice/files/notes.txt"))
        check("the original file stays where it was", FileManager.default.fileExists(atPath: notes.path))
        _ = model.drop([.url(make("Q4 roadmap.docx"))], kind: .files, in: "Lattice", section: nil, onto: nil)
        check("a second file with the same name gets “ 2”", exists("Lattice/files/Q4 roadmap 2.docx"))
        _ = model.drop([.url(outside)], kind: .files, in: "Lattice", section: nil, onto: nil)
        check("a folder isn't added, and says why", model.banner?.title.contains("folder") == true)
        model.banner = nil

        model.addFiles([root.appending(path: "Lattice/assets/lattice-icon.png")], to: "Lattice")
        if let icon = tile("lattice-icon"), let url = model.fileURL(for: icon, in: "Lattice") {
            check("a file tile gets a Quick Look thumbnail", await model.thumbnails.waitForImage(url, side: 32) != nil)
            model.quickLook(icon, in: "Lattice")
            await wait(800)
            check("Quick Look shows the file", QuickLookController.shared.isVisible && QuickLookController.shared.urls == [url])
            QuickLookController.shared.close()
            await wait(300)
        } else {
            check("an image file can be added", false)
        }

        let big = make("all-hands.mov", size: 51 * 1024 * 1024)
        model.addFiles([big], to: "Team")
        check("a file over 50 MB asks: copy or link", model.largeFilesPrompt?.large == [big])
        if let prompt = model.largeFilesPrompt { model.resolveLargeFiles(prompt, mode: .link) }
        let linked = tile("all-hands", in: "Team")
        check("Link adds a linked tile, nothing copied", linked?.target == .linkedFile(big) && !exists("Team/files/all-hands.mov"))
        let bookmarks = (try? String(contentsOf: root.appending(path: ".lattice/bookmarks.json"), encoding: .utf8)) ?? ""
        check("the link is kept with a bookmark", bookmarks.contains("all-hands.mov"))
        let moved = outside.appending(path: "all-hands final.mov")
        try? FileManager.default.moveItem(at: big, to: moved)
        model.findMovedFiles(in: "Team")
        if let linked = tile("all-hands", in: "Team"), case .linkedFile(let url) = linked.target {
            check("a moved linked file is found again", Vault.canonical(url).path == Vault.canonical(moved).path && !model.isMissing(linked, in: "Team"))
        } else {
            check("the linked tile is still there", false)
        }

        if let q4 = tile("Q4 roadmap") {
            model.ask(.renameFile("Lattice", q4.id))
            model.nameDraft = "Roadmap Q4"
            if let prompt = model.namePrompt { model.submit(prompt) }
            check("renaming a copied file renames it in files/", exists("Lattice/files/Roadmap Q4.docx") && tile("Roadmap Q4") != nil)
        }
        if let roadmap = tile("Roadmap Q4") {
            try? model.store?.replaceFile(roadmap.id, with: make("v2.docx", bytes: 64), in: "Lattice")
            let size = (try? Data(contentsOf: root.appending(path: "Lattice/files/Roadmap Q4.docx")))?.count
            check("a newer version replaces the copy under the same name", size == 64)
        }

        try? FileManager.default.removeItem(at: root.appending(path: "Lattice/files/notes.txt"))
        if let gone = tile("notes") {
            check("a copied file deleted in Finder shows as missing", model.isMissing(gone, in: "Lattice"))
        }
    }
}
