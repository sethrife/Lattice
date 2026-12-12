import AppKit
import LatticeKit

/// Self-test for agents: runs AppModel's real functions on a temp copy of the sample vault,
/// prints PASS or FAIL per check, and quits with exit code 0 or 1.
///   ~/Applications/Lattice.app/Contents/MacOS/Lattice --selftest   (tools/selftest.sh)
enum SelfTest {
    static var requested: Bool { CommandLine.arguments.contains("--selftest") }
    /// Read by AppDelegate.applicationWillTerminate.
    static var exitCode: Int32 = 0
    private static var failures = 0
    private static var count = 0
    private static var skipped = 0

    static func runIfRequested(model: AppModel) {
        guard requested else { return }
        // Print each line at once, so a crash keeps the lines before it.
        setvbuf(stdout, nil, _IOLBF, 0)
        Task {
            try? await Task.sleep(for: .seconds(0.5))
            guard model.openSampleVault(), let root = model.store?.root else {
                check("the sample vault opens (APP_SAMPLE_VAULT)", false)
                finish(code: 1)
                return
            }
            func disk(_ path: String) -> String { (try? String(contentsOf: root.appending(path: path), encoding: .utf8)) ?? "" }

            check("the sample vault has four topics", model.topics.map(\.name) == ["Ideas", "Lattice", "Onboarding", "Team"])
            check("the first topic starts expanded", model.isExpanded("Ideas"))
            model.toggle("Ideas")
            check("toggling collapses a topic", !model.isExpanded("Ideas"))

            if let dev = model.tileID(titled: "Dev", kind: .links, in: "Lattice") {
                model.deleteTile(dev, kind: .links, in: "Lattice")
                check("deleting a link removes it from _links.md", !disk("Lattice/_links.md").contains("[Dev]"))
                check("a deleted link goes to Recently Deleted", model.recentlyDeleted.first?.removed.tile.title == "Dev")
                model.restore(Set(model.recentlyDeleted.map(\.id)))
                let environments = model.topic("Lattice")?.links.sections.first { $0.title == "Environments" }
                check("restoring puts the link back in its section", environments?.tiles.last?.title == "Dev")
                check("restoring writes it back to _links.md", disk("Lattice/_links.md").contains("[Dev](https://dev.lattice.example)"))
            } else {
                check("the sample has a Dev link", false)
            }

            if let runbook = model.tileID(titled: "Runbook", kind: .files, in: "Lattice") {
                model.deleteTile(runbook, kind: .files, in: "Lattice")
                check("a deleted copied file skips Recently Deleted", model.recentlyDeleted.isEmpty)
                check("a deleted copied file leaves files/", !FileManager.default.fileExists(atPath: root.appending(path: "Lattice/files/runbook.pdf").path))
            } else {
                check("the sample has a Runbook file", false)
            }

            if let prod = model.tileID(titled: "Prod", kind: .links, in: "Lattice"),
               var tile = model.topic("Lattice")?.links.tile(id: prod) {
                tile.color = .named(.purple)
                model.updateTile(tile, kind: .links, in: "Lattice")
                check("editing a tile writes its color", disk("Lattice/_links.md").contains("[Prod](https://lattice.example) <!-- lattice: color=purple"))
                if let test = model.tileID(titled: "Test", kind: .links, in: "Lattice") {
                    _ = model.drop([.tile(kind: "links", topic: "Lattice", id: prod)], kind: .links, in: "Lattice", section: "Environments", onto: test)
                    let titles = model.topic("Lattice")?.links.sections.first { $0.title == "Environments" }?.tiles.map(\.title)
                    check("dropping a tile on another puts it there", titles == ["Prod", "Test", "Dev"])
                }
            } else {
                check("the sample has a Prod link", false)
            }

            model.addLink("status.example.com", in: "Team")
            check("adding a link creates _links.md", disk("Team/_links.md").contains("- [status.example.com](https://status.example.com)"))

            model.ask(.newTopic)
            model.nameDraft = "Archive"
            if let prompt = model.namePrompt { model.submit(prompt) }
            check("a new topic is a new folder, selected", model.selection == .links("Archive") && model.topics.last?.name == "Archive")
            _ = model.drop([.topic("Archive")], onTopic: "Ideas")
            check("dropping a topic on another reorders", model.topics.first?.name == "Archive")
            model.ask(.renameTopic("Archive"))
            model.nameDraft = "Old"
            if let prompt = model.namePrompt { model.submit(prompt) }
            check("renaming a topic keeps it selected", model.selection == .links("Old") && model.topic("Old") != nil)

            model.selection = .note("Lattice", "architecture.md")
            _ = model.drop([.note(topic: "Lattice", note: "architecture.md")], onTopic: "Team")
            check("dropping a note on a topic moves the file", FileManager.default.fileExists(atPath: root.appending(path: "Team/architecture.md").path))
            check("a moved note stays selected", model.selection == .note("Team", "architecture.md"))

            try? "# Agenda".write(to: root.appending(path: "Onboarding/agenda.md"), atomically: true, encoding: .utf8)
            for _ in 0..<30 where model.topic("Onboarding")?.notes.contains(where: { $0.id == "agenda.md" }) != true {
                try? await Task.sleep(for: .milliseconds(100))
            }
            check("a note written by another app shows up", model.topic("Onboarding")?.notes.contains { $0.id == "agenda.md" } == true)

            if let hit = QuickSearch.search("first-week", in: model.topics).first {
                model.open(hit)
                check("opening a search result selects the note", model.selection == .note("Onboarding", "first-week.md"))
                check("opening a search result expands its topic", model.isExpanded("Onboarding"))
            } else {
                check("search finds first-week", false)
            }
            await checkFiles(model, root: root)
            await checkEditorInput(model, root: root)
            await checkEditor(model, root: root)
            await checkDeletion(model, root: root)
            await checkHardening(model, root: root)
            model.removeSampleCopy()

            let skips = skipped > 0 ? ", \(skipped) skipped" : ""
            print(failures == 0 ? "SELFTEST PASS \(count) checks\(skips)" : "SELFTEST FAIL \(failures) of \(count) checks\(skips)")
            finish(code: failures == 0 ? 0 : 1)
        }
    }

