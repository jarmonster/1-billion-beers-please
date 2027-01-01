#!/bin/bash
# usage: tasks/coop/puke_sync.sh [port]   (puke_sync.gd). "2 puddles at once" for 0.2 s is normal.
cd "$(dirname "$0")/../.."; G=/Applications/Godot.app/Contents/MacOS/Godot; P=${1:-24810}; O="${TMPDIR:-/tmp}/coop"; mkdir -p "$O"; A="-s tasks/coop/puke_sync.gd -- --no-events --port=$P"
perl -e 'alarm 52; exec @ARGV' $G --headless --path . $A --host=2 > "$O/ph.log" 2>&1 &
sleep 0.5; perl -e 'alarm 51; exec @ARGV' $G --headless --path . $A --join=127.0.0.1 > "$O/pc.log" 2>&1; wait
for f in h c; do grep "^same" "$O/p$f.log" | sort > "$O/p$f.same"; grep -E "ERROR|^BAD" -A1 "$O/p$f.log" | head -8; done
echo "puddles: host $(wc -l < "$O/ph.same") client $(wc -l < "$O/pc.same") identical $(comm -12 "$O/ph.same" "$O/pc.same" | wc -l)"; comm -3 "$O/ph.same" "$O/pc.same" | head; grep "^far" "$O/ph.log" | sort | uniq -c
