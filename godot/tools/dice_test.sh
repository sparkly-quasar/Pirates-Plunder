#!/bin/bash
# Choosing your crew in the lobby, and the dice roll for who moves first:
# the real server (dice on) and two players. See tools/net_dice_driver.gd.
# Run from anywhere:  godot/tools/dice_test.sh   (GODOT=/path/to/godot to pick one)
set -u
cd "$(dirname "$0")/.."
GODOT=${GODOT:-godot}
PORT=24665
logs=$(mktemp -d)

"$GODOT" --headless --path . -- --server --port=$PORT --once --web-port=-1 \
	--downloads="$logs/no-downloads" --saves="$logs/saves" > "$logs/server.txt" 2>&1 &
server=$!
sleep 3 # let it start listening

player() { "$GODOT" --headless --path . res://tools/NetTest.tscn -- --role="$@"; }
player dice-a --player-name=Alice --player-id=dice-alice > "$logs/dice-a.txt" 2>&1 &
a=$!
sleep 2
player dice-b --player-name=Bob --player-id=dice-bob > "$logs/dice-b.txt" 2>&1 &
b=$!

fail=0
for pid in $a $b; do
	wait "$pid" || fail=1
done
for _ in $(seq 20); do
	kill -0 "$server" 2>/dev/null || break
	sleep 1
done
kill "$server" 2>/dev/null
wait "$server" 2>/dev/null

for who in dice-a dice-b; do
	grep -E '\[(PASS|FAIL)\]|NET_RESULT|SCRIPT ERROR' "$logs/$who.txt"
done
echo "--- server log ---"
grep -vE '^\s*$' "$logs/server.txt"
echo "(full logs in $logs)"
if [ $fail -eq 0 ]; then echo "DICE_TEST: ALL PASS"; else echo "DICE_TEST: FAIL"; fi
exit $fail
