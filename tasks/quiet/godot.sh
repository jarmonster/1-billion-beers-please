#!/bin/bash
# Godot for tests that need real pictures: runs in the background, never takes the focus, keyboard or mouse, no sound.
# usage: tasks/quiet/godot.sh [seconds] --path . --fixed-fps 30 -s res://scripts/tools/shot.gd -- <prefix> "x,y,z,yaw,pitch"
# Everything that needs no picture runs with the normal Godot and --headless instead.
# Uses a private copy of Godot (a clone in ~/Library/Caches/godot-quiet, made on first use) plus quiet.m.
set -e
# Never while the user plays: it costs their game half its frame rate (measured 2026-12-24).
if ps -axo command | grep "MacOS/Godot" | grep -v "grep\|--headless\|godot-quiet\|/bin/\|perl" | grep -q .; then
	echo "godot.sh: the user's game is open, no pictures now. Try again once it is closed."; exit 75
fi
here="$(cd "$(dirname "$0")" && pwd)"; c="$HOME/Library/Caches/godot-quiet"; src=/Applications/Godot.app
t=120; if [[ "$1" =~ ^[0-9]+$ ]]; then t=$1; shift; fi
stamp="$(stat -f %m "$src/Contents/MacOS/Godot" "$here/quiet.m" | tr '\n' ' ')"
if [ "$(cat "$c/stamp" 2>/dev/null)" != "$stamp" ]; then
	mkdir -p "$c"; rm -rf "$c/GodotQuiet.app"; cp -cR "$src" "$c/GodotQuiet.app"
	p="$c/GodotQuiet.app/Contents/Info.plist"
	/usr/libexec/PlistBuddy -c "Add :LSBackgroundOnly bool true" "$p"
	/usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier local.godot.quiet" "$p"
	clang -dynamiclib -fobjc-arc -framework AppKit -framework Carbon -framework CoreGraphics -o "$c/quiet.dylib" "$here/quiet.m"
	codesign --force --sign - "$c/quiet.dylib" 2>/dev/null; codesign --force --sign - "$c/GodotQuiet.app" 2>/dev/null
	echo "$stamp" > "$c/stamp"
fi
exec perl -e '$ENV{DYLD_INSERT_LIBRARIES} = shift; alarm shift; exec @ARGV' "$c/quiet.dylib" "$t" "$c/GodotQuiet.app/Contents/MacOS/Godot" --audio-driver Dummy "$@"
