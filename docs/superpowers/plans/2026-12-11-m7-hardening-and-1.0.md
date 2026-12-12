# M7 — Hardening and 1.0 Implementation Plan

> Executed inline. Decisions and checks; the code is in the files named.

**Goal:** Lattice handles failures without losing anything, stays fast on a 2,000-note vault, and ships as 1.0.

## Decisions
| Question | Decision |
|---|---|
| Errors | One banner at the top of the window (spec §7) replaces error alerts: what failed, why, **Retry** when the failed step can run again, and a close button. Questions that need an answer stay alerts. |
| Note can't be saved | The typed text stays in the editor and is retried on the next change or with Retry. Quitting with unsaved text asks first. |
| Vault moved while open | Lattice keeps a bookmark of the open vault; when the folder moves, it reopens at the new place. Deleted or unreachable: the "Can't Find Your Vault" screen. The watcher watches the root itself (`WatchRoot`). |
| Vault unreadable at launch | The same screen, with the reason. |
| Speed | `tools/perf.sh` builds a 2,000-note vault (20 topics, links and files) and runs `--perf`, which times opening, expanding every topic, showing a note, autosave, an outside edit, and search. Limits: open < 1 s, everything else < 100 ms. |
| 1.0 | Version 1.0.0; `scripts/release.sh` (no `--publish`) builds the universal zip; the self-test runs from the unzipped app; release notes in `docs/RELEASE-NOTES-1.0.md` for you to paste when you publish. |

## Checks
- Self-test: save failure (read-only folder) keeps the text and shows a banner; Retry saves it; the vault moved while open reopens; the vault deleted shows the locate screen.
- `tools/perf.sh` prints PASS per timing.
- Every snapshot compared with `docs/design/approved/`.
