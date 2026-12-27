#!/bin/bash
# The three acts for two, headless: tasks/coop/acts.sh <part> [port]   (part: carry | change | leave, see acts.gd). Through slot.sh -2.
# "same" lines must be the same on both computers. Each part under a minute.
cd "$(dirname "$0")/../.."; G=/Applications/Godot.app/Contents/MacOS/Godot; K=$1; P=${2:-24700}; J=${3:-$P}; O="${TMPDIR:-/tmp}/coop/acts_$K"; mkdir -p "$O"
A="--no-chat --no-film --no-events --part=$K"
perl -e 'alarm 75; exec @ARGV' $G --headless --path . -s tasks/coop/acts.gd -- --host=2 --acts=1 --difficulty=0 --port=$P $A > "$O/h.log" 2>&1 &
sleep 0.5
perl -e 'alarm 74; exec @ARGV' $G --headless --path . -s tasks/coop/acts.gd -- --join=127.0.0.1 --port=$J $A > "$O/c.log" 2>&1; wait
for f in h c; do echo "== $K $f"; grep -E "^(ok|BAD)" "$O/$f.log" | cut -c1-200; grep -iE "error|warn" -A3 "$O/$f.log" | grep -v "^--" | cut -c1-170 | uniq -c | head -${LINES_:-12}; grep "^same" "$O/$f.log" > "$O/$f.same"; done
if [ -s "$O/h.same" ] && diff "$O/h.same" "$O/c.same" | cut -c1-1400 | grep .; then echo "BAD the two differ"; else echo "$(wc -l < "$O/h.same") lines the same"; fi
