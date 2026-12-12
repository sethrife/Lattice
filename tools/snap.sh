#!/bin/zsh
# Snapshots of every prototype screen and Settings tab in light and dark.
# Usage: tools/snap.sh            all screens
#        APP_SNAPSHOT_PAGES=links,files tools/snap.sh
set -u
app=~/Applications/Lattice.app/Contents/MacOS/Lattice
shots=/tmp/Lattice-shots
# A crashed run leaves saved window state, and the next launch would wait on a "reopen windows?" alert.
rm -rf ~/Library/Saved\ Application\ State/com.srife.lattice.savedState
rm -rf $shots
# Pin the sidebar to its default width for this run only (the argument domain
# overrides your saved width without changing it), so shots compare with docs/design/approved.
split=("-NSSplitView Subview Frames main, SidebarNavigationSplitView" '("0.000000, 0.000000, 240.000000, 888.000000, NO, NO", "241.000000, 0.000000, 1243.000000, 888.000000, NO, NO")')
# Test runs must not change your own app settings (like the sidebar width): save and restore them.
prefs=$(mktemp); defaults export com.srife.lattice "$prefs" 2>/dev/null
APP_SAMPLE_VAULT=${0:A:h:h}/SampleVault APP_SNAPSHOT=$shots $app "${split[@]}" "$@"
code=$?
[[ -s "$prefs" ]] && defaults import com.srife.lattice "$prefs"; rm -f "$prefs"
exit $code
