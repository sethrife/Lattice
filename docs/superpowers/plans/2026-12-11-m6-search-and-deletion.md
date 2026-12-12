# M6 — Search and Deletion Implementation Plan

> Executed inline. Decisions, APIs, and checks; the code is in the files named.

**Goal:** ⌘K runs on a real index; notes, tiles, and topics delete with ⌫ (one item or several), undo and redo put everything back exactly, and Recently Deleted lives on disk for 30 days.

## Decisions
| Question | Decision |
|---|---|
| Index | `SearchIndex` (LatticeKit): titles, bodies, URLs, file names folded once (case, accents, width) and stored as UTF-8 bytes; matching is `memmem`. `refresh(topics)` reuses unchanged notes. Every query word must match. 2,000 notes: 3–5 ms per search. |
| Delete API | `VaultStore.delete([DeletionTarget]) -> Deletion` and `undo(Deletion) -> [problems]`. Redo deletes the same targets again. Tiles first, then notes, then topics. Failures are listed, not thrown. |
| Undo | Notes, copied files, and topics move back from the Trash to their old path; tiles go back to their section and position; topics get their place, note order, and expansion back. Nothing is overwritten: if the Trash was emptied or the path is taken, that item is skipped with a message. |
| Undo manager | The window's (`@Environment(\.undoManager)`), so Edit › Undo / Redo and ⌘Z / ⇧⌘Z work. In the note editor, ⌘Z stays the editor's. |
| Recently Deleted | `.lattice/deleted-tiles.md` (spec §5.0), newest first in the app, entries older than 30 days dropped when the vault opens. Restore to a topic that's gone asks which topic. |
| Selecting | Sidebar: ⌘-click / Shift-click notes (List selection as a set). Tiles: click opens; ⌘-click toggles, Shift-click selects a range, Esc or a click on empty space clears. Selected tiles get the accent border and a light accent fill. |
| ⌫ | Sidebar: `onDeleteCommand`. Boards: the app's key monitor (when no text field or editor has focus). Edit › Delete (⌘⌫) does the same. One item: no question. Several: one alert naming the count. A topic: always asks. |

## Checks
- Unit (LatticeKit): byte-identical undo of a note and of a five-item delete, Trash emptied / path taken, topic undo with order, `deleted-tiles.md` round trip, 30-day purge, restore to another topic, search words, accents, and index reuse.
- Self-test: ⌫ on selected tiles and notes, confirmation for several, ⌘Z / ⇧⌘Z through the window's undo manager, Recently Deleted restore, search through the model's index.
