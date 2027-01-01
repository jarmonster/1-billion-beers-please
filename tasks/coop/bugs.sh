#!/bin/bash
# usage: tasks/coop/bugs.sh <part> [more args]   (bugs.gd)
cd "$(dirname "$0")/../.."; G=/Applications/Godot.app/Contents/MacOS/Godot; O="${TMPDIR:-/tmp}/coop"; mkdir -p "$O"; K=$1; shift
tasks/coop/slot.sh perl -e 'alarm 100; exec @ARGV' $G --headless --fixed-fps 30 --path . -s tasks/coop/bugs.gd -- --no-events --difficulty=1 --part=${K%_*} "$@" > "$O/bugs_$K.log" 2>&1
grep -E "^(ok|BAD|probe)|ERROR" -A1 "$O/bugs_$K.log" | grep -v "^--" | cut -c1-240 | head -${N:-40}
