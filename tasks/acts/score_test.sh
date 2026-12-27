#!/bin/bash
# Score formula and the menu's choice of acts (score_test.gd). usage: tasks/acts/score_test.sh
cd "$(dirname "$0")/../.."; G=/Applications/Godot.app/Contents/MacOS/Godot; O="$TMPDIR/acts"; mkdir -p "$O"
tasks/coop/slot.sh perl -e 'alarm 55; exec @ARGV' $G --headless --path . -s tasks/acts/score_test.gd > "$O/score.log" 2>&1
grep -E "^(ok|BAD|score_test)|ERROR|at: " "$O/score.log" | uniq | head -40
