import AppKit
import SwiftUI
import UniformTypeIdentifiers
import WebKit
import LatticeKit

/// The note editor (spec §6 EditorBridge): one long-lived WKWebView running the
/// bundled CodeMirror page (Resources/Editor, built from editor/), and autosave.
///
/// Swift → page: `lattice.load`, `replaceText`, `setTitles`, `imageSaved`, `setAccent`.
/// Page → Swift: `ready`, `changed`, `openWikiLink`, `openURL`, `pasteImage`.
@MainActor
final class EditorController: NSObject, WKScriptMessageHandler, WKNavigationDelegate {
    weak var model: AppModel?
    let webView: WKWebView
    private(set) var isReady = false
    /// The note on show.
    private(set) var current: (topic: Topic.ID, note: Note.ID)?
    /// Typed and not saved yet.
    private(set) var pendingText: String?
    /// What the editor shows: the text loaded, or the latest typed.
    private var shownText: String?
    /// The open note as Lattice last read or wrote it. Only a file that differs from this
    /// was changed by another app; a touch, a permission change, or a backup isn't.
    private var diskText: String?
    private var saveTask: Task<Void, Never>?
    /// Text that couldn't be saved, by "topic/note", tried again on every save.
    private var unsaved: [String: (topic: Topic.ID, note: Note.ID, text: String)] = [:]

    /// Typed text not on disk yet, including saves that failed.
    var hasUnsavedChanges: Bool { pendingText != nil || !unsaved.isEmpty }
    var unsavedTitles: [String] {
        unsaved.values.map { ($0.note as NSString).deletingPathExtension }.sorted()
    }
    private let schemes = LatticeSchemeHandler()
    /// Autosave runs this long after the last change (and on switching notes or quitting).
    var saveDelay: Duration = .milliseconds(500)

