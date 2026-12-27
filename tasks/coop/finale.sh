#!/bin/bash
# Films to lobby for two, headless: tasks/coop/finale.sh <win|lose> [port]   (finale.gd). Run through slot.sh -2.
# Each with a HOME of its own. Film, skip, Marc, score and the team chat must be the same on both.
cd "$(dirname "$0")/../.."; G=/Applications/Godot.app/Contents/MacOS/Godot; K=$1; P=${2:-24720}; O="${TMPDIR:-/tmp}/coop/finale_$K"; rm -rf "$O/homeh" "$O/homec"; mkdir -p "$O/homeh" "$O/homec"
A="--no-chat --no-events --part=$K"
HOME="$O/homeh" perl -e 'alarm 110; exec @ARGV' $G --headless --path . -s tasks/coop/finale.gd -- --host=2 --acts=1 --difficulty=0 --port=$P --to-lobby $A > "$O/h.log" 2>&1 &
sleep 0.5
HOME="$O/homec" perl -e 'alarm 109; exec @ARGV' $G --headless --path . -s tasks/coop/finale.gd -- --join=127.0.0.1 --port=$P $A > "$O/c.log" 2>&1; wait
for f in h c; do
	echo "== $K $f"; grep -E "^(ok|BAD|finale|probe phase|probe lobby|film|score|marc)|SCRIPT ERROR|ERROR:|WARNING:" -A0 "$O/$f.log" | cut -c1-220 | uniq -c
	grep -A3 "SCRIPT ERROR" "$O/$f.log" | head -12
	{ grep -E "^(same|film)" "$O/$f.log"; grep "^score" "$O/$f.log" | sed 's/ new .*//'; grep "^probe recap" "$O/$f.log" | sed -E 's/^probe recap [A-Z]+//; s/ card=.*\]\] \[/ [/'; } > "$O/$f.same"
done
if [ -s "$O/h.same" ] && diff "$O/h.same" "$O/c.same" | cut -c1-600 | grep .; then echo "BAD the two differ"; else echo "$(wc -l < "$O/h.same") lines the same"; fi
