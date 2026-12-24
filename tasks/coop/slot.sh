#!/bin/bash
# At most 3 Godot test processes on this 8 GB Mac: waits for free slots, then runs the command.
# usage: tasks/coop/slot.sh [-2] <command ...>     (-2: the command starts two games, e.g. two.sh)
n=1; if [ "$1" = -2 ]; then n=2; shift; fi
D="${TMPDIR:-/tmp}/coop/slots"; mkdir -p "$D"; got=()
free() { for g in "${got[@]}"; do rm -rf "$g"; done; got=(); }
trap free EXIT; trap 'exit 130' INT TERM
while :; do
	for i in 1 2 3; do
		s="$D/$i"
		if [ -d "$s" ]; then p=$(cat "$s/pid" 2>/dev/null); if [ -n "$p" ] && ! kill -0 "$p" 2>/dev/null; then rm -rf "$s"; fi; fi
		if [ ${#got[@]} -lt $n ] && mkdir "$s" 2>/dev/null; then echo $$ > "$s/pid"; got+=("$s"); fi
	done
	[ ${#got[@]} -eq $n ] && break
	free; sleep $((1 + RANDOM % 3))
done
"$@"
