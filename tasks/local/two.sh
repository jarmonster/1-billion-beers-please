#!/bin/bash
# Local co-op with pretend phones, hidden and silent. usage: tasks/local/two.sh <seconds of play> [picture.png]
# R=1920x1080 in front: another window size. TR=<folder> in front: what every picture and touch did, read it with walk/trace.py. N=4 in front: that many pretend phones (2). X="--end=..." in front: passed on to the copies (forced scenes). P=<script> in front: other pretend phones. Prints the shell's numbers, errors, load on the Mac and whether a process was left over. Shell log: $TMPDIR/local/shell.log
cd "$(dirname "$0")/../.."; O="${TMPDIR:-/tmp}/local"; mkdir -p "$O"; G=/Applications/Godot.app/Contents/MacOS/Godot; T=${1:-25}; N=${N:-2}
tasks/quiet/godot.sh $((T+50+(N-2)*30)) --path . --resolution ${R:-1280x800} res://scenes/local.tscn -- --windowed ${TR:+--trace=$TR} --stats=$T ${2:+--shot=$2} $X > "$O/shell.log" 2>&1 &
S=$!; sleep 3; for i in $(seq 40); do lsof -nP -iTCP:8743 -sTCP:LISTEN >/dev/null 2>&1 && break; sleep 0.5; done   # the phones try only once
perl -e 'alarm shift; exec @ARGV' $((T+45+(N-2)*30)) $G --headless --path . -s "${P:-res://tasks/local/phones.gd}" -- $N > "$O/phones.log" 2>&1 &
( sleep $((T/2+18+(N-2)*10)); ps -axo rss,%cpu,command | grep "godot-quiet" | grep -v "grep\|perl\|/bin/" | awk '{printf "load: %d MB, %s%% cpu%s\n",$1/1024,$2,(/--pane=/?" copy":" shell"); m+=$1/1024; c+=$2} END {printf "load together: %d MB, %d%% cpu\n",m,c}' ) &
wait $S; sleep 1
grep -E "^stats" "$O/shell.log" | tail -${LINES_:-12}
grep -hiE "error|warn" -A2 "$O"/*.log | grep -v "^--" | cut -c1-200 | sort | uniq -c | sort -rn | head -12
tail -4 "$O/phones.log"; echo "left over: $(pgrep -f -- --pane= | wc -l)"
