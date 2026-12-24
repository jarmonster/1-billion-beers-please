#!/bin/bash
# Does solo still play exactly like the backup? Prints SOLO SAME or the difference.
cd "$(dirname "$0")/../.."; G=/Applications/Godot.app/Contents/MacOS/Godot; O="${TMPDIR:-/tmp}/coop"; mkdir -p "$O"; S="$PWD/tasks/coop/solo.gd"
perl -e 'alarm 55; exec @ARGV' $G --headless --fixed-fps 30 --path . -s "$S" -- --no-events --difficulty=1 > "$O/new$$.log" 2>&1 &
perl -e 'alarm 55; exec @ARGV' $G --headless --fixed-fps 30 --path ../game_backup_coop -s "$S" -- --no-events --difficulty=1 > "$O/old$$.log" 2>&1 & wait
grep -q "probe 15.0" "$O/old$$.log" || { echo "backup run did not finish"; tail -3 "$O/old$$.log"; exit 1; }
diff "$O/old$$.log" "$O/new$$.log" && echo SOLO SAME