    /// The note editor: showing, autosave, wiki-links, pasted images, and outside edits.
    private static func checkEditor(_ model: AppModel, root: URL) async {
        func disk(_ path: String) -> String { (try? String(contentsOf: root.appending(path: path), encoding: .utf8)) ?? "" }
        func exists(_ path: String) -> Bool { FileManager.default.fileExists(atPath: root.appending(path: path).path) }
        func wait(_ ms: Int) async { try? await Task.sleep(for: .milliseconds(ms)) }
        let editor = model.editor
        let note = "Lattice/deploy-steps.md"

        for _ in 0..<50 where !editor.isReady { await wait(100) }
        check("the editor page loads", editor.isReady)
        model.selection = .note("Lattice", "deploy-steps.md")
        await wait(500)
        let shown = await editor.evaluate("lattice.getText()")
        check("choosing a note shows its text", shown == disk(note) && shown?.hasPrefix("# Deploy steps") == true)

        _ = await editor.evaluate("lattice.insert('\\nTyped in the self-test.'); ''")
        await wait(1000)
        check("typing saves about 500 ms later", disk(note).hasSuffix("Typed in the self-test."))
        _ = await editor.evaluate("lattice.insert('\\nTyped, then switched.'); ''")
        await wait(100)
        model.selection = .links("Lattice")
        check("leaving a note saves it at once", disk(note).hasSuffix("Typed, then switched."))

        model.selection = .note("Lattice", "deploy-steps.md")
        model.openWikiLink("Architecture")
        check("a wiki-link opens its note in any topic", model.selection == .note("Team", "architecture.md"))
        model.selection = .note("Lattice", "deploy-steps.md")
        model.openWikiLink("rollback-plan")
        check("a missing wiki-link offers to create the note", model.missingWikiLink == "rollback-plan")
        model.createNoteForWikiLink()
        check("creating it makes the note in this topic", model.selection == .note("Lattice", "rollback-plan.md") && exists("Lattice/rollback-plan.md"))

        model.selection = .note("Lattice", "deploy-steps.md")
        await wait(400)
        let gif = Data(base64Encoded: "R0lGODlhAQABAIAAAP///wAAACH5BAEAAAAALAAAAAABAAEAAAICRAEAOw==")!
        editor.savePastedImage(gif, mime: "image/gif", id: 1)
        await wait(400)
        let assets = (try? FileManager.default.contentsOfDirectory(atPath: root.appending(path: "Lattice/assets").path)) ?? []
        check("a pasted image is saved to assets/", assets.contains { $0.hasPrefix("Pasted image") && $0.hasSuffix(".gif") })
        check("and its Markdown goes in the note", await editor.evaluate("lattice.getText()")?.contains("![](assets/Pasted%20image") == true)

        // Let the autosave after the paste finish, then edit from "another app" right away:
        // Lattice tells its own saves apart by content, so this still counts.
        await wait(700)
        let outside = "# Deploy steps\n\nChanged in another app.\n"
        try? outside.write(to: root.appending(path: note), atomically: true, encoding: .utf8)
        for _ in 0..<30 where await editor.evaluate("lattice.getText()") != outside { await wait(100) }
        check("an outside edit reloads the open note", await editor.evaluate("lattice.getText()") == outside)

        editor.saveDelay = .seconds(10)
        _ = await editor.evaluate("lattice.insert('Mine.'); ''")
        await wait(200)
        try? "Theirs.".write(to: root.appending(path: note), atomically: true, encoding: .utf8)
        for _ in 0..<30 where !exists("Lattice/deploy-steps (conflict).md") { await wait(100) }
        check("an outside edit during typing keeps both versions",
              disk("Lattice/deploy-steps (conflict).md") == "Theirs." && disk(note).hasSuffix("Mine."))
        model.banner = nil
        editor.saveDelay = .milliseconds(500)
    }

    /// A check that couldn't run this time, with why. It doesn't count as a failure.
    static func skip(_ name: String, _ reason: String) {
        skipped += 1
        print("SKIP \(name): \(reason)")
    }

    static func check(_ name: String, _ ok: Bool, _ detail: String = "") {
        count += 1
        if !ok { failures += 1 }
        print(ok ? "PASS \(name)" : "FAIL \(name)\(detail.isEmpty ? "" : ": \(detail)")")
    }

    /// Quits through NSApp.terminate, never exit(), and closes sheets first:
    /// an open sheet refuses terminate, and the run would wait forever.
    static func finish(code: Int32) {
        exitCode = code
        for window in NSApp.windows { if let sheet = window.attachedSheet { window.endSheet(sheet) } }
        NSApp.terminate(nil)
    }
}
