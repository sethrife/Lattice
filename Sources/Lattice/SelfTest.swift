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
            model.removeSampleCopy()

            print(failures == 0 ? "SELFTEST PASS \(count) checks" : "SELFTEST FAIL \(failures) of \(count) checks")
            finish(code: failures == 0 ? 0 : 1)
        }
    }

    private static func check(_ name: String, _ ok: Bool, _ detail: String = "") {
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
