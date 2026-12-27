#!/bin/bash
# The three parts of the carrying test side by side (carry.gd). usage: tasks/acts/carry.sh
cd "$(dirname "$0")/../.."; G=/Applications/Godot.app/Contents/MacOS/Godot; O="$TMPDIR/acts"; mkdir -p "$O"
for p in a b c; do tasks/coop/slot.sh perl -e 'alarm 60; exec @ARGV' $G --headless --fixed-fps 30 --path . -s tasks/acts/carry.gd -- --act=1 --part=$p > "$O/carry_$p.log" 2>&1 & done; wait
for p in a b c; do echo "--- $p"; grep -E "^(ok|BAD|carry)|ERROR" "$O/carry_$p.log" | uniq | head -20; done
