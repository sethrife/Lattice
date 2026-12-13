# Lattice 1.2

Board sections are easier to see and to drop into.

## 1.2.2

- **Section boxes fit their tiles.** Each box is as wide as the tiles in it, not the whole window. An empty section's box is one tile wide. Dragging anywhere along a section's row still lights up its box.

## 1.2.1

- **Section boxes show on every screen.** They now have a soft gray fill and a darker outline. In 1.2.0 the thin line could disappear on a standard (non-Retina) monitor.

## What's new in 1.2

- **Every section has a box.** On the Links and Files boards, each section's tiles sit in a box under its heading, so an empty section still shows. It says "Drag links here" (or files).
- **The box lights up while you drag.** Drag a link from your browser, a file from Finder, or a tile from the board over a section: the whole box turns accent-colored, even over its tiles. Drop on a tile to put the new one in its place, or anywhere else in the box to add it at the end.

## Installing or updating

1. Quit Lattice if it's open. Unzip `Lattice-1.2.2.zip` and drag `Lattice.app` into your apps folder, like `~/Apps`, replacing the old one. Your notes live in your vault folder, so they're untouched.
2. Double-click it. macOS says it can't verify Lattice, because the app isn't notarized by Apple. Click **Done**, not Move to Trash.
3. Open **System Settings → Privacy & Security**, scroll down to "Lattice was blocked…", click **Open Anyway**, and confirm with your password.
4. If there's no **Open Anyway** button, or it asks for an administrator password you don't have (usual on a work Mac), run this in Terminal, then double-click Lattice again:

       xattr -dr com.apple.quarantine ~/Apps/Lattice.app

   This changes only your own copy of the app and needs no admin rights.

Requires macOS 26 or later. Universal (Apple silicon and Intel).
