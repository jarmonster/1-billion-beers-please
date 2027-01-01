#!/bin/bash
cd "$(dirname "$0")/../.."; G=/Applications/Godot.app/Contents/MacOS/Godot; P=${1:-24830}; O="${TMPDIR:-/tmp}/coop"; mkdir -p "$O"; A="-s tasks/coop/grab_far.gd -- --no-events --port=$P"
perl -e 'alarm 32; exec @ARGV' $G --headless --path . $A --host=2 > "$O/gh.log" 2>&1 &
sleep 0.5; perl -e 'alarm 31; exec @ARGV' $G --headless --path . $A --join=127.0.0.1 > "$O/gc.log" 2>&1; wait
for f in h c; do grep -E "ERROR|^(BAD|ok|probe)" -A1 "$O/g$f.log" | head -12; done
