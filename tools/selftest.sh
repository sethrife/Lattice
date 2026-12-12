#!/bin/zsh
# Runs the in-app self-test. Exit code 0 when every check passed.
set -u
rm -rf ~/Library/Saved\ Application\ State/com.srife.lattice.savedState
# Test runs must not change your own app settings (like the sidebar width): save and restore them.
prefs=$(mktemp); defaults export com.srife.lattice "$prefs" 2>/dev/null
APP_SAMPLE_VAULT=${0:A:h:h}/SampleVault ~/Applications/Lattice.app/Contents/MacOS/Lattice --selftest
code=$?
[[ -s "$prefs" ]] && defaults import com.srife.lattice "$prefs"; rm -f "$prefs"
exit $code
