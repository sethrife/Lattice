import AppKit
import LatticeKit

/// Self-test with real input: key, mouse, and paste events go through AppKit
/// and WebKit into the editor, the way a person's typing and clicks do.
/// Events go straight to Lattice's window, so the checks work even while you're
/// using another app (macOS may not let Lattice become active then).
/// The clipboard is put back afterwards.
extension SelfTest {
    static func checkEditorInput(_ model: AppModel, root: URL) async {
        func wait(_ ms: Int) async { try? await Task.sleep(for: .milliseconds(ms)) }
        func text() async -> String { await model.editor.evaluate("lattice.getText()") ?? "" }
        let editor = model.editor

        model.selection = .links("Lattice")
        guard let id = try? model.store?.createNote(titled: "input-test", in: "Lattice") else {
            check("the input test note is created", false)
            return
        }
        model.saveNote("- [ ] Task one\n\nSee [[first-week]] for more.\n\n", note: id, in: "Lattice")
        model.selection = .note("Lattice", id)
        await wait(600)
        guard let window = editor.webView.window else {
            check("the editor is in a window", false)
            return
        }
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
        if ProcessInfo.processInfo.environment["SELFTEST_INACTIVE"] == "1" { NSApp.deactivate() }
        editor.focus(line: 5)
        await wait(300)

        type("hello", window)
        await wait(300)
        check("typing on the keyboard inserts text", await text().hasSuffix("hello"))
        await wait(800)
        let onDisk = (try? String(contentsOf: root.appending(path: "Lattice/\(id)"), encoding: .utf8)) ?? ""
        check("typed text is saved to the file", onDisk.hasSuffix("hello"))

        press("z", code: 6, flags: .command, window)
        await wait(300)
        check("Command-Z undoes typing", !(await text()).contains("hello"))

        type("[[firs", window)
        await wait(400)
        let menuShown = await editor.evaluate("String(!!document.querySelector('.cm-tooltip-autocomplete'))") == "true"
        check("typing [[ shows note titles", menuShown)
        press("\r", code: 36, window)
        await wait(300)
        let picked = await text()
        check("Return picks the title and closes the link", picked.contains("[[first-week]]"))

        // Paste a real image from the clipboard with Command-V, then put the clipboard back.
        let pasteboard = NSPasteboard.general
        let saved = pasteboard.pasteboardItems?.map { item in
            item.types.reduce(into: [NSPasteboard.PasteboardType: Data]()) { $0[$1] = item.data(forType: $1) }
        } ?? []
        let image = NSImage(size: NSSize(width: 8, height: 8), flipped: false) { rect in
            NSColor.systemTeal.setFill()
            rect.fill()
            return true
        }
        pasteboard.clearContents()
        pasteboard.writeObjects([image])
        press("\r", code: 36, window)
        NSApp.sendAction(#selector(NSText.paste(_:)), to: editor.webView, from: nil) // what Edit › Paste (Command-V) sends
        await wait(800)
        pasteboard.clearContents()
        pasteboard.writeObjects(saved.map { types in
            let item = NSPasteboardItem()
            for (type, data) in types { item.setData(data, forType: type) }
            return item
        })
        let assets = (try? FileManager.default.contentsOfDirectory(atPath: root.appending(path: "Lattice/assets").path)) ?? []
        check("Command-V with an image saves it to assets/", assets.contains { $0.hasPrefix("Pasted image") })
        check("and puts the image in the note", await text().contains("![](assets/Pasted%20image"))

        // A click on a window that isn't key only brings it forward, so these need it key.
        window.makeKeyAndOrderFront(nil)
        await wait(200)
        guard window.isKeyWindow else {
            skip("clicking a checkbox ticks it", "Lattice's window wasn't active (macOS keeps focus with the app you're using)")
            skip("clicking a wiki-link opens the note", "same")
            return
        }

        // Click the checkbox on line 1 (the cursor is further down, so it shows as a checkbox).
        if let point = await center(of: ".cm-checkbox", in: editor) {
            click(point, window)
            await wait(300)
            check("clicking a checkbox ticks it", await text().hasPrefix("- [x] Task one"))
        } else {
            check("the checklist shows a checkbox", false)
        }

        // Click the wiki-link on line 3.
        if let point = await center(of: ".cm-wikilink", in: editor) {
            click(point, window)
            await wait(300)
            check("clicking a wiki-link opens the note", model.selection == .note("Onboarding", "first-week.md"))
        } else {
            check("the note shows a wiki-link", false)
        }
    }

    private static let keyCodes: [Character: UInt16] = [
        "a": 0, "s": 1, "d": 2, "f": 3, "h": 4, "g": 5, "z": 6, "x": 7, "c": 8, "v": 9, "b": 11, "q": 12, "w": 13,
        "e": 14, "r": 15, "y": 16, "t": 17, "o": 31, "u": 32, "[": 33, "i": 34, "p": 35, "l": 37, "j": 38, "k": 40,
        "n": 45, "m": 46, " ": 49,
    ]

    private static func type(_ text: String, _ window: NSWindow) {
        for character in text { press(String(character), code: keyCodes[character] ?? 0, window) }
    }

    private static func press(_ characters: String, code: UInt16, flags: NSEvent.ModifierFlags = [], _ window: NSWindow) {
        for type in [NSEvent.EventType.keyDown, .keyUp] {
            guard let event = NSEvent.keyEvent(with: type, location: .zero, modifierFlags: flags,
                                               timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                                               context: nil, characters: characters, charactersIgnoringModifiers: characters,
                                               isARepeat: false, keyCode: code) else { continue }
            window.sendEvent(event)
        }
    }

    private static func click(_ point: NSPoint, _ window: NSWindow) {
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            guard let event = NSEvent.mouseEvent(with: type, location: point, modifierFlags: [],
                                                 timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                                                 context: nil, eventNumber: 0, clickCount: 1, pressure: 1) else { continue }
            window.sendEvent(event)
        }
    }

    /// The window point at the middle of the first element matching `selector` in the editor page.
    private static func center(of selector: String, in editor: EditorController) async -> NSPoint? {
        let script = "(() => { const r = document.querySelector('\(selector)')?.getBoundingClientRect(); return r ? `${r.x + r.width / 2},${r.y + r.height / 2}` : '' })()"
        guard let pair = await editor.evaluate(script), case let parts = pair.split(separator: ",").compactMap({ Double($0) }),
              parts.count == 2 else { return nil }
        let view = editor.webView
        let local = NSPoint(x: parts[0], y: view.isFlipped ? parts[1] : view.bounds.height - parts[1])
        return view.convert(local, to: nil)
    }
}
