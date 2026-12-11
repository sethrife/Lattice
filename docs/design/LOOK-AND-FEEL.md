# Lattice look and feel — signed off

**Approved by:** the user, on 2026-12-11  ·  **Build:** v0.1.0 (8b03da4)

Later milestones must match this. Changing anything here needs the user's OK.

## Window
- Two panes: expandable topic tree | detail. Sidebar width 200–360 (ideal 240).
- Sidebar icons: topic `square.stack`, Links `pin`, Files `folder`, note `doc.text`, Recently Deleted `trash` with a count badge.
- App icon: four white rounded tiles joined by a cross of bars, on a blue-teal gradient (`Icon/AppIcon.icon`).
- Accent: `ThemeStore.defaultID` = `system` (follows the Mac), changeable in Settings → Appearance.

## Tiles (`TileMetrics`)
| Size | Width × height | Icon | Radius | Shows |
|---|---|---|---|---|
| Small | 168 × 40 | 20 | 12 | icon + title |
| Medium | 176 × 112 | 32 | 16 | icon, title, host/file name |
| Large | 240 × 152 | 44 | 16 | + description (2 lines) |
- Card: `.background.secondary`; colored tiles tint 16 %, border 36 %; hover scales 1.02 with a soft shadow; search highlight is a 2 pt accent border.
- Icons: letter on the tile color (no favicon yet), emoji, SF Symbol on the tile color, or the system file-type icon; linked files get a `link.circle.fill` badge.
- Sections: `.headline` secondary heading, 32 pt between sections, 12 pt between tiles.

## Panels
- Tile editor: popover, grouped form, 360 wide; changes apply live.
- ⌘K: Liquid Glass panel 560 wide, 72 pt from the top, results grouped Notes / Links / Files.
- Recently Deleted: list with icon, title, subtitle, "Topic › Section", relative date.

## Notes (target for the M4 editor)
- Text column max 720, 32 pt side margins; H1 `.largeTitle` bold, H2 `.title2` bold, H3 `.title3` semibold.
- Checklists: accent `checkmark.square.fill`, done items struck through and secondary. Code: monospaced callout on a quaternary fill, radius 8. Wiki-links in the accent color.

## Work Mac check
- Pending: run `dist/Lattice-0.1.0.zip` on the work Mac (macOS 26.7.3) after the repo is pushed and v0.1.0 is published. Locally, a simulated download is blocked by Gatekeeper as expected and runs after approval.

## Approved screenshots
`docs/design/approved/` — one light and one dark PNG per screen.
