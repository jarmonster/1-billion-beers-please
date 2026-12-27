#!/bin/bash
# Makes data/statues/*.res for scripts/props/statues_c.gd: tasks/acts/statues_c/bake.sh [guanyin_4 ...]   (none = all nine)
# First time: python3 -m venv $TMPDIR/acts/statues_c/venv && .../venv/bin/pip install numpy scipy scikit-image pillow
cd "$(dirname "$0")" || exit 1
T="$TMPDIR/acts/statues_c"; SDK=$(xcrun --show-sdk-path)
[ "$T/mesh.dylib" -nt mesh.cpp ] || clang++ -O2 -std=c++17 -shared -fPIC -isysroot "$SDK" -I"$SDK/usr/include/c++/v1" mesh.cpp -o "$T/mesh.dylib" || exit 1
"$T/venv/bin/python" figures.py "$@" || exit 1
[ -n "$NOGODOT" ] && exit 0
cd ../../.. && tasks/coop/slot.sh perl -e 'alarm 60; exec @ARGV' /Applications/Godot.app/Contents/MacOS/Godot --headless --path . -s res://tasks/acts/statues_c/pack.gd -- "$T" "$@" 2>&1 | grep -v "^Godot\|^$"
