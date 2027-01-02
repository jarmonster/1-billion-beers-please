#!/bin/bash
# The STATUES page, headless, with its own empty user://. Prints "statue page: 0 wrong".
cd "$(dirname "$0")/../.."
H="${TMPDIR:-/tmp}/acts/statue_page_test"; rm -rf "$H"; mkdir -p "$H"
CFFIXED_USER_HOME="$H" HOME="$H" tasks/coop/slot.sh perl -e 'alarm 55; exec @ARGV' /Applications/Godot.app/Contents/MacOS/Godot \
	--headless --fixed-fps 30 --path . -s "$PWD/tasks/acts/statue_page_test.gd" 2>&1 | grep -E "WRONG|SCRIPT ERROR|Parse Error|statue page|at: .*\.gd"
