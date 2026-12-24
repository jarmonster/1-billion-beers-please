#!/bin/bash
# Host + one client headless in one go. usage: tasks/coop/two.sh <port> <seconds of play> [client -s script] [host args]
# Prints errors, "probe" lines and the second / last state line of both. Every agent its own port.
cd "$(dirname "$0")/../.."; G=/Applications/Godot.app/Contents/MacOS/Godot; P=$1; T=$2; O="${TMPDIR:-/tmp}/coop"; mkdir -p "$O"
perl -e 'alarm 58; exec @ARGV' $G --headless --path . -- --host=2 --net-log=$((T+2)) --port=$P $4 > "$O/h$P.log" 2>&1 &
sleep 0.5
perl -e 'alarm 57; exec @ARGV' $G --headless --path . ${3:+-s $3} -- --join=127.0.0.1 --port=$P --net-log=$T > "$O/c$P.log" 2>&1; wait
for f in h c; do echo "== $f"; grep -iE "error|warn" -A4 "$O/$f$P.log" | head -${LINES_:-24}; grep "^probe" "$O/$f$P.log" | cut -c1-600; grep "^net" "$O/$f$P.log" | sed -n '2p;$p' | cut -c1-330; done
