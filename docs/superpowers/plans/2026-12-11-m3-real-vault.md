# M3 — Real Vault Implementation Plan

> Executed inline (cheapest path). To save tokens this plan gives decisions, APIs, and checks; the code is written once, in the source files.

**Goal:** Lattice opens a real vault folder: the sidebar, Links grid, Files grid, and tile editor read and write real files; topics, notes, tiles, and sections can be created, renamed, deleted, and reordered by dragging; links get real titles and favicons.

**Architecture:** A new `VaultStore` in LatticeKit (`@MainActor @Observable`) owns one `Vault`, the loaded `[Topic]`, and the `TileFile` behind every board, so tile IDs stay stable between edits. Every change goes through the store, which updates the file, writes it, and refreshes `topics`. `AppModel` keeps window state (selection, search, popovers) and forwards to the store. `FileWatcher` events reload only the topics they touch.

**Tech stack:** Swift 6, SwiftUI (macOS 26), Swift Testing, URLSession, ImageIO.

---

## Decisions

| Question | Decision |
|---|---|
| Where the vault is remembered | A file bookmark in `UserDefaults` (`vault.bookmark`). Not sandboxed, so a plain bookmark. Stale bookmarks are refreshed. |
| Vault gone at launch | The welcome screen in "Locate Vault" form. Never creates a vault silently. |
| Test and snapshot runs | `APP_SAMPLE_VAULT=<repo>/SampleVault`: every snapshot screen and the self-test open a fresh temp copy, so they write real files without touching the repo. |
| Tile identity | `TileFile` keeps its tiles' UUIDs. The store keeps each board's `TileFile` in memory, so an edit or drag never changes IDs. Reloading a topic after an outside change makes new IDs (open tile popovers close). |
| Drop position | Dropping on a topic, note, or tile puts the dragged item at that item's position. Dropping on a topic moves a dragged note into it (at the end). Dropping on a section's empty area puts the tile at its end. |
| Drag payload | `DragItem` (Codable, custom type `com.srife.lattice.item`, declared in `Info.plist.in`), so drags never leak text into other apps. |
| Delete a section | Its tiles move to the unnamed top section. No tile is lost. |
| Reorder sections | Context menu: Move Section Up / Down (`TileFile.moveSection`). |
| Delete a copied file's tile | Moves the file to the Trash (else the Files board re-adds it from `files/`). |
| Recently Deleted | Stays in memory until M6 (`deleted-tiles.md`). |
| Undo, ⌫, multi-select | M6. Context menus and menu items only in M3. |
| Add link | `+` popover (URL, Return adds), ⌘V on the board, or drop a URL from a browser. The tile is added at once with the host as its title; the page title replaces it when it arrives, if the title wasn't changed meanwhile. |
| Favicons | `FaviconService` (LatticeKit actor): HTML `<title>` and `<link rel=…icon…>`, else `/favicon.ico`, 5 s timeout, resized to 64 px PNG in `.lattice/favicons/<host>.png`. Failures retry next launch. Off in test runs. |
| Notes in M3 | Still shown read-only by `NoteMockView` (real file contents). M4 brings the editor. |
| Errors | One alert naming the file and the reason (`AppModel.alert`). M7 turns it into a banner. |

## Tasks

### Task 1: `TileFile.moveSection` and `Vault` additions (LatticeKit, TDD)

- `TileFile.moveSection(id:by:)`: moves a named section block (heading, its tiles and text lines) up or down one place among named sections. Blocks are joined with one blank line. Tests: moving Docs above Environments in the sample file; the top section never moves; text lines move with their section.
- `Vault.setExpanded(_:)` saves `state.expanded`. `Vault.trashFile(_ relativePath:, in:)` sends a topic file to the Trash. Tests for both.

### Task 2: `VaultStore` (LatticeKit, TDD)

`@MainActor @Observable public final class VaultStore`, `init(vault:) throws`:

- `topics`, `reload()`, `reload(topics:)`, `applyExternalChanges(_ paths:) -> Bool`: reloads only the topics named by changed paths, or everything when a topic folder itself changed.
- Topics: `createTopic(named:)`, `renameTopic(_:to:)`, `trashTopic(_:)`, `moveTopic(_:onto:)`.
- Notes: `createNote(titled:in:)`, `renameNote(_:in:to:)`, `trashNote(_:in:)`, `moveNote(_:from:to:onto:)` (onto a note, or nil for the end).
- Tiles: `updateTile`, `removeTile -> RemovedTile?` (trashes copied files), `restore(_:kind:in:)`, `addLink(_ url:, title:, in:) -> Tile.ID`, `moveTile(_:kind:in:toSection:onto:)`, `setDefaultSize`.
- Sections: `addSection`, `renameSection`, `removeSection` (tiles go to the top section), `moveSection(_:by:)`.
- `setExpanded(_:)`.

Tests use the temp SampleVault copy and assert on the files on disk: edit, delete, restore, add link, move tile within and between sections, section ops, note moves across topics, topic reorder, and reloading after an outside write.

### Task 3: `PageMeta` and `FaviconService` (LatticeKit, TDD for parsing)

- `PageMeta.parse(html:baseURL:) -> (title: String?, icons: [URL])`: title with entities decoded and whitespace collapsed; icons ordered apple-touch-icon, then icon, then `/favicon.ico`; relative hrefs resolved. Tests with sample HTML.
- `actor FaviconService(cacheDirectory:)`: `cachedIcon(host:) -> Data?`, `fetch(_ url:) async -> (title: String?, icon: Data?)`. Network not unit-tested.

### Task 4: App wiring

- `AppModel`: `store`, `openVault(_:)`, `chooseVault()` (NSOpenPanel), bookmark save and restore, `vaultMissing`, watcher, `alert`, forwarding methods, selection repair after reloads and renames, `favicons` (`FaviconCache`), `rename`/`newItem` sheets.
- Menus: Open Vault… ⌘O, New Note ⌘N, New Topic ⇧⌘N, Add Link… ⌘L, New Section ⌥⌘N, Rename… ⇧⌘R, Move to Trash ⌘⌫ (selected note or topic).
- Sidebar: drag topics and notes; context menus (New Note, Rename, Move to Trash, Show in Finder); confirmation before trashing a topic.
- Boards: drag tiles; section header menu (Rename, Move Up/Down, Delete Section); empty named sections show a drop area; Add Link popover; paste and URL drop; copied files open and Show in Finder works.
- Welcome: Choose Vault Folder… opens the panel; Locate Vault form.
- Settings › General: vault path, Change Vault…, Show in Finder.
- `TileIconView` shows cached favicons.
- Delete `SampleVault.swift`. Snapshot and SelfTest use `APP_SAMPLE_VAULT` temp copies. `tools/snap.sh` and `tools/selftest.sh` set it.

### Task 5: Self-test, snapshots, commit

- Self-test checks real files on disk: delete and restore a link, edit a tile, add a link, move a tile, create, rename, and move topics and notes, an outside write shows up live, search opens a note.
- New snapshot screens: `add-link` (popover), `vault-missing`. All screens compared with `docs/design/approved/`.
- Gate: tests, self-test, grid checks pass; no warnings; snapshots match the M1 look.
