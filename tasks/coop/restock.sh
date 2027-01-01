#!/bin/bash
# usage: tasks/coop/slot.sh -2 tasks/coop/restock.sh [port]   (restock.gd)
cd "$(dirname "$0")/../.."; G=/Applications/Godot.app/Contents/MacOS/Godot; P=${1:-24870}; O="${TMPDIR:-/tmp}/coop"; mkdir -p "$O"; A="-s tasks/coop/restock.gd --"
perl -e 'alarm 50; exec @ARGV' $G --headless --path . $A --host=2 --acts=1 --difficulty=0 --no-chat --no-film --port=$P > "$O/rh.log" 2>&1 &
sleep 0.5; perl -e 'alarm 49; exec @ARGV' $G --headless --path . $A --join=127.0.0.1 --no-chat --no-film --port=$P > "$O/rc.log" 2>&1; wait
for f in h c; do grep -E "ERROR|^(BAD|ok|probe|act)" -A1 "$O/r$f.log" | head -12; done
