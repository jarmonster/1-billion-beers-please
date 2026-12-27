#!/bin/bash
# Acts 1 and 3, their tasks, for two, headless: tasks/coop/slot.sh -2 tasks/coop/acts_tasks.sh [port]   (see acts_tasks.gd)
cd "$(dirname "$0")/../.."; G=/Applications/Godot.app/Contents/MacOS/Godot; P=${1:-24712}; O="${TMPDIR:-/tmp}/coop/acts_tasks"; mkdir -p "$O"
A="--no-chat --no-film --no-events"
perl -e 'alarm 80; exec @ARGV' $G --headless --path . -s tasks/coop/acts_tasks.gd -- --host=2 --acts=1 --difficulty=0 --port=$P $A > "$O/h.log" 2>&1 &
sleep 0.5
perl -e 'alarm 79; exec @ARGV' $G --headless --path . -s tasks/coop/acts_tasks.gd -- --join=127.0.0.1 --port=$P $A > "$O/c.log" 2>&1; wait
for f in h c; do echo "== $f"; grep -E "^(ok|BAD)" "$O/$f.log" | cut -c1-200; grep -iE "error|warn" -A3 "$O/$f.log" | grep -v "^--" | cut -c1-170 | uniq -c | head -${LINES_:-16}; grep "^same" "$O/$f.log" > "$O/$f.same"; done
if [ -s "$O/h.same" ] && diff "$O/h.same" "$O/c.same" | cut -c1-600 | grep .; then echo "BAD the two differ"; else echo "$(wc -l < "$O/h.same") lines the same"; fi
