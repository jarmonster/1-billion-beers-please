#!/bin/bash
# The three parts of the act 3 test side by side (after_test.gd). usage: tasks/acts/after_test.sh
cd "$(dirname "$0")/../.."; G=/Applications/Godot.app/Contents/MacOS/Godot; O="$TMPDIR/acts"; mkdir -p "$O"
for p in none all night; do mkdir -p "$O/home_$p"; HOME="$O/home_$p" tasks/coop/slot.sh perl -e 'alarm 55; exec @ARGV' $G --headless --fixed-fps 30 --path . -s tasks/acts/after_test.gd -- --act=3 --part=$p > "$O/after_$p.log" 2>&1 & done; wait
for p in none all night; do echo "--- $p"; grep -E "^(ok|BAD|after|mess)|ERROR|at: " "$O/after_$p.log" | uniq | head -30; done
