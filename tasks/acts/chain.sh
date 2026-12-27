#!/bin/bash
# The whole night in short, two halves side by side: a = act 1 to act 3, b = act 3 to "Play again" (chain.gd). usage: tasks/acts/chain.sh
cd "$(dirname "$0")/../.."; G=/Applications/Godot.app/Contents/MacOS/Godot; O="$TMPDIR/acts/chain"
run() { mkdir -p "$O/home$1"; HOME="$O/home$1" tasks/coop/slot.sh perl -e 'alarm 80; exec @ARGV' $G --headless --fixed-fps 20 --path . -s tasks/acts/chain.gd -- --act=$1 --act-secs=2 --no-chat --no-film --difficulty=1 > "$O/log$1" 2>&1; }
run 1 & run 3 & wait
for a in 1 3; do echo "--- from act $a"; grep -E "^ *[0-9.]+ s |^ +fun|chain|SCRIPT ERROR|at: .*res:" "$O/log$a" | uniq | cut -c1-200 | head -20; done
