# Lattice — Build Roadmap

Spec: `docs/superpowers/specs/2026-12-11-lattice-design.md`

The spec covers several pieces that can be built and tested on their own, so the work is split into milestones. Each milestone gets its own detailed plan, written when the one before it is done, so it can use what was learned (especially the look-and-feel decisions).

| # | Milestone | Delivers | Gate |
|---|---|---|---|
| **M1** | **Shell, release pipeline, and look-and-feel prototype** | The Lattice app with sample data you can click through: sidebar tree, Links and Files grids, tile editor, ⌘K search, Recently Deleted, welcome screen, note view mock-up. A release zip you run on the work Mac. | **You sign off on the look and feel** (docs/design/LOOK-AND-FEEL.md), **and** the release zip opens on the work Mac. Nothing after M1 starts until both pass. |
| M2 | Vault core (LatticeKit) | `TileFile` parser and serializer (byte-identical round-trip), `VaultStore` (topics, notes, `state.json` ordering), `FileWatcher` with self-write suppression. Pure logic, fully unit-tested. | Tests pass on `SampleVault/`. |
| M3 | Real vault: topics, notes, links | Choose a vault; sidebar, Links grid, and the tile editor read and write real files; drag to reorder topics, notes, and tiles; `FaviconService`. | Snapshots match the M1 sign-off. |
| M4 | Note editor | CodeMirror 6 bundle with live formatting, code highlighting, checklists, tables, images, `[[wiki-links]]`; `EditorBridge`; autosave; conflict copies. | **Second look sign-off: editor typography and live formatting.** |
| M5 | Files | `FileTileService`: copy vs. link over 50 MB, Quick Look thumbnails and preview, replace with newer version, missing-file handling. | Self-test passes with sample PDF/DOCX files. |
| M6 | Search and deletion | `SearchIndex` behind ⌘K; `DeletionService` with ⌫, multi-select, undo/redo, Trash, Recently Deleted (30-day purge). | Self-test passes with every deletion path. |
| M7 | Hardening and 1.0 | Error banners, a missing vault, write failures, performance pass on a 2,000-note vault, release 1.0. | 1.0 runs on the work Mac with your real notes. |

M1's plan: `docs/superpowers/plans/2026-12-11-m1-shell-and-look.md`; each later milestone has its own plan next to it.

**Status (2026-12-11):** M1–M7 built and checked on the development Mac; look and editor signed off. 1.0.0 opened on the work Mac (M1's gate). 1.1.0 (add buttons at the sidebar's bottom), 1.2.0 (boxed board sections that light up on drag), 1.2.1 (section boxes visible on non-Retina screens), and 1.2.2 (section boxes as wide as their tiles) released. M7's gate, "runs there with your real notes", waits on the work Mac.
