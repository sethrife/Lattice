# Lattice look and feel — signed off

**Approved by:** the user, on 2026-12-11  ·  **Build:** v0.1.0 (8b03da4)

Later milestones must match this. Changing anything here needs the user's OK.

## Window
- Two panes: expandable topic tree | detail. Sidebar width 200–360 (ideal 240).
- Sidebar icons: topic `square.stack`, Links `pin`, Files `folder`, note `doc.text`, Recently Deleted `trash` with a count badge.
- Add buttons, icon only, at the sidebar's bottom: **New Topic** (`rectangle.stack.badge.plus`) always; **New Note** (`doc.badge.plus`) and **Add Link** (`link.badge.plus`, opens the Add Link box on the topic's Links board) beside it only while a topic is selected. Borderless, large image scale, hover help names the shortcut. An empty vault shows "No Topics Yet" with a **New Topic** button.
- App icon: four white rounded tiles joined by a cross of bars, on a blue-teal gradient (`Icon/AppIcon.icon`).
- Accent: `ThemeStore.defaultID` = `system` (follows the Mac), changeable in Settings → Appearance.

## Tiles (`TileMetrics`)
| Size | Width × height | Icon | Radius | Shows |
|---|---|---|---|---|
| Small | 168 × 40 | 20 | 12 | icon + title |
| Medium | 176 × 112 | 32 | 16 | icon, title, host/file name |
| Large | 240 × 152 | 44 | 16 | + description (2 lines) |
- Card: `.background.secondary`; colored tiles tint 16 %, border 36 %; hover scales 1.02 with a soft shadow; search highlight is a 2 pt accent border.
- Icons: letter on the tile color (until a favicon is cached, M3), emoji, SF Symbol on the tile color; files show a Quick Look thumbnail (radius 8 % of the icon, 0.5 pt separator hairline, M5) or else the system file-type icon. Linked files get a `link.circle.fill` badge; a missing file gets a multicolor `exclamationmark.triangle.fill` badge, a 50 % icon, and the subtitle "Can't find file".
- Sections: `.headline` secondary heading above a box holding the section's tiles, as wide as its widest row (not the window): tertiary system fill (5%) with a 1 pt tertiary-label line (26%), so it shows on a non-Retina screen, 12 pt padding, corners concentric with the tiles (tile radius + 12). An empty section's box is one tile wide and says "Drag links here" (or files). While a drag is anywhere over a section's row, its box gets a 2 pt accent border and a light accent wash. 8 pt from heading to box, 32 pt between sections, 12 pt between tiles.

## Panels
- Tile editor: popover, grouped form, 360 wide; changes apply live.
- ⌘K: Liquid Glass panel 560 wide, 72 pt from the top, results grouped Notes / Links / Files.
- Recently Deleted: list with icon, title, subtitle, "Topic › Section", relative date.

## Notes editor — signed off 2026-12-11 (M4, build 85255d7 + e195314)
- CodeMirror 6 in `Resources/Editor/editor.html` (CSS) and `editor/src/` (behavior). Body 13 pt system font, line height 1.6; text column max 720, 32 pt side margins, 24 pt top.
- Headings: H1 26 pt bold, H2 17 pt bold, H3 15 pt semibold, H4–6 13 pt semibold.
- Live formatting: Markdown symbols hidden away from the cursor's line; on it they show in the tertiary label color. An unfocused note shows no symbols.
- Checklists: 13 pt rounded box; done = accent fill with a white check, text struck through and secondary; rows 27 pt apart.
- Code: SF Mono 12 pt on a 6 % label fill, radius 8; fences hidden away from the cursor; Xcode default syntax colors (light and dark).
- Tables: full column width, 1 pt separator outline, radius 8, header row semibold with a separator under it, no cell borders.
- Links and resolved wiki-links in the accent color; unresolved wiki-links at 60 % with a dotted underline. Quotes: 3 pt separator bar, secondary text. Images inline, radius 8, max 480 pt tall.
- Screenshots: `note-*` and `note-editing-*` in `approved/`.

## Work Mac check
- 2026-12-12: 1.0.0 opens on the work Mac (macOS 26.7.3). Open Anyway asks for an administrator password there, so the Terminal step (`xattr -dr com.apple.quarantine`) is the way in; the install steps and release notes say so.
- 2026-12-12: on the work Mac, 1.2.0's section line (10% separator) didn't show; 1.2.1 adds the fill and the 26% line.
- 2026-12-13: on the work Mac, 1.2.1's boxes show. 1.2.2 makes each box as wide as its tiles, at the user's request.
- Pending: 1.2.2 with real notes on the work Mac.

## Approved screenshots
`docs/design/approved/` — one light and one dark PNG per screen.
