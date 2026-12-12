# M4 — Note Editor (as built)

> Executed inline. Decisions and checks; the code is in the files named.

**Goal:** notes open in a CodeMirror 6 editor with Obsidian-style live formatting, autosave, wiki-links, pasted images, and safe handling of outside edits.

## Pieces
- `editor/` — JS source (`src/main.js`, `src/livepreview.js`, `src/logic.js`) and Node tests (`npm test`). `npm run build` writes `Resources/Editor/editor.js`, which is committed so app builds never need Node. `Resources/Editor/editor.html` holds the page and its CSS.
- `Sources/Lattice/Notes/EditorController.swift` — one long-lived WKWebView; `lattice://app/…` serves the page from the app bundle, `lattice://vault/…` serves note images from the vault (nothing outside either). Autosave 500 ms after the last change, and at once on leaving a note, renaming or moving it, opening another vault, or quitting.
- `VaultStore.saveNote`, `saveConflictCopy`, `saveAsset`; `Vault.writeAsset` (`<Topic>/assets/`, " 2" on clashes).

## Decisions
| Question | Decision |
|---|---|
| Live formatting | Symbols hide away from the cursor's line only while the editor has focus, so an unfocused note reads clean. |
| Tables | Rendered as a table (block widget) unless the cursor is in it; clicking a table shows its Markdown. |
| Code fences | Hidden and shrunk to padding away from the cursor; dimmed on its line. Syntax colors follow Xcode's default light and dark themes. |
| Links | Click opens; on the cursor's line it takes ⌘-click so the text stays editable. Wiki-links prefer the current topic; a missing one asks to create the note there. |
| Outside edit, nothing unsaved | The editor takes the new text and keeps the cursor near where it was. |
| Outside edit with unsaved typing | Ours is saved; theirs becomes `<title> (conflict).md`; an alert says so (a banner in M7). |
| Editor crash | Save, reload the page, alert. |
| ⌘Z, ⌘⌫ in the editor | CodeMirror's own (text undo, delete to line start). |

## Checks
- `cd editor && npm test`: checklist toggling, wiki-link parsing and autocomplete, image paste message, table parsing.
- Self-test (31): showing a note, autosave timing, save on leaving, wiki-link open and create, pasted image, outside edit reload, conflict copy.
- Snapshots `note` and `note-editing` (cursor on line 3) for the **second look sign-off**.
