import AppKit
import LatticeKit

/// Self-test for agents: runs AppModel's real functions on sample data,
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
            model.load(SampleVault.topics)
            check("the sample vault has four topics", model.topics.map(\.name) == ["Lattice", "Onboarding", "Team", "Ideas"])
            check("the first topic starts expanded", model.isExpanded("Lattice"))
            model.toggle("Lattice")
            check("toggling collapses a topic", !model.isExpanded("Lattice"))

            if let dev = model.tileID(titled: "Dev", kind: .links, in: "Lattice") {
                model.deleteTile(dev, kind: .links, in: "Lattice")
                check("deleting a link removes its tile", model.tileID(titled: "Dev", kind: .links, in: "Lattice") == nil)
                check("a deleted link goes to Recently Deleted", model.recentlyDeleted.first?.removed.tile.title == "Dev")
                model.restore(Set(model.recentlyDeleted.map(\.id)))
                let environments = model.topic("Lattice")?.links.sections.first { $0.title == "Environments" }
                check("restoring puts the link back in its section", environments?.tiles.last?.title == "Dev")
                check("restoring empties Recently Deleted", model.recentlyDeleted.isEmpty)
            } else {
                check("the sample has a Dev link", false)
            }

            if let runbook = model.tileID(titled: "Runbook", kind: .files, in: "Lattice") {
                model.deleteTile(runbook, kind: .files, in: "Lattice")
                check("a deleted copied file skips Recently Deleted", model.recentlyDeleted.isEmpty)
            } else {
                check("the sample has a Runbook file", false)
            }

            if let prod = model.tileID(titled: "Prod", kind: .links, in: "Lattice"),
               var tile = model.topic("Lattice")?.links.tile(id: prod) {
                tile.color = .named(.purple)
                model.updateTile(tile, kind: .links, in: "Lattice")
                check("editing a tile changes its color", model.topic("Lattice")?.links.tile(id: prod)?.color == .named(.purple))
            } else {
                check("the sample has a Prod link", false)
            }

            if let hit = QuickSearch.search("first-week", in: model.topics).first {
                model.open(hit)
                check("opening a search result selects the note", model.selection == .note("Onboarding", "first-week.md"))
                check("opening a search result expands its topic", model.isExpanded("Onboarding"))
            } else {
                check("search finds first-week", false)
            }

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
