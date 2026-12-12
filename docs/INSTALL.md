# Installing Lattice (no admin rights needed)

1. Download `Lattice-<version>.zip` and double-click it to unzip.
2. Make a folder for your own apps if you don't have one: in Finder, go to your home folder and create `Apps`.
3. Drag `Lattice.app` into `~/Apps`.
4. Double-click Lattice. macOS says it can't verify the developer; click **Done**.
5. Open **System Settings → Privacy & Security**, scroll down to "Lattice was blocked…", click **Open Anyway**, and confirm with your login password.
6. Lattice opens. From now on it opens normally.

**If step 5 has no "Open Anyway" button, or it asks for an administrator password** (usual on a work Mac), open Terminal and run:

    xattr -dr com.apple.quarantine ~/Apps/Lattice.app

Then double-click Lattice again. This only changes your own copy of the app and doesn't need admin rights.

**First launch:** click **Choose Vault Folder…** and pick a folder for your notes (an empty one, or an existing Obsidian vault). Lattice remembers it; Settings → General or File → Open Vault… (⌘O) changes it.

**Updating:** quit Lattice, replace `~/Apps/Lattice.app` with the new one, and repeat steps 4–5 if macOS asks. Your notes live in your vault folder, not in the app, so they're untouched.
