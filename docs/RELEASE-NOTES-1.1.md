# Lattice 1.1

Adding things no longer needs the menus: the bottom of the sidebar has buttons for a new topic, a new note, and a new link.

## What's new

- **Add buttons at the bottom of the sidebar.** **New Topic** is always there. While a topic is selected, **New Note** and **Add Link** sit beside it. Point at a button to see what it does and its shortcut.
- **An empty vault shows how to start.** It says "No Topics Yet" and offers a **New Topic** button, where it used to say "Choose a Topic".
- **A new note opens ready to type.** The cursor is in it as soon as you name it.
- **Fixed:** after opening another vault, the sidebar could still show a row from the previous one.

## Installing or updating

1. Quit Lattice if it's open. Unzip `Lattice-1.1.0.zip` and drag `Lattice.app` into your apps folder, like `~/Apps`, replacing the old one. Your notes live in your vault folder, so they're untouched.
2. Double-click it. macOS says it can't verify Lattice, because the app isn't notarized by Apple. Click **Done**, not Move to Trash.
3. Open **System Settings → Privacy & Security**, scroll down to "Lattice was blocked…", click **Open Anyway**, and confirm with your password.
4. If there's no **Open Anyway** button, or it asks for an administrator password you don't have (usual on a work Mac), run this in Terminal, then double-click Lattice again:

       xattr -dr com.apple.quarantine ~/Apps/Lattice.app

   This changes only your own copy of the app and needs no admin rights.

Requires macOS 26 or later. Universal (Apple silicon and Intel).
