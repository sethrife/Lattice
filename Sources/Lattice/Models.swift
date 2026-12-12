import AppKit
import Foundation
import WebKit
import Observation
import LatticeKit

/// What the sidebar has selected.
enum SidebarSelection: Hashable {
    case links(Topic.ID)
    case files(Topic.ID)
    case note(Topic.ID, Note.ID)
    case recentlyDeleted

    var topicID: Topic.ID? {
        switch self {
        case .links(let id), .files(let id), .note(let id, _): id
        case .recentlyDeleted: nil
        }
    }

    var boardKind: BoardKind? {
        switch self {
        case .links: .links
        case .files: .files
        case .note, .recentlyDeleted: nil
        }
    }
}

/// A question that needs a name: new topic, note, or section, or a rename.
struct NamePrompt: Identifiable {
    enum Kind {
        case newTopic
        case newNote(Topic.ID)
        case newSection(Topic.ID, BoardKind)
        case renameTopic(Topic.ID)
        case renameNote(Topic.ID, Note.ID)
        case renameSection(Topic.ID, BoardKind, TileSection.ID)
        case renameFile(Topic.ID, Tile.ID)
    }

    let id = UUID()
    let kind: Kind

    var title: String {
        switch kind {
        case .newTopic: "New Topic"
        case .newNote: "New Note"
        case .newSection: "New Section"
        case .renameTopic: "Rename Topic"
        case .renameNote: "Rename Note"
        case .renameSection: "Rename Section"
        case .renameFile: "Rename File"
        }
    }

    var actionTitle: String {
        switch kind {
        case .newTopic, .newNote, .newSection: "Create"
        case .renameTopic, .renameNote, .renameSection, .renameFile: "Rename"
        }
    }
}

/// Files over 50 MB waiting for "copy or link".
struct LargeFilesPrompt: Identifiable {
    let id = UUID()
    let small: [URL]
    let large: [URL]
    let topic: Topic.ID
    let section: String?
    let target: Tile.ID?

    var title: String {
        large.count == 1 ? "“\(large[0].lastPathComponent)” is over 50 MB" : "\(large.count) files are over 50 MB"
    }
}

/// A file tile whose file can't be found, waiting for Locate… or Remove.
struct MissingTile: Identifiable {
    var id: Tile.ID { tile.id }
    let topic: Topic.ID
    let tile: Tile
}

struct AlertMessage: Identifiable {
    let id = UUID()
    let title: String
    let message: String
}

/// App-wide state that menus, toolbars, and views share. The vault's contents
/// live in `store`; this adds the window state around them.
@Observable
final class AppModel {
    private(set) var store: VaultStore?
    var expanded: Set<Topic.ID> = []
    /// The sidebar's rows; ⌘-click and Shift-click select several notes.
    /// Choosing one note shows it in the editor; leaving it saves what was typed.
    var sidebarSelection: Set<SidebarSelection> = [] {
        didSet {
            guard sidebarSelection != oldValue else { return }
            if case .note(let topic, let note)? = selection { editor.show(topic, note) } else { editor.flush() }
            if let board = tileSelectionBoard, selection != (board.kind == .links ? .links(board.topic) : .files(board.topic)) {
                clearTileSelection()
            }
        }
    }

    /// The one selected row, or nil when none or several are selected.
    var selection: SidebarSelection? {
        get { sidebarSelection.count == 1 ? sidebarSelection.first : nil }
        set { sidebarSelection = newValue.map { [$0] } ?? [] }
    }

    /// Tiles picked with ⌘-click or Shift-click, all on one board.
    var selectedTiles: Set<Tile.ID> = []
    var tileSelectionBoard: BoardRef?
    @ObservationIgnored var tileAnchor: Tile.ID?
    var pendingDeletion: PendingDeletion?
    var restoreChoice: RestoreChoice?
    /// The window's undo manager, set by ContentView: Edit › Undo and ⌘Z use it.
    @ObservationIgnored weak var undoManager: UndoManager?
    @ObservationIgnored let searchIndex = SearchIndex()

