#!/bin/zsh
# Runs the in-app self-test. Exit code 0 when every check passed.
set -u
rm -rf ~/Library/Saved\ Application\ State/com.srife.lattice.savedState
APP_SAMPLE_VAULT=${0:A:h:h}/SampleVault ~/Applications/Lattice.app/Contents/MacOS/Lattice --selftest