    override init() {
        let configuration = WKWebViewConfiguration()
        configuration.setURLSchemeHandler(schemes, forURLScheme: LatticeSchemeHandler.scheme)
        let content = WKUserContentController()
        configuration.userContentController = content
        webView = WKWebView(frame: .zero, configuration: configuration)
        super.init()
        content.add(WeakMessageHandler(self), name: "lattice")
        webView.navigationDelegate = self
        webView.setValue(false, forKey: "drawsBackground")
        webView.allowsMagnification = true
        loadPage()
        NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.flush() }
        }
    }

    private func loadPage() {
        isReady = false
        webView.load(URLRequest(url: URL(string: "\(LatticeSchemeHandler.scheme)://app/editor.html")!))
    }

    var vaultRoot: URL? {
        get { schemes.vaultRoot }
        set { schemes.vaultRoot = newValue }
    }

    // MARK: - Showing notes

    /// Shows a note, saving the one before it first.
    func show(_ topic: Topic.ID, _ note: Note.ID) {
        if let current, current.topic == topic, current.note == note { return }
        flush()
        current = (topic, note)
        shownText = model?.topic(topic)?.notes.first { $0.id == note }?.body ?? ""
        diskText = shownText
        sendLoad()
    }

    /// Saves and stops showing a note.
    func close() {
        flush()
        current = nil
        shownText = nil
    }

    /// After a rename or move: the same note under a new ID. Call `flush()` before the change.
    func retarget(from old: (topic: Topic.ID, note: Note.ID), to new: (topic: Topic.ID, note: Note.ID)) {
        if let item = unsaved.removeValue(forKey: "\(old.topic)/\(old.note)") {
            unsaved["\(new.topic)/\(new.note)"] = (new.topic, new.note, item.text)
        }
        guard let current, current.topic == old.topic, current.note == old.note else { return }
        self.current = new
    }

    /// After a topic rename: notes on show keep their file name under the new folder.
    func retargetTopic(from old: Topic.ID, to new: Topic.ID) {
        for (key, item) in unsaved where item.topic == old {
            unsaved[key] = nil
            unsaved["\(new)/\(item.note)"] = (new, item.note, item.text)
        }
        guard let current, current.topic == old else { return }
        self.current = (new, current.note)
    }

    /// The vault's note titles, for wiki-link autocomplete and unresolved links.
    func sendTitles() {
        guard isReady, let model else { return }
        call("lattice.setTitles(titles)", ["titles": model.noteTitles])
    }

    private func sendLoad() {
        guard isReady, let current, let model else { return }
        let base = "\(LatticeSchemeHandler.scheme)://vault/\(current.topic.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? current.topic)/"
        call("lattice.setAccent(accent); lattice.load(text, id, base, titles)", [
            "accent": NSColor(Palette.accent).hexString,
            "text": shownText ?? "",
            "id": "\(current.topic)/\(current.note)",
            "base": base,
            "titles": model.noteTitles,
        ])
    }

    /// Puts keyboard focus in the editor, with the cursor at the end of `line` (snapshots).
    /// A new note: put the cursor in it once it's on screen, so typing starts the note.
    func focusWhenShown() {
        wantsFocus = true
        focusIfWanted()
    }

    private var wantsFocus = false

    fileprivate func focusIfWanted() {
        guard wantsFocus, isReady, webView.window != nil else { return }
        wantsFocus = false
        focus()
    }

    func focus(line: Int? = nil) {
        webView.window?.makeFirstResponder(webView)
        if let line { call("lattice.setCursorLine(n)", ["n": line]) } else { call("lattice.focus()", [:]) }
    }

    // MARK: - Saving

    private func scheduleSave() {
        saveTask?.cancel()
        let delay = saveDelay
        saveTask = Task { [weak self] in
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled else { return }
            self?.flush()
        }
    }

    /// Writes typed text now, and tries again any that failed before. A failed save keeps
    /// its text, filed under its own note, so it can never end up in another one.
    func flush() {
        saveTask?.cancel()
        saveTask = nil
        if let text = pendingText, let current {
            unsaved["\(current.topic)/\(current.note)"] = (current.topic, current.note, text)
            pendingText = nil
        }
        guard let model else { return }
        for (key, item) in unsaved where model.saveNote(item.text, note: item.note, in: item.topic) {
            unsaved[key] = nil
            if let current, current.topic == item.topic, current.note == item.note { diskText = item.text }
        }
        if unsaved.isEmpty, model.banner?.title.hasPrefix("Couldn’t save") == true { model.banner = nil }
    }

    /// Opening another vault on purpose, after the person agreed to lose it.
    func discardAllUnsaved() {
        pendingText = nil
        unsaved = [:]
    }

    /// A deleted note's unsaved text is dropped with it.
    func discardUnsaved(_ topic: Topic.ID, _ note: Note.ID? = nil) {
        unsaved = unsaved.filter { $0.value.topic != topic || (note != nil && $0.value.note != note) }
    }

    /// After another app changed files: take its version of the open note, or,
    /// with unsaved typing, keep ours and save theirs as "<title> (conflict).md".
    func reconcile() {
        guard let current, let model,
              let onDisk = model.topic(current.topic)?.notes.first(where: { $0.id == current.note })?.body,
              onDisk != diskText else { return }
        let key = "\(current.topic)/\(current.note)"
        if let ours = pendingText ?? unsaved[key]?.text, ours != onDisk {
            saveTask?.cancel()
            // Theirs is kept first; if that can't be written yet, nothing changes and the next change tries again.
            guard let copy = model.saveConflictCopy(onDisk, of: current.note, in: current.topic) else { return }
            diskText = onDisk
            if pendingText == nil { pendingText = ours }
            unsaved[key] = nil
            flush()
            if !hasUnsavedChanges {
                let title = (current.note as NSString).deletingPathExtension
                model.banner = Banner(title: "“\(title)” changed in another app",
                                      message: "Your version is kept. The other version is saved as “\((copy as NSString).deletingPathExtension)”.")
            }
        } else {
            diskText = onDisk
            shownText = onDisk
            pendingText = nil
            unsaved[key] = nil
            call("lattice.replaceText(text)", ["text": onDisk])
        }
    }

    // MARK: - Messages from the page

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let body = message.body as? [String: Any], let type = body["type"] as? String else { return }
        switch type {
        case "ready":
            isReady = true
            sendLoad()
            focusIfWanted()
        case "changed":
            guard let text = body["text"] as? String, let current,
                  body["noteId"] as? String == "\(current.topic)/\(current.note)" else { return }
            shownText = text
            pendingText = text
            scheduleSave()
        case "openWikiLink":
            if let title = body["title"] as? String { model?.openWikiLink(title) }
        case "openURL":
            if let text = body["url"] as? String, let url = URL(string: text), let scheme = url.scheme?.lowercased(),
               ["http", "https", "mailto"].contains(scheme) {
                NSWorkspace.shared.open(url)
            }
        case "pasteImage":
            if let data = (body["data"] as? String).flatMap({ Data(base64Encoded: $0) }) {
                savePastedImage(data, mime: body["mime"] as? String ?? "image/png", id: body["id"] as? Int ?? 0)
            }
        default:
            break
        }
    }

    /// Saves a pasted image to `<Topic>/assets/` and puts its Markdown at the cursor.
    func savePastedImage(_ data: Data, mime: String, id: Int) {
        guard let current, let model else { return }
        let ext = UTType(mimeType: mime)?.preferredFilenameExtension ?? "png"
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd 'at' HH.mm.ss"
        let name = "Pasted image \(formatter.string(from: .now)).\(ext)"
        guard let path = model.saveAsset(data, named: name, in: current.topic) else { return }
        call("lattice.imageSaved(id, path)", ["id": id, "path": path])
    }

    // MARK: - Page lifecycle

    /// The web content process crashed: save what we have and load the page again.
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        flush()
        loadPage()
        model?.banner = Banner(title: "The editor restarted", message: "It stopped unexpectedly. Your last saved text is back.")
    }

    /// Links never navigate the editor page; they open in the browser instead.
    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy {
        if action.request.url?.scheme == LatticeSchemeHandler.scheme { return .allow }
        if let url = action.request.url { NSWorkspace.shared.open(url) }
        return .cancel
    }

    // MARK: - Calling the page

    private func call(_ script: String, _ arguments: [String: Any]) {
        webView.callAsyncJavaScript(script, arguments: arguments, in: nil, in: .page) { result in
            if case .failure(let error) = result { print("EDITOR \(script): \(error.localizedDescription)") }
        }
    }

    /// The self-test reads the editor's text and types into it.
    func evaluate(_ script: String) async -> String? {
        try? await webView.evaluateJavaScript(script) as? String
    }
}