    var recentlyDeleted: [DeletedTile] { store?.recentlyDeleted ?? [] }
    var isSearchPresented = false
    var searchQuery = ""
    var editingTileID: Tile.ID?
    var highlightedTileID: Tile.ID?
    var isAddingLink = false
    var addLinkDraft = ""
    var showsWelcome = false
    /// The path of a remembered vault that can't be found; the welcome screen offers to locate it.
    var missingVaultPath: String?
    var namePrompt: NamePrompt?
    /// The name being typed into `namePrompt`'s field.
    var nameDraft = ""
    var topicToTrash: Topic.ID?
    var alert: AlertMessage?
    /// A `[[wiki-link]]` to a note that doesn't exist; an alert offers to create it.
    var missingWikiLink: String?
    var largeFilesPrompt: LargeFilesPrompt?
    var missingTile: MissingTile?
    /// The file tile under the pointer: Space shows it in Quick Look.
    @ObservationIgnored var hoveredFile: (topic: Topic.ID, tile: Tile)?
    let favicons = FaviconCache()
    let thumbnails = ThumbnailCache()
    @ObservationIgnored private var keyMonitor: Any?
    @ObservationIgnored let editor = EditorController()
    @ObservationIgnored private var watcher: FileWatcher?
    @ObservationIgnored private var sampleCopy: URL?
    /// Settings reopens on the last tab. Test and snapshot runs leave it alone.
    var settingsTab: SettingsTab = SettingsTab(rawValue: UserDefaults.standard.string(forKey: "settings.tab") ?? "") ?? .general {
        didSet { if !AppModel.isTestRun { UserDefaults.standard.set(settingsTab.rawValue, forKey: "settings.tab") } }
    }

    static var isTestRun: Bool { Snapshot.isRequested || SelfTest.requested }

    private static let bookmarkKey = "vault.bookmark"
    private static let pathKey = "vault.path"

