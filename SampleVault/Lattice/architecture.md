# Architecture

A native SwiftUI shell with a bundled CodeMirror editor. See [[deploy-steps]].

- **VaultStore** owns the disk
- **TileFile** reads `_links.md` and `_files.md`
