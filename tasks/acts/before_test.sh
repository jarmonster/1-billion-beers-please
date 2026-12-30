#!/bin/bash
# The four parts of the act 1 test side by side (before_test.gd). usage: tasks/acts/before_test.sh
cd "$(dirname "$0")/../.."; G=/Applications/Godot.app/Contents/MacOS/Godot; O="$TMPDIR/acts/F"; mkdir -p "$O"
for p in none all time held; do tasks/coop/slot.sh perl -e 'alarm 100; exec @ARGV' $G --headless --fixed-fps 30 --path . -s tasks/acts/before_test.gd -- --act=1 --part=$p > "$O/before_$p.log" 2>&1 & done; wait
for p in none all time held; do echo "--- $p"; grep -E "^(ok|BAD|before|dj |\[)|ERROR|at: " "$O/before_$p.log" | uniq | head -30; done
