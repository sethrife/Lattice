import AppKit
import LatticeKit

/// Speed check on a big vault (tools/perf.sh makes one with 2,000 notes):
///   APP_PERF_VAULT=<dir> Lattice --perf
/// Times what people do most and prints PASS or FAIL against a limit per step.
enum Perf {
    static var requested: Bool { CommandLine.arguments.contains("--perf") }
    static var exitCode: Int32 = 0

    static func runIfRequested(model: AppModel) {
        guard requested else { return }
        setvbuf(stdout, nil, _IOLBF, 0)
        Task {
            try? await Task.sleep(for: .seconds(0.5))
            guard let path = ProcessInfo.processInfo.environment["APP_PERF_VAULT"] else {
                print("APP_PERF_VAULT is not set: run tools/perf.sh")
                SelfTest.finish(code: 1)
                return
            }
            var failures = 0
            /// Runs a step and draws the window, so the time includes SwiftUI's update.
            /// Times a step. Screen steps (`draws`) include SwiftUI's update and drawing, and run
            /// `runs` times, keeping the fastest, so leftover work from earlier steps doesn't count.
            @MainActor func time(_ name: String, limit: Double, draws: Bool = true, runs: Int = 1,
                                 setUp: @MainActor () async -> Void = {}, _ step: @MainActor () async -> Void) async {
                var best = Double.infinity
                for _ in 0..<runs {
                    await setUp()
                    if draws { await draw() }
                    let clock = ContinuousClock()
                    let start = clock.now
                    await step()
                    if draws { await draw() }
                    let elapsed = clock.now - start
                    best = min(best, Double(elapsed.components.seconds) * 1000 + Double(elapsed.components.attoseconds) / 1e15)
                }
                if best > limit { failures += 1 }
                print(String(format: "%@ %@: %.0f ms (limit %.0f)", best <= limit ? "PASS" : "FAIL", name, best, limit))
            }

            await time("open the vault", limit: 1000) { model.openVault(URL(fileURLWithPath: path), remember: false) }
            let notes = model.topics.reduce(0) { $0 + $1.notes.count }
            print("PERF vault: \(model.topics.count) topics, \(notes) notes")
            await time("expand every topic", limit: 300, runs: 3, setUp: {
                for topic in model.topics { model.setExpanded(topic.id, false) }
            }) {
                for topic in model.topics { model.setExpanded(topic.id, true) }
            }
            // Topic 05: not the board opening the vault already shows.
            guard model.topics.count > 5, let note = model.topics[5].notes.dropFirst(50).first else { return }
            let topic = model.topics[5]
            await time("show a 60-tile Links board", limit: 150, runs: 3, setUp: { model.selection = .links(model.topics[6].id) }) {
                model.selection = .links(topic.id)
            }
            await time("show a note in the editor", limit: 300) {
                model.selection = .note(topic.id, note.id)
                for _ in 0..<300 where await model.editor.evaluate("lattice.getText()") != note.body {
                    try? await Task.sleep(for: .milliseconds(5))
                }
            }
            await time("autosave after typing", limit: 100, draws: false) { model.saveNote(note.body + "\nTyped.", note: note.id, in: topic.id) }
            if let store = model.store {
                let other = topic.notes[10]
                let url = store.vault.noteURL(other.id, in: topic.id)
                try? (other.body + "\nChanged elsewhere.").write(to: url, atomically: true, encoding: .utf8)
                await time("reload a topic after an outside edit", limit: 100, draws: false) { _ = try? store.applyExternalChanges([url.path]) }
            }
            await time("first ⌘K search (builds the index)", limit: 150, draws: false) { _ = model.search("deploy") }
            await time("⌘K search", limit: 50, draws: false) { _ = model.search("needle-7-42") }
            await time("⌘K search, many matches", limit: 50, draws: false) { _ = model.search("meeting notes") }
            await time("open ⌘K with results", limit: 150, runs: 3, setUp: { model.closeSearch() }) {
                model.searchQuery = "deploy"
                model.isSearchPresented = true
            }
            model.closeSearch()
            // PERF_BOARD_LOOP=1: keep switching boards for a profiler to sample.
            if ProcessInfo.processInfo.environment["PERF_BOARD_LOOP"] == "1" {
                print("PERF looping boards")
                for i in 0..<60 {
                    model.selection = .links(model.topics[i % 2 == 0 ? 5 : 6].id)
                    await draw()
                }
            }
            print(failures == 0 ? "PERF PASS" : "PERF FAIL \(failures)")
            exitCode = failures == 0 ? 0 : 1
            SelfTest.finish(code: exitCode)
        }
    }

    /// Lets SwiftUI apply the change (it does so on a later pass of the main run loop), then draws.
    private static func draw() async {
        for _ in 0..<2 {
            await withCheckedContinuation { continuation in
                DispatchQueue.main.async { continuation.resume() }
            }
        }
        for window in NSApp.windows where window.isVisible {
            window.layoutIfNeeded()
            window.displayIfNeeded()
        }
    }
}
