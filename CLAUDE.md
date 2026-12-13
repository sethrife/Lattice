# Lattice

A native macOS app (SwiftUI, macOS 26+) for work notes, links, and files, stored as plain files in a vault folder.
Spec: `docs/superpowers/specs/2026-12-11-lattice-design.md`. Roadmap: `docs/superpowers/plans/2026-12-11-lattice-roadmap.md`.
**Status:** 1.2.2 released (M1–M7, plus add buttons at the sidebar's bottom and boxed board sections that fit their tiles). 1.0.0 opens on the work Mac; waiting on the check with real notes. Real vault (`VaultStore`, deletion in `VaultStore+Deletion.swift`), CodeMirror note editor (`editor/` → `Resources/Editor`, hosted by `Notes/EditorController.swift`), errors in the banner (`BannerView.swift`). Snapshot and self-test runs use temp copies of `SampleVault/` (`APP_SAMPLE_VAULT`, set by the tools scripts, which also keep your own app settings) and a temp Trash; `APP_VAULT=<dir>` opens any folder without remembering it. Speed: `tools/perf.sh`.

## Layout

- `Sources/Lattice/` the app. `App.swift` has the window and menus; `Models.swift` has `AppModel`.
- `Sources/LatticeKit/` value types and logic with no SwiftUI. Tests in `Tests/LatticeKitTests/`.
- `editor/` the note editor's JS source. After changing it: `cd editor && npm test && npm run build` (writes `Resources/Editor/editor.js`, committed).
- `Package.swift` a Swift package. There is no Xcode project.
- `build.sh` builds, signs, and installs `~/Applications/Lattice.app`. `scripts/release.sh` makes the release zip.
- `Icon/AppIcon.icon` the app icon (Icon Composer). `tools/icon_review.sh` renders every look.
- `docs/design/LOOK-AND-FEEL.md` the signed-off look. Don't change what it fixes without asking the user.

## Build and check

- Build and install: `./build.sh`. Add `--open` to restart the app with the new build. Fix every warning.
- Unit tests: `swift test --scratch-path ~/Library/Developer/Lattice/test-build`.
- Self-test: `tools/selftest.sh`. Exit 0 when every check passes. Add a check to `SelfTest.swift` (or a `SelfTest*.swift` file) for new model logic. A few checks need Lattice to be the active app and say SKIP otherwise.
- Speed: `tools/perf.sh` (2,000-note vault). Exit 0 when every step is within its limit.
- After every UI change: `tools/snap.sh`, then look at `/tmp/Lattice-shots/<screen>-light.png` and `-dark.png`. Add a `PrototypeScreen` case for a new screen.
- Grid: `tools/grid-lint.sh` and `swift tools/check-layout.swift /tmp/Lattice-shots/*-layout.json`. Both print PASS.
- A change is done when the build has no errors or warnings, tests, self-test, and grid checks pass, and you looked at the light and dark snapshots.

## Design rules

- Use Apple's controls and system styles. Only the accent color is custom: `UI/Theme.swift` (`ThemeStore.defaultID`). People change it, and light or dark mode, in Settings > Appearance.
- Views use `.tint`, `Palette.accent`, `Palette.accentText` (accent-colored text), and `Palette.onAccent` (text on an accent fill). Never hard-code colors, radii, or durations in views.
- Compare accents: add `APP_ACCENT=<id>` to the snapshot command.
- Spacing comes from `Space` in `UI/Grid.swift`, on a 4 pt grid. Mark custom pages and cards with `.gridArea` and `.gridProbe`.
- Windows open calm: `.noInitialFocus()` on every window and sheet (no focus ring or selected text on open), `.fitsContent()` on sheets and Settings tabs (no scroll bar with nothing to scroll). System scroll bars. Both in `UI/WindowBehavior.swift`.
- Settings: one tab per topic in `SettingsView.swift`, one grouped Form per tab. Add a case to `SettingsTab` for a new tab.
- Window chrome (title bar, toolbar, sidebar, menus, sheets) stays system. Buttons use system styles, like `.borderedProminent`.
- Colors: `.primary`, `.secondary`, `.tint`, and system colors. Never fixed grays or white for text.
- Every action has a menu bar item and a keyboard shortcut.
- `Label` for icon and text pairs. SF Symbols for icons.
- `ContentUnavailableView` for empty states.
- Liquid Glass belongs to floating controls only, never to content.

## Skills

The bama plugin has a skill for each step: `mac-design` (design rules),
`design-system` (accent and tokens), `layout-grid`, `ux-design`,
`swift-swiftui`, `os-integrations`, `performance`, `build-and-verify`,
`test-mac-app`, `app-icon`, `user-stories`, and `improve-loop`. Use them.

## Git

- Commit after each working change, with a message that says what the user can now do.
