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
APP_SAMPLE_VAULT=${0:A:h:h}/SampleVault APP_SNAPSHOT=$shots $app "$@"
