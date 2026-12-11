import Foundation
import Testing
@testable import LatticeKit

/// Paths a FileWatcher reported, collected across threads.
private final class Collected: @unchecked Sendable {
    private let lock = NSLock()
    private var paths: [String] = []
    func add(_ new: [String]) { lock.withLock { paths += new } }
    var all: [String] { lock.withLock { paths } }
}

private func waitFor(_ condition: @Sendable () -> Bool) async throws {
    for _ in 0..<50 where !condition() {
        try await Task.sleep(for: .milliseconds(100))
    }
}

@Test func reportsFilesWrittenInTheFolder() async throws {
    let dir = FileManager.default.temporaryDirectory.appending(path: "LatticeWatch-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    let collected = Collected()
    let watcher = FileWatcher(root: dir, latency: 0.1) { collected.add($0) }
    watcher.start()
    defer { watcher.stop() }
    try await Task.sleep(for: .milliseconds(300))
    try "hello".write(to: dir.appending(path: "note.md"), atomically: false, encoding: .utf8)
    try await waitFor { collected.all.contains { $0.hasSuffix("/note.md") } }
    #expect(collected.all.contains { $0.hasSuffix("/note.md") })
}

@MainActor @Test func vaultFiltersItsOwnWritesFromWatcherEvents() async throws {
    let dir = FileManager.default.temporaryDirectory.appending(path: "LatticeWatch-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: dir.appending(path: "Lattice"), withIntermediateDirectories: true)
    let vault = Vault(root: dir)
    let collected = Collected()
    let watcher = FileWatcher(root: vault.root, latency: 0.1) { collected.add($0) }
    watcher.start()
    defer { watcher.stop() }
    try await Task.sleep(for: .milliseconds(300))
    try vault.writeNote("# Mine", note: "mine.md", in: "Lattice")
    _ = try vault.createNote(titled: "also mine", in: "Lattice")
    try "outside".write(to: vault.root.appending(path: "Lattice/outside.md"), atomically: true, encoding: .utf8)
    try await waitFor { collected.all.contains { $0.hasSuffix("/outside.md") } }
    let external = vault.externalChanges(collected.all)
    #expect(external.contains { $0.hasSuffix("/outside.md") })
    #expect(Set(external.map { ($0 as NSString).lastPathComponent }).isSubset(of: ["outside.md", "Lattice"]))
}
