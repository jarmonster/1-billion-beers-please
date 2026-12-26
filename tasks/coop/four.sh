#!/bin/bash
# A night with bots: host + n test friends, headless. usage: tasks/coop/four.sh <port> <players 2-4> <seconds> [host args]
# WRAP="..." in front: starts the bots through that command.
# S=<script.gd> in front: runs on the host.
# Prints errors (counted), what the bots did, and the last state of everybody.
cd "$(dirname "$0")/../.."; G=/Applications/Godot.app/Contents/MacOS/Godot; P=$1; N=$2; T=$3; O="${TMPDIR:-/tmp}/coop/four$P"; mkdir -p "$O"; rm -f "$O"/*.log
perl -e 'alarm shift; exec @ARGV' $((T+45)) $G --headless --path . ${S:+-s $S} -- --host=$N --net-log=$((T+2)) --port=$P $4 $5 > "$O/host.log" 2>&1 &
sleep 0.5
for i in $(seq 2 $N); do perl -e 'alarm shift; exec @ARGV' $((T+44)) $WRAP $G --headless --max-fps 30 --path . -- --join=127.0.0.1 --port=$P --bot --name=Bot$i --look=$i --net-log=$T > "$O/bot$i.log" 2>&1 & done; wait
for f in "$O"/*.log; do echo "== $(basename $f)"; grep -iE "error|warn" -A2 $f | grep -vE "^--" | cut -c1-170 | sort | uniq -c | sort -rn | head -10; grep "^probe" $f | cut -c1-${W:-130} | awk '!s[$0]++' | head -${LINES_:-14}; grep "^net" $f | tail -1 | cut -c1-420; done