/// WKUserContentController keeps its handlers alive; this breaks the cycle.
private final class WeakMessageHandler: NSObject, WKScriptMessageHandler {
    weak var target: (any WKScriptMessageHandler)?
    init(_ target: any WKScriptMessageHandler) { self.target = target }
    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        target?.userContentController(controller, didReceive: message)
    }
}

/// Serves `lattice://app/<file>` from the app's Resources/Editor and
/// `lattice://vault/<path>` (note images) from the vault. Nothing outside either.
final class LatticeSchemeHandler: NSObject, WKURLSchemeHandler {
    static let scheme = "lattice"
    var vaultRoot: URL?

    func webView(_ webView: WKWebView, start task: any WKURLSchemeTask) {
        guard let url = task.request.url, let file = resolve(url), let data = try? Data(contentsOf: file) else {
            task.didFailWithError(URLError(.fileDoesNotExist))
            return
        }
        let type = UTType(filenameExtension: file.pathExtension)
        let mime = type?.preferredMIMEType ?? "application/octet-stream"
        let isText = type?.conforms(to: .text) == true || type?.conforms(to: .sourceCode) == true
        task.didReceive(URLResponse(url: url, mimeType: mime, expectedContentLength: data.count, textEncodingName: isText ? "utf-8" : nil))
        task.didReceive(data)
        task.didFinish()
    }

    func webView(_ webView: WKWebView, stop task: any WKURLSchemeTask) {}

    private func resolve(_ url: URL) -> URL? {
        let base: URL? = switch url.host() {
        case "app": Bundle.main.resourceURL?.appending(path: "Editor", directoryHint: .isDirectory)
        case "vault": vaultRoot
        default: nil
        }
        guard let base else { return nil }
        let root = base.standardizedFileURL.path
        let file = base.appending(path: String(url.path(percentEncoded: false).drop { $0 == "/" })).standardizedFileURL
        return file.path.hasPrefix(root.hasSuffix("/") ? root : root + "/") ? file : nil
    }
}

/// Hosts the controller's web view. SwiftUI makes a new container each time a
/// note is shown; the web view (and its loaded page) moves into it.
struct NoteEditorView: NSViewRepresentable {
    let controller: EditorController

    func makeNSView(context: Context) -> NSView {
        let container = EditorHost()
        container.onWindow = { [controller] in controller.focusIfWanted() }
        controller.webView.removeFromSuperview()
        controller.webView.frame = container.bounds
        controller.webView.autoresizingMask = [.width, .height]
        container.addSubview(controller.webView)
        return container
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        if controller.webView.superview !== nsView {
            controller.webView.frame = nsView.bounds
            nsView.addSubview(controller.webView)
        }
    }
}

/// Tells the controller when the editor lands in the window (a new note waits for that to focus).
private final class EditorHost: NSView {
    var onWindow: (() -> Void)?

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window != nil { onWindow?() }
    }
}

extension NSColor {
    /// `#rrggbb` in sRGB, for the editor page's accent.
    var hexString: String {
        guard let rgb = usingColorSpace(.sRGB) else { return "#007aff" }
        return String(format: "#%02x%02x%02x", Int(rgb.redComponent * 255), Int(rgb.greenComponent * 255), Int(rgb.blueComponent * 255))
    }
}
