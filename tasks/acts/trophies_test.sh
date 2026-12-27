#!/bin/bash
# The statue test, headless, with its own empty user:// (never the user's settings). Prints "trophies: 0 wrong".
cd "$(dirname "$0")/../.."
H="${TMPDIR:-/tmp}/acts/trophies_test"; rm -rf "$H"; mkdir -p "$H"
CFFIXED_USER_HOME="$H" HOME="$H" tasks/coop/slot.sh perl -e 'alarm 55; exec @ARGV' /Applications/Godot.app/Contents/MacOS/Godot \
	--headless --fixed-fps 30 --path . -s "$PWD/tasks/acts/trophies_test.gd" -- --no-events --difficulty=1 2>&1 | grep -E "WRONG|SCRIPT ERROR|trophies|held up|user://|at: .*\.gd"
