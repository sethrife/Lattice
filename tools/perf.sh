#!/bin/zsh
# Speed check: makes a 2,000-note vault (20 topics × 100 notes, a 60-tile Links board
# per topic, a few files) in /tmp, then runs Lattice --perf on it. Exit 0 when every step is in time.
set -u
vault=/tmp/Lattice-perf-vault
rm -rf $vault
python3 - "$vault" <<'PY'
import os, sys, random
root = sys.argv[1]
random.seed(7)
body = "\n".join([
    "## Meeting notes", "Some ordinary meeting notes about deploys, owners, and dates.",
    "- [x] Send the agenda", "- [ ] Follow up with the team", "",
    "```swift", "let value = compute(input)", "print(value)", "```", "",
    "| Owner | Date |", "|---|---|", "| Me | Tuesday |", "",
]) * 6
for t in range(20):
    topic = os.path.join(root, f"Topic {t:02d}")
    os.makedirs(os.path.join(topic, "files"))
    for n in range(100):
        with open(os.path.join(topic, f"note {n:03d}.md"), "w") as f:
            f.write(f"# Note {t}-{n}\n\nSee [[note {n+1:03d}]]. needle-{t}-{n}\n\n{body}")
    with open(os.path.join(topic, "_links.md"), "w") as f:
        f.write("---\nlattice: links\ntileSize: medium\n---\n")
        for s in range(4):
            f.write(f"\n## Section {s}\n")
            for i in range(15):
                f.write(f"- [Link {s}-{i}](https://example{i}.test/{t}/{s}) <!-- lattice: color={random.choice(['red','green','blue','orange'])} -->\n")
    for i in range(10):
        with open(os.path.join(topic, "files", f"file {i}.txt"), "w") as f:
            f.write("x" * 1000)
PY
rm -rf ~/Library/Saved\ Application\ State/com.srife.lattice.savedState
prefs=$(mktemp); defaults export com.srife.lattice "$prefs" 2>/dev/null
APP_PERF_VAULT=$vault ~/Applications/Lattice.app/Contents/MacOS/Lattice --perf
code=$?
[[ -s "$prefs" ]] && defaults import com.srife.lattice "$prefs"; rm -f "$prefs"
exit $code
