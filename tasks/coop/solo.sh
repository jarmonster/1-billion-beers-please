#!/bin/bash
# Does solo still play exactly like the backup (a git clone from before the three acts, 2026-12-26, in ~/Library/Caches: not in the synced Desktop)? BASE=<folder> for another one. Prints SOLO SAME or the difference.
cd "$(dirname "$0")/../.."; G=/Applications/Godot.app/Contents/MacOS/Godot; O="${TMPDIR:-/tmp}/coop"; mkdir -p "$O"; S="$PWD/tasks/coop/solo.gd"
perl -e 'alarm 55; exec @ARGV' $G --headless --fixed-fps 30 --path . -s "$S" -- --no-events --difficulty=1 > "$O/new$$.log" 2>&1 &
perl -e 'alarm 55; exec @ARGV' $G --headless --fixed-fps 30 --path "${BASE:-$HOME/Library/Caches/game_backup_acts}" -s "$S" -- --no-events --difficulty=1 > "$O/old$$.log" 2>&1 & wait
grep -q "probe 15.0" "$O/old$$.log" || { echo "backup run did not finish"; tail -3 "$O/old$$.log"; exit 1; }
# (the leak warning at exit comes and goes by itself, in the backup as well: not compared)
quiet() { grep -vE "ObjectDB instances leaked at exit|at: cleanup \(core/object/object.cpp" "$1"; }
diff <(quiet "$O/old$$.log") <(quiet "$O/new$$.log") && echo SOLO SAME
