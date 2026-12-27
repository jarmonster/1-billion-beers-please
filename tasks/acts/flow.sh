#!/bin/bash
# (FILM=--film: with the film.) Starts acts through the loading screen without chat and film, headless, and shows errors. usage: tasks/acts/flow.sh [acts, default "0 1 3"]
cd "$(dirname "$0")/../.."; G=/Applications/Godot.app/Contents/MacOS/Godot; O="$TMPDIR/acts"; mkdir -p "$O"
for a in ${1:-0 1 3}; do tasks/coop/slot.sh perl -e 'alarm 28; exec @ARGV' $G --headless --path . res://scenes/loading.tscn -- --act=$a --act-secs=${SECS:-3} --no-chat ${FILM:---no-film} --difficulty=1 > "$O/flow_$a.log" 2>&1 & done; wait 2>/dev/null
for a in ${1:-0 1 3}; do echo "--- act $a"; grep -E "ERROR|WARN|at: |^act" "$O/flow_$a.log" | grep -v "Alarm" | uniq | head -${N:-10}; done
