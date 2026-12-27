#!/bin/bash
# The three parts of Marc's test side by side (marc_test.gd). usage: tasks/acts/marc_test.sh
cd "$(dirname "$0")/../.."; G=/Applications/Godot.app/Contents/MacOS/Godot; O="$TMPDIR/acts"; mkdir -p "$O"
for p in a b c; do tasks/coop/slot.sh perl -e 'alarm 58; exec @ARGV' $G --headless --fixed-fps 15 --path . -s tasks/acts/marc_test.gd -- --act=3 --part=$p > "$O/marc_$p.log" 2>&1 & done; wait
for p in a b c; do echo "--- $p"; grep -E -A3 "^(ok|BAD|marc)|ERROR|WARN" "$O/marc_$p.log" | grep -E "^(ok|BAD|marc)|ERROR|WARN|at: " | uniq | head -24; done
