#!/bin/bash
# Do the designs of the flatmates' rooms leave space for the furniture of act 1? usage: tasks/acts/room_fit.sh [6,7,8]
cd "$(dirname "$0")/../.."; G=/Applications/Godot.app/Contents/MacOS/Godot
tasks/coop/slot.sh perl -e 'alarm 58; exec @ARGV' $G --headless --fixed-fps 30 --path . -s tasks/acts/room_fit.gd -- --act=1 --rooms=${1:-1,2,3,4,6,7,8} 2>&1 | grep -E "^(ok|BAD|--|room_fit)|SCRIPT ERROR|at: " | head -60
