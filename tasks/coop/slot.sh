#!/bin/bash
# At most 3 Godot test processes on this 8 GB Mac: waits for free slots, then runs the command.
# usage: tasks/coop/slot.sh [-2] <command ...>     (-2: the command starts two games, e.g. two.sh)
# A -2 keeps its first slot while it waits for the second; only one of them may wait like that ("big"), so they cannot block each other.
n=1; if [ "$1" = -2 ]; then n=2; shift; fi
D="${TMPDIR:-/tmp}/coop/slots"; mkdir -p "$D"; got=()
take() {   # the folder is the lock; one whose owner is gone is free again
	if [ -d "$1" ]; then p=$(cat "$1/pid" 2>/dev/null); if [ -n "$p" ] && ! kill -0 "$p" 2>/dev/null; then rm -rf "$1"; fi; fi
	mkdir "$1" 2>/dev/null && echo $$ > "$1/pid" && got+=("$1")
}
trap 'for g in "${got[@]}"; do rm -rf "$g"; done' EXIT; trap 'exit 130' INT TERM
if [ $n = 2 ]; then until take "$D/../big"; do sleep 1; done; fi
k=0
while :; do
	for i in 1 2 3; do [ $k -lt $n ] && take "$D/$i" && k=$((k + 1)); done
	[ $k -ge $n ] && break
	sleep $((1 + RANDOM % 2))
done
[ $n = 2 ] && rm -rf "$D/../big"
"$@"
