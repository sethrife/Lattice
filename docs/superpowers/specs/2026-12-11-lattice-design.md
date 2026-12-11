# Lattice — Design Spec

**Date:** 2026-12-11
**Status:** Draft for review

## 1. Purpose

Lattice is a personal macOS app for organizing work notes (Markdown), bookmarks (links), and documents (files), used on a work Mac where Obsidian is blocked. It runs as a downloadable app from any folder without admin rights. All data is plain files in a user-chosen folder (the "vault"), so it stays readable in Obsidian or any text editor.

## 2. Constraints

- **Platform:** macOS 26 and later only (work Mac runs 26.7.3). Apple Silicon and Intel (universal build).
- **No admin rights:** the app must run from any folder (e.g. `~/Apps/`), with no installer, no privileged helpers, and no system extensions.
- **Offline-first:** no network calls except fetching link titles and favicons. The editor is bundled; nothing is loaded from a CDN.
- **Not sandboxed:** distributed outside the App Store, so it can open files anywhere the user can (needed for linked files).
- **No lock-in:** files on disk are the only source of truth. The `.lattice/` folder only holds caches, UI state, and Recently Deleted; deleting it loses only ordering, caches, and the Recently Deleted list.

## 3. Scope

### In scope (v1)

1. **Vault:** on first launch, the user picks a folder; Lattice remembers it (a file bookmark, so it survives the folder being renamed or moved). Settings has "Change vault…".
2. **Topics:** each top-level folder in the vault is a topic. The list is flat. Create, rename, delete (moves the folder to the Trash after confirmation), and drag to reorder (order stored in `.lattice/state.json`; new topics are added at the end).
3. **Notes:** each `.md` file in a topic folder (except `_links.md` and `_files.md`) is a note, belonging to exactly one topic. Create, rename, delete (to the Trash), drag to reorder within a topic, and drag onto another topic to move it. Note order per topic is stored in `.lattice/state.json`. New notes, and notes created outside the app, are added at the end. Notes that have never been ordered appear in name order.
4. **Sidebar:** an expandable tree. Each topic expands to show two pinned items, **📌 Links** and **📁 Files**, then its notes in their saved order. Selecting an item shows it in the right-hand pane. It's a two-pane window.
5. **Editor:** CodeMirror 6 with live formatting (Obsidian-style: Markdown symbols are hidden or dimmed outside the cursor's line). Supports:
   - Code blocks with syntax highlighting
   - Clickable checklists (`- [ ]` / `- [x]`)
   - Images: paste or drag in → saved to `<Topic>/assets/` and referenced with a relative path, then shown inline
   - Tables shown as tables, editable as Markdown
   - `[[wiki-links]]`: autocomplete on note titles across the vault; clicking a wiki-link opens the target (when the cursor is inside the link, it's shown as raw text for editing). A link to a missing note is shown as "unresolved", and clicking it offers to create the note in the current topic.
   - Saves automatically (debounced, about 500 ms after the last keystroke, and on switching notes or quitting).
6. **Links:** each topic has one `_links.md` file, shown as a tile grid (see §5).
   - Sections are shown as headings. Links before the first heading go in an unnamed top section.
   - Tile properties: title, URL, icon (automatic favicon / custom image / emoji / SF Symbol), color, size (small/medium/large; topic default from frontmatter, per-tile override), description.
   - Clicking a tile opens the URL in the default browser. A context menu offers Edit, Copy URL, Delete.
   - Drag to reorder within or between sections, and add, rename, delete, and reorder sections.
   - Adding a link: paste or type a URL → title and favicon fetched automatically; the user can edit them.
7. **Files:** each topic has one `_files.md` file, shown as a tile grid that works like Links (sections, drag to reorder, the same tile properties). Format in §5.1.
   - **Adding:** drag files onto the grid, or "Add file…". Files up to 50 MB are **copied** into `<Topic>/files/`; the original is untouched. For a file over 50 MB, Lattice asks: **Copy into vault** or **Link to original**.
   - **Linked files** point to the original location and show a small link badge. Lattice keeps a macOS bookmark for each so it can still find the file if it's moved, and updates the path in `_files.md` when that happens.
   - **Tile icon:** a Quick Look thumbnail (e.g. the first page of a PDF or Word document) by default; the icon can be overridden like a link's.
   - **Click** opens the file in its default app. **Space** shows a Quick Look preview.
   - **Context menu:** Edit, Show in Finder, Replace with newer version… (copied files only), Rename, Delete. Delete moves a copied file to the Trash; for a linked file it only removes the tile.
   - **Files added outside the app:** files placed in `files/` that `_files.md` doesn't list appear in the unnamed top section, and are added to `_files.md` the next time Lattice writes it.
   - **Name collisions:** a second `runbook.pdf` is stored as `runbook 2.pdf`.
8. **Deleting:** notes, link tiles, and file tiles can each be deleted.
   - **How:** the context menu's Delete, or select and press ⌫. ⌘-click / Shift-click selects several notes (in the sidebar) or several tiles (in a grid) to delete together.
   - **Confirmation:** none for a single item. A confirmation names the count when deleting several items at once, and the topic when deleting a topic.
   - **Undo:** ⌘Z restores deleted items (⇧⌘Z redoes), several levels deep, for the current session. A note or copied file is put back from the Trash at its original path. A link or file tile is reinserted at its original section and position, with all its properties. When the note editor has focus, ⌘Z is the editor's own text undo instead.
   - **Where deleted things go:** notes, copied files, and topics (the whole folder) go to the macOS Trash. Link tiles and linked-file tiles aren't files, so they're removed from `_links.md` / `_files.md` and saved to **Recently Deleted** instead; a linked file's original is never touched.
   - **Recently Deleted:** opened from the Edit menu or a 🗑 item at the bottom of the sidebar. It lists deleted link and linked-file tiles, newest first, each with its title, URL or path, original topic and section, and date deleted. **Restore** (one or several) puts a tile back at the end of its original section, or the topic's unnamed top section if that section no longer exists; if the topic is gone, Lattice asks which topic to restore it to. **Delete Permanently** removes entries. Entries older than 30 days are removed automatically at launch.
9. **Global search (⌘K):** one panel that searches note titles, note bodies, link titles, link URLs, and file titles and filenames across all topics. Results are grouped by type, navigated with the arrow keys, and Enter opens the note, or opens the link's or file's tile grid with that tile highlighted. ⌘Enter on a link or file result opens it directly.
10. **External changes:** edits made in other apps are picked up live (see §6).
11. **Releases:** a script builds a universal `Lattice.app`, signs it (ad-hoc by default; Developer ID + notarization if configured), zips it, and publishes it as a GitHub Release.

### Out of scope (v1)

Nested topics; notes in more than one topic; a quick-capture global hotkey; filtering within a topic; recent/pinned notes; sync (the user may sync the vault folder with any tool); auto-update; Windows; a three-pane layout.

## 4. Disk layout

```
MyVault/
  Lattice/                  ← topic
    _links.md               ← Links grid for this topic
    _files.md               ← Files grid for this topic
    files/                  ← copied files
      runbook.pdf
      Q4 roadmap.docx
    deploy-steps.md         ← note
    assets/                 ← images pasted into this topic's notes
      2026-12-11-143022.png
  Onboarding/
    _links.md
  .lattice/                 ← app-managed, safe to delete
    state.json              ← topic order, note order per topic, expanded topics, window state
    favicons/               ← cached favicons, keyed by host
    thumbnails/             ← cached Quick Look thumbnails
    bookmarks.json          ← macOS bookmarks for linked files, keyed by path
    deleted-tiles.md        ← Recently Deleted: removed link / linked-file tiles (30 days)
    icons/                  ← user-supplied custom tile images
```

Rules:
- Folders whose names start with `.`, and `assets/` and `files/` folders, are not topics or notes.
- `_links.md` and `_files.md` are created lazily the first time a link or file is added to a topic. Until then, the grid is empty with an "Add link" / "Add file" prompt.
- Files that aren't Markdown directly inside a topic folder are ignored by the UI and left untouched. (Only files in `files/` become file tiles.)

## 5. `_links.md` format

```markdown
---
lattice: links
tileSize: medium
---

- [Team wiki](https://wiki.corp/team)

## Environments
- [Dev](https://dev.lattice.corp) <!-- lattice: color=green -->
- [Test](https://test.lattice.corp) <!-- lattice: color=yellow -->
- [Prod](https://lattice.corp) <!-- lattice: color=red size=large desc="careful!" -->

## Docs
- [Spec](https://wiki.corp/lattice-spec) <!-- lattice: icon=emoji:📘 -->
```

- **Frontmatter:** `lattice: links` (marker), `tileSize: small|medium|large` (topic default, `medium` if missing).
- **Section:** a `## ` heading. Other heading levels are kept as-is in the file and treated as plain text lines.
- **Tile:** a list item `- [Title](URL)`, optionally followed by a single `<!-- lattice: key=value ... -->` comment.
  - Keys: `color` (named: red, orange, yellow, green, mint, teal, blue, indigo, purple, pink, gray; or `#RRGGBB`), `size` (small|medium|large), `desc` (double-quoted, `\"` escapes a quote), `icon` (`auto` (default) | `emoji:<char>` | `symbol:<sf-symbol-name>` | `file:<name in .lattice/icons/>`).
  - Unknown keys are kept and written back unchanged.
- **Lines that don't parse** (plain text, a bare URL, other Markdown) are kept in their position. A bare URL line or a `- <url>` line is shown as a tile titled with its host. Any other line is kept in the file but not shown.
- **Round-trip guarantee:** reading and then writing a file Lattice didn't change gives identical bytes. Edits rewrite only the lines affected.

### 5.0 `deleted-tiles.md` format

The same tile line format, grouped by deletion, so the file stays readable by hand:

```markdown
## 2026-12-11T14:30:22 · Lattice › Environments
- [Prod](https://lattice.corp) <!-- lattice: color=red size=large desc="careful!" -->
```

The heading holds the deletion timestamp, original topic, and original section. One deletion of several tiles produces one heading with several lines.

### 5.1 `_files.md` format

The same format and rules as `_links.md`, with frontmatter `lattice: files`. The link target is either a relative path into `files/` (copied) or a `file://` URL (linked):

```markdown
---
lattice: files
tileSize: medium
---

## Runbooks
- [Runbook](files/runbook.pdf) <!-- lattice: color=red desc="on-call" -->

## Planning
- [Q4 roadmap](files/Q4%20roadmap.docx)
- [All-hands recording](file:///Users/me/Movies/all-hands.mov) <!-- lattice: linked -->
```

- `linked` is a key with no value that marks a linked file. Paths are URL-encoded, so Obsidian treats copied files as working attachment links.

## 6. Architecture

Native SwiftUI app (Swift 6, strict concurrency) with an embedded web view hosting a bundled CodeMirror 6 editor.

| Component | Responsibility | Depends on |
|---|---|---|
| **VaultStore** | Single owner of disk I/O: lists topics and notes (applying saved order from `state.json`, which it updates when items are renamed, moved, or deleted); create, rename, move, trash; read and write file contents. Publishes the vault model to the UI. Holds the paths it wrote recently so the watcher can ignore them. | FileManager |
| **FileWatcher** | FSEvents stream on the vault root; debounces and tells VaultStore which paths changed. | FSEvents |
| **TileFile** | Pure parser/serializer for `_links.md` and `_files.md` (§5, §5.1). No I/O. | Nothing |
| **FileTileService** | Adds files (copy, or link over 50 MB after asking), replaces copies, resolves linked files through bookmarks and repairs moved paths, generates and caches Quick Look thumbnails, and opens files or shows Quick Look. | VaultStore, QuickLook, bookmarks |
| **FaviconService** | For a URL: fetches the HTML `<title>` and favicon (`<link rel=icon>`, then `/favicon.ico`), resizes, and caches in `.lattice/favicons/<host>.png`. Times out after 5 s. On failure: a letter icon, with retry on the next launch. | URLSession, cache dir |
| **EditorBridge** | Hosts `WKWebView`, loads the bundled editor from the app bundle, and passes messages: `load(text, noteId)`, `changed(text)`, `openWikiLink(title)`, `pasteImage(data) → relativePath`, `noteTitles()` for autocomplete. | WebKit, VaultStore |
| **Editor (JS)** | CodeMirror 6 + live-preview, language highlighting, checklist, table, image, and wiki-link extensions. Built with a JS bundler from `editor/` in the repo into one file copied into the app bundle. | Build time only |
| **SearchIndex** | In-memory index (lower-cased tokens + substring fallback) of note titles and bodies, link titles and URLs, and file titles and filenames. Built at launch; updated on VaultStore changes. | VaultStore |
| **DeletionService** | Deletes one or many notes, tiles, or topics as a single undoable action; records Trash locations and tile positions; registers undo/redo with the window's undo manager. Writes removed link and linked-file tiles to `deleted-tiles.md`, restores and purges entries (30 days). | VaultStore, TileFile |
| **UI** | Sidebar tree, note pane, Links and Files grids, Recently Deleted view, tile editor popover, ⌘K search panel, settings, onboarding (pick vault). | All of the above |

### Data flow

- **Typing:** Editor → `changed` → EditorBridge → VaultStore writes (debounced) → SearchIndex updates.
- **Tile edit:** UI → TileFile updates the model and serializes → VaultStore writes `_links.md` or `_files.md`.
- **Add file:** drop → FileTileService checks the size (asks if over 50 MB) → copies into `files/` or records a bookmark → TileFile adds the tile → VaultStore writes `_files.md`.
- **Outside edit:** FileWatcher → VaultStore reloads the changed paths → UI and SearchIndex refresh. If the changed file is the open note:
  - no unsaved changes → reload the editor in place, keeping the cursor where possible;
  - unsaved changes → keep the in-app version, save it, and write the outside version to `<name> (conflict).md` alongside, with a banner saying so.

## 7. Error handling

- **Vault missing or unreadable:** a "Locate vault…" screen. Lattice never silently creates a new vault.
- **Write failure:** a persistent banner naming the file. Content stays in memory and the write is retried on the next change or via a "Retry" button.
- **Favicon/title fetch failure:** a letter icon on the tile color (gray by default); the tile works normally.
- **Malformed `_links.md` / `_files.md`:** handled by the preserve rules in §5; never data loss.
- **Missing file:** if a copied file was deleted outside the app, or a linked file can't be found even through its bookmark, the tile shows "missing" with **Locate…** (linked) or **Remove** (both).
- **Copy failure** (disk full, unreadable file): nothing is added and an error names the file.
- **Deletes:** always to the macOS Trash (`FileManager.trashItem`). Lattice records each item's location in the Trash for undo.
- **Undo can't restore** (the Trash was emptied, or something now exists at the original path): the undo is skipped with a message saying why. Nothing is overwritten.
- **Name collisions:** a " 2" (" 3", …) suffix is added. Characters invalid in file names (`/`, `:`) are replaced with `-`, and the UI says what changed.
- **Editor web view crash:** reload the editor with the last saved text and show a banner.

## 8. Testing

- **Unit tests (Swift Testing):** TileFile (parse, serialize, byte-identical round-trip, preserving unknown keys and lines, edge cases), VaultStore against temporary folders (create, rename, move, trash, collisions), FileTileService (copy vs. link at the 50 MB threshold, collisions, finding a moved linked file), SearchIndex, FileWatcher's self-write suppression, DeletionService (delete → undo restores identical bytes and positions; multi-delete is one undo step; undo after the Trash was emptied fails safely; deleted tiles land in `deleted-tiles.md` and restore to the right place, including when the section or topic no longer exists; 30-day purge).
- **Editor tests (JS):** checklist toggling, wiki-link autocomplete, and image paste message shape.
- **Snapshot checks:** each screen in light and dark mode, rendered from a sample vault after UI changes.
- **Sample vault:** `SampleVault/` in the repo with realistic topics, notes, images, wiki-links, `_links.md` and `_files.md` files (including malformed lines), and sample PDF/DOCX files.

## 9. Distribution

- `scripts/release.sh` builds a universal Release build, signs it, zips `Lattice.app`, and creates a GitHub Release (via `gh`) tagged with the version.
- **Signing modes** (one config value):
  - `adhoc` (default): `codesign --sign -`. On the work Mac: unzip to `~/Apps/`, then right-click → Open, or System Settings → Privacy & Security → "Open Anyway", once.
  - `developer-id`: Developer ID signing + `notarytool` notarization + stapling. Opens normally. Needs a paid Apple Developer account.
- **First milestone checkpoint:** ship a minimal ad-hoc-signed build and confirm it launches on the work Mac before building features. If it's blocked, decide on a Developer account then.
- **Updates:** the user replaces the app with the new version. The vault is unaffected.

## 10. Future (not v1)

Nested topics; quick-capture hotkey; filtering within a topic; recent/pinned notes; auto-update (Sparkle, needs Developer ID); multiple topics per note; three-pane layout option.

### AI features (next major version)

Actions like "Summarize this file", "Summarize this note", or "Ask about this topic". Notes for when this is designed:
- **Where inference runs matters for work data.** Options include on-device models (Apple's Foundation Models framework on macOS 26: no network, nothing leaves the Mac) or a cloud model such as Claude (stronger results, but content is sent off the machine, so it may need employer approval and an API key). Decide per company policy; possibly support both.
- **Text extraction** will be needed for file tiles: PDFKit for PDFs, plus a converter for Word documents.
- **v1 doesn't need to change for this:** VaultStore already gives access to note and file contents, and actions can be added to the existing context menus and ⌘K panel.
