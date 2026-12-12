# Lattice 1.0

Lattice keeps your work notes, links, and files as plain files in a folder you choose, so they stay readable in any text editor (or Obsidian). It runs from any folder, with no admin rights.

## Installing

1. Unzip `Lattice-1.0.0.zip` and drag `Lattice.app` into a folder of your own, like `~/Apps`.
2. Double-click it. macOS says it can't verify Lattice, because the app isn't notarized by Apple. Click **Done**, not Move to Trash.
3. Open **System Settings → Privacy & Security**, scroll down to "Lattice was blocked…", click **Open Anyway**, and confirm with your password.
4. If there's no **Open Anyway** button, or it asks for an admin password you don't have, run this in Terminal, then double-click Lattice again:

       xattr -dr com.apple.quarantine ~/Apps/Lattice.app

   This changes only your own copy of the app and needs no admin rights.

## What's in 1.0

- **Topics** in an expandable sidebar. Each holds 📌 Links, 📁 Files, and its notes. Drag to reorder topics and notes, or drop a note on another topic to move it.
- **Notes** in a live-formatting Markdown editor: headings, checklists you can click, code with syntax colors, tables, images (paste or drag them in), and `[[wiki-links]]` with autocomplete. Saves as you type.
- **Links** as tiles in sections: color, size, emoji or symbol icons, real page titles and favicons. Click opens your default browser. Add with **+**, ⌘L, or by dragging a link from the browser.
- **Files** as tiles with Quick Look thumbnails. Drag files in: up to 50 MB they're copied into the vault; bigger ones can be linked instead, and Lattice finds them if they move. Space shows Quick Look.
- **Search everything** with ⌘K: notes, links, and files.
- **Delete safely**: ⌫ on one item or several, ⌘Z to undo. Notes and files go to the Trash; links go to Recently Deleted for 30 days.
- **Plays well with other apps**: changes made in another editor show up live; if both change a note, nothing is lost (a "(conflict)" copy keeps the other version).

## Good to know

- Everything lives in your vault folder. Lattice's own settings are in the hidden `.lattice/` folder inside it.
- Requires macOS 26 or later. Universal (Apple silicon and Intel).
