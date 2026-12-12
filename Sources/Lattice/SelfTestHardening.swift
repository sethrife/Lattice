import AppKit
import LatticeKit

/// Self-test for failures (spec §7): a note that can't be saved keeps its text and
/// retries; a failed change offers Retry; the vault moved while open is followed, and
/// a vault that's gone shows the locate screen. Runs last: it removes the vault.
extension SelfTest {
    static func checkHardening(_ model: AppModel, root: URL) async {
        func wait(_ ms: Int) async { try? await Task.sleep(for: .milliseconds(ms)) }
        func disk(_ path: String) -> String { (try? String(contentsOf: root.appending(path: path), encoding: .utf8)) ?? "" }
        func lock(_ path: String, _ locked: Bool, file: Bool = false) {
            let mode = file ? (locked ? 0o444 : 0o644) : (locked ? 0o555 : 0o755)
            try? FileManager.default.setAttributes([.posixPermissions: mode], ofItemAtPath: root.appending(path: path).path)
        }
        /// What the banner's Retry button does.
        func retry() {
            let action = model.banner?.retry
            model.banner = nil
            action?()
        }
        model.banner = nil

        // A new note opens with the cursor in it, ready to type.
        model.selection = .links("Onboarding")
        await wait(300)
        model.ask(.newNote("Onboarding"))
        model.nameDraft = "Fresh start"
        if let prompt = model.namePrompt { model.submit(prompt) }
        await wait(1000)
        let responder = model.editor.webView.window?.firstResponder as? NSView
        check("a new note opens ready to type",
              model.selectedNote?.topic == "Onboarding" && model.selectedNote?.note != "first-week.md"
                && responder?.isDescendant(of: model.editor.webView) == true,
              "selection \(String(describing: model.selection)), first responder \(String(describing: responder))")

        // A note that can't be saved: it and its folder are read-only.
        model.selection = .note("Onboarding", "first-week.md")
        await wait(600)
        lock("Onboarding", true)
        lock("Onboarding/first-week.md", true, file: true)
        _ = await model.editor.evaluate("lattice.insert('\\\\nWritten while locked.'); ''")
        await wait(1000)
        let attributes = try? FileManager.default.attributesOfItem(atPath: root.appending(path: "Onboarding/first-week.md").path)
        check("a note that can't be saved shows a banner", model.banner?.title == "Couldn’t save “first-week”",
              "banner \(model.banner?.title ?? "none"), unsaved \(model.editor.hasUnsavedChanges), editor shows \(String(describing: model.editor.current)), mode \(String(describing: attributes?[.posixPermissions])), text \(await model.editor.evaluate("lattice.getText()")?.suffix(30) ?? "nil")")
        check("and keeps the text", model.editor.hasUnsavedChanges && !disk("Onboarding/first-week.md").contains("Written while locked."))
        model.selection = .links("Onboarding")
        await wait(200)
        check("leaving the note keeps the text too", model.editor.hasUnsavedChanges)
        lock("Onboarding", false)
        lock("Onboarding/first-week.md", false, file: true)
        retry()
        await wait(200)
        check("Retry saves it once it can", disk("Onboarding/first-week.md").hasSuffix("Written while locked."))
        check("and the banner goes away", model.banner == nil && !model.editor.hasUnsavedChanges)
        check("a permission change alone isn't treated as another app's edit",
              !FileManager.default.fileExists(atPath: root.appending(path: "Onboarding/first-week (conflict).md").path))

        // A change that fails offers Retry.
        lock("", true)
        model.ask(.newTopic)
        model.nameDraft = "Retried"
        if let prompt = model.namePrompt { model.submit(prompt) }
        check("a failed change shows a banner with Retry", model.banner?.title == "Couldn’t create the topic" && model.banner?.retry != nil)
        lock("", false)
        retry()
        check("Retry makes the change", model.topic("Retried") != nil && model.banner == nil)

        // The vault moves while open, then disappears.
        model.selection = .links("Lattice")
        await wait(200)
        let moved = root.deletingLastPathComponent().appending(path: root.lastPathComponent + "-moved")
        try? FileManager.default.moveItem(at: root, to: moved)
        for _ in 0..<40 where model.store?.root.path != Vault.canonical(moved).path { await wait(100) }
        check("a vault moved while open is followed", model.store?.root.path == Vault.canonical(moved).path)
        check("and the sidebar stays as it was", model.selection == .links("Lattice"))
        try? FileManager.default.removeItem(at: moved)
        for _ in 0..<40 where model.store != nil { await wait(100) }
        check("a vault that's gone shows “Can't Find Your Vault”", model.store == nil && model.missingVaultPath != nil)
        model.banner = nil
    }
}