    /// Opens the remembered vault. Test runs open their own copy of the sample vault instead.
    init() {
        editor.model = self
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, self.handleKey(event) else { return event }
            return nil
        }
        guard !Self.isTestRun else { return }
        if let path = ProcessInfo.processInfo.environment["APP_VAULT"], !path.isEmpty {
            openVault(URL(fileURLWithPath: path), remember: false)
        } else {
            restoreVault()
        }
    }

    var topics: [Topic] { store?.topics ?? [] }

    var vaultPath: String? {
        store.map { ($0.root.path as NSString).abbreviatingWithTildeInPath }
    }

    func topic(_ id: Topic.ID) -> Topic? { store?.topic(id) }

    /// The topic the sidebar selection is in.
    var currentTopicID: Topic.ID? { selection?.topicID }

    var selectedNote: (topic: Topic.ID, note: Note.ID)? {
        if case .note(let topic, let note)? = selection { (topic, note) } else { nil }
    }

    // MARK: - Opening a vault

    private func restoreVault() {
        guard let data = UserDefaults.standard.data(forKey: Self.bookmarkKey) else { return }
        var stale = false
        let url = try? URL(resolvingBookmarkData: data, options: [.withoutUI], bookmarkDataIsStale: &stale)
        var isDirectory: ObjCBool = false
        guard let url, FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory), isDirectory.boolValue else {
            missingVaultPath = UserDefaults.standard.string(forKey: Self.pathKey) ?? "your vault folder"
            return
        }
        openVault(url, remember: stale)
    }

    /// Asks for a folder and opens it as the vault.
    func chooseVault() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.prompt = "Choose"
        panel.message = "Choose a folder for your notes, links, and files, or create a new one."
        guard panel.runModal() == .OK, let url = panel.url else { return }
        openVault(url)
    }

    func openVault(_ url: URL, remember: Bool = true) {
        editor.close()
        do {
            // Test runs work on temp copies: their deletes go to a temp Trash, not yours, and undo still works.
            let trash: Vault.Trash? = Self.isTestRun ? Self.testTrash : nil
            let store = try VaultStore(vault: Vault(root: url, trash: trash))
            self.store = store
            editor.vaultRoot = store.root
            watcher?.stop()
            watcher = FileWatcher(root: store.root) { [weak self] paths in
                Task { @MainActor in self?.outsideChanges(paths) }
            }
            watcher?.start()
            favicons.open(cacheDirectory: store.root.appending(path: ".lattice/favicons"), fetches: !Self.isTestRun)
            resetWindowState()
            expanded = Set(store.expanded.filter { store.topic($0) != nil })
            if expanded.isEmpty, let first = store.topics.first { expanded = [first.id] }
            selection = store.topics.first { expanded.contains($0.id) }.map { .links($0.id) }
            missingVaultPath = nil
            if remember {
                let bookmark = try url.bookmarkData()
                UserDefaults.standard.set(bookmark, forKey: Self.bookmarkKey)
                UserDefaults.standard.set((url.path as NSString).abbreviatingWithTildeInPath, forKey: Self.pathKey)
            }
        } catch {
            alert = AlertMessage(title: "Couldn't open “\(url.lastPathComponent)”", message: error.localizedDescription)
        }
    }

    /// Test and snapshot runs: a fresh temp copy of `APP_SAMPLE_VAULT`, so every run starts from the same files.
    @discardableResult
    func openSampleVault() -> Bool {
        guard let source = ProcessInfo.processInfo.environment["APP_SAMPLE_VAULT"], !source.isEmpty else {
            print("APP_SAMPLE_VAULT is not set: run tools/snap.sh or tools/selftest.sh")
            return false
        }
        removeSampleCopy()
        let copy = FileManager.default.temporaryDirectory.appending(path: "Lattice-sample-\(UUID().uuidString)")
        do {
            try FileManager.default.copyItem(at: URL(fileURLWithPath: source), to: copy)
        } catch {
            print("Couldn't copy the sample vault: \(error.localizedDescription)")
            return false
        }
        sampleCopy = copy
        openVault(copy, remember: false)
        return store != nil
    }

    /// Test runs' Trash: a temp folder next to the sample vault copies.
    private static let testTrashFolder = FileManager.default.temporaryDirectory.appending(path: "Lattice-test-trash-\(UUID().uuidString)")

    private static let testTrash: Vault.Trash = { url in
        try FileManager.default.createDirectory(at: testTrashFolder, withIntermediateDirectories: true)
        let target = testTrashFolder.appending(path: "\(UUID().uuidString)-\(url.lastPathComponent)")
        try FileManager.default.moveItem(at: url, to: target)
        return target
    }

    func removeSampleCopy() {
        try? FileManager.default.removeItem(at: Self.testTrashFolder)
        watcher?.stop()
        if let sampleCopy { try? FileManager.default.removeItem(at: sampleCopy) }
        sampleCopy = nil
    }

    /// Snapshot of the "can't find your vault" screen.
    func closeVault(missing path: String?) {
        editor.close()
        watcher?.stop()
        watcher = nil
        store = nil
        resetWindowState()
        selection = nil
        missingVaultPath = path
    }

    private func resetWindowState() {
        undoManager?.removeAllActions()
        clearTileSelection()
        pendingDeletion = nil
        restoreChoice = nil
        isSearchPresented = false
        searchQuery = ""
        editingTileID = nil
        highlightedTileID = nil
        isAddingLink = false
        namePrompt = nil
        topicToTrash = nil
        showsWelcome = false
    }

    private func outsideChanges(_ paths: [String]) {
        guard perform("reload the vault", { try $0.applyExternalChanges(paths) }) == true else { return }
        repairSelection()
        editor.reconcile()
        editor.sendTitles()
    }

    /// After a reload, rename, or delete: drop what no longer exists.
    func repairSelection() {
        expanded = expanded.filter { topic($0) != nil }
        switch selection {
        case .links(let id)?, .files(let id)?:
            if topic(id) == nil { selection = topics.first.map { .links($0.id) } }
        case .note(let topicID, let noteID)?:
            if let topic = topic(topicID) {
                if !topic.notes.contains(where: { $0.id == noteID }) { selection = .links(topicID) }
            } else {
                selection = topics.first.map { .links($0.id) }
            }
        case .recentlyDeleted?, nil:
            break
        }
    }

    /// Runs a store change; on failure shows an alert that says what failed and why.
    @discardableResult
    func perform<T>(_ what: String, _ action: (VaultStore) throws -> T) -> T? {
        guard let store else { return nil }
        do {
            return try action(store)
        } catch {
            alert = AlertMessage(title: "Couldn't \(what)", message: error.localizedDescription)
            return nil
        }
    }

    // MARK: - Sidebar

    func isExpanded(_ id: Topic.ID) -> Bool { expanded.contains(id) }

    func setExpanded(_ id: Topic.ID, _ isOn: Bool) {
        if isOn { expanded.insert(id) } else { expanded.remove(id) }
        perform("save the sidebar") { try $0.setExpanded(expanded.sorted()) }
    }

    func toggle(_ id: Topic.ID) { setExpanded(id, !isExpanded(id)) }

    // MARK: - Topics and notes

    func ask(_ kind: NamePrompt.Kind) {
        let text: String = switch kind {
        case .renameTopic(let id): id
        case .renameNote(_, let id): (id as NSString).deletingPathExtension
        case .renameSection(let topic, let board, let id): self.topic(topic)?[board].sections.first { $0.id == id }?.title ?? ""
        case .renameFile(let topic, let id): self.topic(topic)?.files.tile(id: id)?.title ?? ""
        case .newTopic, .newNote, .newSection: ""
        }
        nameDraft = text
        namePrompt = NamePrompt(kind: kind)
    }

    func submit(_ prompt: NamePrompt) {
        let name = nameDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        namePrompt = nil
        guard !name.isEmpty else { return }
        switch prompt.kind {
        case .newTopic:
            if let id = perform("create the topic", { try $0.createTopic(named: name) }) {
                setExpanded(id, true)
                selection = .links(id)
            }
        case .newNote(let topic):
            if let id = perform("create the note", { try $0.createNote(titled: name, in: topic) }) {
                setExpanded(topic, true)
                selection = .note(topic, id)
            }
        case .newSection(let topic, let kind):
            perform("add the section") { try $0.addSection(name, kind: kind, in: topic) }
        case .renameTopic(let id):
            editor.flush()
            guard let newID = perform("rename the topic", { try $0.renameTopic(id, to: name) }), newID != id else { return }
            editor.retargetTopic(from: id, to: newID)
            if expanded.remove(id) != nil { expanded.insert(newID) }
            selection = switch selection {
            case .links(id)?: .links(newID)
            case .files(id)?: .files(newID)
            case .note(id, let note)?: .note(newID, note)
            default: selection
            }
            repairSelection()
        case .renameNote(let topic, let id):
            editor.flush()
            guard let newID = perform("rename the note", { try $0.renameNote(id, in: topic, to: name) }) else { return }
            editor.retarget(from: (topic, id), to: (topic, newID))
            if selection == .note(topic, id) { selection = .note(topic, newID) }
        case .renameSection(let topic, let kind, let id):
            perform("rename the section") { try $0.renameSection(id, to: name, kind: kind, in: topic) }
        case .renameFile(let topic, let id):
            perform("rename the file") { try $0.renameFileTile(id, to: name, in: topic) }
        }
        editor.sendTitles()
    }

    /// A drop on a topic's row: a topic takes its place; a note moves into it.
    func drop(_ items: [DragItem], onTopic target: Topic.ID) -> Bool {
        guard let item = items.first else { return false }
        switch item {
        case .topic(let id):
            perform("move the topic") { try $0.moveTopic(id, onto: target) }
        case .note(let topic, let note):
            guard topic != target else { return false }
            moveNote(note, from: topic, to: target, onto: nil)
        case .tile:
            return false
        }
        return true
    }

    /// A drop on a note's row: a note takes its place, from this topic or another.
    func drop(_ items: [DragItem], onNote target: Note.ID, in topic: Topic.ID) -> Bool {
        guard case .note(let source, let note)? = items.first else { return false }
        moveNote(note, from: source, to: topic, onto: target)
        return true
    }

    private func moveNote(_ note: Note.ID, from source: Topic.ID, to destination: Topic.ID, onto target: Note.ID?) {
        editor.flush()
        guard let newID = perform("move the note", { try $0.moveNote(note, from: source, to: destination, onto: target) }) else { return }
        editor.retarget(from: (source, note), to: (destination, newID))
        if selection == .note(source, note) { selection = .note(destination, newID) }
        if source != destination { setExpanded(destination, true) }
    }

    // MARK: - The note editor

    /// Every note title in the vault, for wiki-links.
    var noteTitles: [String] { topics.flatMap { $0.notes.map(\.title) } }

    func saveNote(_ text: String, note: Note.ID, in topic: Topic.ID) {
        perform("save “\((note as NSString).deletingPathExtension)”") { try $0.saveNote(text, note: note, in: topic) }
    }

    func saveAsset(_ data: Data, named name: String, in topic: Topic.ID) -> String? {
        perform("save the image") { try $0.saveAsset(data, named: name, in: topic) }
    }

    /// Another app changed a note while it had unsaved typing: ours stays, theirs is saved next to it.
    func keepBothVersions(ours: String, theirs: String, note: Note.ID, in topic: Topic.ID) {
        guard let copy = perform("save the other version", { try $0.saveConflictCopy(theirs, of: note, in: topic) }) else { return }
        saveNote(ours, note: note, in: topic)
        editor.sendTitles()
        let title = (note as NSString).deletingPathExtension
        alert = AlertMessage(title: "“\(title)” changed in another app",
                             message: "Your version is kept. The other version is saved as “\((copy as NSString).deletingPathExtension)”.")
    }

    /// Opens the note a `[[wiki-link]]` names, preferring the current topic. A missing note asks to be created.
    func openWikiLink(_ title: String) {
        let key = title.lowercased()
        let matches = topics.flatMap { topic in topic.notes.filter { $0.title.lowercased() == key }.map { (topic.id, $0.id) } }
        if let hit = matches.first(where: { $0.0 == currentTopicID }) ?? matches.first {
            setExpanded(hit.0, true)
            selection = .note(hit.0, hit.1)
        } else {
            missingWikiLink = title
        }
    }

    func createNoteForWikiLink() {
        guard let title = missingWikiLink, let topic = currentTopicID else { return }
        missingWikiLink = nil
        guard let id = perform("create “\(title)”", { try $0.createNote(titled: title, in: topic) }) else { return }
        editor.sendTitles()
        selection = .note(topic, id)
    }

    func showInFinder(_ url: URL) {
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    func topicURL(_ id: Topic.ID) -> URL? { store?.vault.topicURL(id) }

    func noteURL(_ id: Note.ID, in topic: Topic.ID) -> URL? { store?.vault.noteURL(id, in: topic) }

    // MARK: - Tiles

    func tileID(titled title: String, kind: BoardKind, in topicID: Topic.ID) -> Tile.ID? {
        topic(topicID)?[kind].allTiles.first { $0.title == title }?.id
    }

    func setDefaultSize(_ size: TileSize, for kind: BoardKind, in topicID: Topic.ID) {
        perform("change the tile size") { try $0.setDefaultSize(size, kind: kind, in: topicID) }
    }

    func updateTile(_ tile: Tile, kind: BoardKind, in topicID: Topic.ID) {
        perform("save “\(tile.displayTitle)”") { try $0.updateTile(tile, kind: kind, in: topicID) }
    }

    /// A drop on a board: tiles move; web links (Links board) and files (Files board) are added.
    /// On a tile it takes that tile's place; on a section it goes to the end.
    func drop(_ drops: [BoardDrop], kind: BoardKind, in topicID: Topic.ID, section: String?, onto target: Tile.ID?) -> Bool {
        let items = drops.compactMap { if case .item(let item) = $0 { item } else { nil } }
        if !items.isEmpty { return drop(items, kind: kind, in: topicID, section: section, onto: target) }
        let urls = drops.compactMap { if case .url(let url) = $0 { url } else { nil } }
        switch kind {
        case .links:
            let links = urls.filter { !$0.isFileURL }
            for url in links { addLink(url.absoluteString, in: topicID, section: section, onto: target) }
            return !links.isEmpty
        case .files:
            let files = urls.filter(\.isFileURL)
            if !files.isEmpty { addFiles(files, to: topicID, section: section, onto: target) }
            return !files.isEmpty
        }
    }

    /// A tile dropped on a tile (it takes that tile's place) or on a section (it goes to the end).
    func drop(_ items: [DragItem], kind: BoardKind, in topicID: Topic.ID, section: String?, onto target: Tile.ID?) -> Bool {
        guard case .tile(let itemKind, let itemTopic, let id)? = items.first,
              itemKind == kind.rawValue, itemTopic == topicID else { return false }
        perform("move the tile") { try $0.moveTile(id, kind: kind, in: topicID, toSection: section, onto: target) }
        return true
    }

    func removeSection(_ id: TileSection.ID, kind: BoardKind, in topicID: Topic.ID) {
        perform("delete the section") { try $0.removeSection(id, kind: kind, in: topicID) }
    }

    func moveSection(_ id: TileSection.ID, by offset: Int, kind: BoardKind, in topicID: Topic.ID) {
        perform("move the section") { try $0.moveSection(id, by: offset, kind: kind, in: topicID) }
    }

    // MARK: - Adding links

    /// Shows the current topic's Links with the Add Link popover, filled in from a copied URL.
    func beginAddLink() {
        guard let topicID = currentTopicID else { return }
        if selection != .links(topicID) { selection = .links(topicID) }
        let copied = AppModel.isTestRun ? nil : NSPasteboard.general.string(forType: .string)
        addLinkDraft = copied.flatMap { Self.linkURL(from: $0)?.absoluteString } ?? ""
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(100))
            isAddingLink = true
        }
    }

    /// Adds the link at once with its host as the title, then swaps in the page title when it arrives.
    func addLink(_ text: String, in topicID: Topic.ID, section: String? = nil, onto target: Tile.ID? = nil) {
        guard let url = Self.linkURL(from: text) else {
            NSSound.beep()
            return
        }
        isAddingLink = false
        guard let id = perform("add the link", { try $0.addLink(url, in: topicID, section: section, onto: target) }) else { return }
        highlightedTileID = id
        let placeholder = url.host() ?? url.absoluteString
        Task { @MainActor in
            guard let title = await favicons.fetchTitle(url),
                  editingTileID != id,
                  var tile = topic(topicID)?.links.tile(id: id), tile.title == placeholder else { return }
            tile.title = title
            updateTile(tile, kind: .links, in: topicID)
        }
    }

    /// "example.com/page" becomes https://example.com/page. Any URL with a scheme is kept as is.
    static func linkURL(from text: String) -> URL? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.contains(where: \.isWhitespace) else { return nil }
        if trimmed.contains("://") {
            return URL(string: trimmed).flatMap { $0.scheme == nil ? nil : $0 }
        }
        guard let url = URL(string: "https://" + trimmed), let host = url.host(), host.contains(".") || host == "localhost" else { return nil }
        return url
    }

    // MARK: - Files

    /// Adds files to a topic's Files board. Up to 50 MB they're copied; over that,
    /// an alert asks whether to copy or link. Folders are left out, with a note.
    func addFiles(_ urls: [URL], to topicID: Topic.ID, section: String? = nil, onto target: Tile.ID? = nil) {
        let folders = urls.filter { (try? $0.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true }
        let files = urls.filter { !folders.contains($0) }
        if !folders.isEmpty {
            alert = AlertMessage(title: folders.count == 1 ? "“\(folders[0].lastPathComponent)” is a folder" : "\(folders.count) folders weren't added",
                                 message: "Lattice adds files, not folders. Add the files inside instead.")
        }
        if selection != .files(topicID) { selection = .files(topicID) }
        let large = files.filter(Vault.isLarge)
        let small = files.filter { !large.contains($0) }
        if large.isEmpty {
            finishAddingFiles(small.map { ($0, .copy) }, to: topicID, section: section, onto: target)
        } else {
            largeFilesPrompt = LargeFilesPrompt(small: small, large: large, topic: topicID, section: section, target: target)
        }
    }

    /// The answer to the over-50 MB question; nil cancels the large files only.
    func resolveLargeFiles(_ prompt: LargeFilesPrompt, mode: VaultStore.FileAddMode?) {
        largeFilesPrompt = nil
        let large: [(URL, VaultStore.FileAddMode)] = mode.map { mode in prompt.large.map { ($0, mode) } } ?? []
        finishAddingFiles(prompt.small.map { ($0, .copy) } + large, to: prompt.topic, section: prompt.section, onto: prompt.target)
    }

    private func finishAddingFiles(_ files: [(URL, VaultStore.FileAddMode)], to topicID: Topic.ID, section: String?, onto target: Tile.ID?) {
        guard !files.isEmpty else { return }
        let what = files.count == 1 ? "add “\(files[0].0.lastPathComponent)”" : "add the files"
        if let ids = perform(what, { try $0.addFiles(files.map { (url: $0.0, mode: $0.1) }, in: topicID, section: section, onto: target) }) {
            highlightedTileID = ids.last
        }
    }

    /// File › Add Files…: an open panel for the current topic.
    func chooseFiles() {
        guard let topicID = currentTopicID else { return }
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = true
        panel.prompt = "Add"
        panel.message = "Files up to 50 MB are copied into “\(topicID)”. Lattice asks about bigger ones."
        guard panel.runModal() == .OK else { return }
        addFiles(panel.urls, to: topicID)
    }

    func replaceFile(_ tile: Tile, in topicID: Topic.ID) {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.prompt = "Replace"
        panel.message = "Choose the newer version of “\(tile.displayTitle)”. The old copy goes to the Trash."
        guard panel.runModal() == .OK, let url = panel.url else { return }
        perform("replace “\(tile.displayTitle)”") { try $0.replaceFile(tile.id, with: url, in: topicID) }
    }

    func locateFile(_ tile: Tile, in topicID: Topic.ID) {
        missingTile = nil
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.prompt = "Locate"
        panel.message = "Where is “\(tile.target.fileName ?? tile.displayTitle)” now?"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        perform("relink “\(tile.displayTitle)”") { try $0.relinkFile(tile.id, to: url, in: topicID) }
    }

    func fileURL(for tile: Tile, in topicID: Topic.ID) -> URL? { store?.fileURL(for: tile, in: topicID) }

    /// Follows linked files that moved, when a Files board is shown.
    func findMovedFiles(in topicID: Topic.ID) {
        perform("update moved files") { try $0.findMovedFiles(in: topicID) }
    }

    func isMissing(_ tile: Tile, in topicID: Topic.ID) -> Bool { store?.isMissing(tile, in: topicID) ?? false }

    /// Shows a file tile in Quick Look, or closes the panel when it already shows it.
    func quickLook(_ tile: Tile, in topicID: Topic.ID) {
        guard let url = fileURL(for: tile, in: topicID), !isMissing(tile, in: topicID) else {
            NSSound.beep()
            return
        }
        QuickLookController.shared.toggle([url])
    }

    /// Keys for the boards, unless a text field or the editor is typing: Space shows the
    /// file under the pointer in Quick Look; ⌫ deletes selected tiles; Esc clears the selection.
    private func handleKey(_ event: NSEvent) -> Bool {
        guard event.modifierFlags.intersection([.command, .option, .control, .shift]).isEmpty,
              let window = NSApp.keyWindow, window.canBecomeMain else { return false }
        if window.firstResponder is NSText { return false }
        if let view = window.firstResponder as? NSView, view === editor.webView || view.isDescendant(of: editor.webView) { return false }
        switch event.keyCode {
        case 49:
            guard let hovered = hoveredFile else { return false }
            quickLook(hovered.tile, in: hovered.topic)
        case 51, 117:
            guard !selectedTiles.isEmpty else { return false }
            deleteSelection()
        case 53:
            guard !selectedTiles.isEmpty else { return false }
            clearTileSelection()
        default:
            return false
        }
        return true
    }

    // MARK: - Opening

    /// Opens a link in the default browser, or a file in its default app. A missing file asks what to do.
    func open(_ tile: Tile, in topicID: Topic.ID) {
        guard let url = store?.fileURL(for: tile, in: topicID) ?? tile.webURL else { return }
        if url.isFileURL, !FileManager.default.fileExists(atPath: url.path) {
            if case .linkedFile = tile.target, perform("look for the file", { try $0.findMovedFiles(in: topicID) }) == true,
               let found = topic(topicID)?.files.tile(id: tile.id), !isMissing(found, in: topicID),
               let foundURL = fileURL(for: found, in: topicID) {
                NSWorkspace.shared.open(foundURL)
                return
            }
            missingTile = MissingTile(topic: topicID, tile: tile)
            return
        }
        NSWorkspace.shared.open(url)
    }

    /// Shows a search result: the note, or the tile's board with the tile highlighted.
    func open(_ hit: SearchHit) {
        setExpanded(hit.topicID, true)
        switch hit.kind {
        case .note: if let noteID = hit.noteID { selection = .note(hit.topicID, noteID) }
        case .link: selection = .links(hit.topicID)
        case .file: selection = .files(hit.topicID)
        }
        highlightedTileID = hit.tileID
        closeSearch()
    }

    /// ⌘Return on a link or file result: open it without showing it.
    func openDirectly(_ hit: SearchHit) {
        guard let tileID = hit.tileID, let topic = topic(hit.topicID),
              let tile = topic.links.tile(id: tileID) ?? topic.files.tile(id: tileID) else {
            open(hit)
            return
        }
        open(tile, in: hit.topicID)
        closeSearch()
    }

    func closeSearch() {
        isSearchPresented = false
        searchQuery = ""
    }
}

extension Tile {
    var webURL: URL? {
        if case .web(let url) = target { url } else { nil }
    }
}
