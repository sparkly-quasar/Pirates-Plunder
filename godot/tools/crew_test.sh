#!/bin/bash
# Your Crew between devices, against the real server: one "device" keeps its
# crew there under a name and password, a fresh one fetches it, an older
# version still can, and an edited crew is kept within the coaching caps.
# See tools/net_crew_driver.gd.
# Run from anywhere:  godot/tools/crew_test.sh   (GODOT=/path/to/godot to pick one)
set -u
cd "$(dirname "$0")/.."
GODOT=${GODOT:-godot}
PORT=24671
logs=$(mktemp -d)

"$GODOT" --headless --path . -- --server --port=$PORT --web-port=-1 \
	--saves="$logs/saves" > "$logs/server.txt" 2>&1 &
server=$!
sleep 3 # let it start listening

player() { "$GODOT" --headless --path . res://tools/NetTest.tscn -- --role="$@"; }
fail=0
player crew-ann > "$logs/crew-ann.txt" 2>&1 || fail=1
player crew-phone > "$logs/crew-phone.txt" 2>&1 || fail=1
player crew-old --pretend-version=0.0.1 > "$logs/crew-old.txt" 2>&1 || fail=1
player crew-cheat > "$logs/crew-cheat.txt" 2>&1 || fail=1

kill "$server" 2>/dev/null
wait "$server" 2>/dev/null

for who in crew-ann crew-phone crew-old crew-cheat; do
	grep -E '\[(PASS|FAIL)\]|NET_RESULT|SCRIPT ERROR|ERROR:' "$logs/$who.txt"
done
echo "--- server log ---"
grep -vE '^\s*$' "$logs/server.txt"
# A password never reaches the server: it only makes the crew code.
if grep -rq "treasure1" "$logs/server.txt" "$logs/saves"; then echo "  [FAIL] the password reached the server"; fail=1; fi
echo "(full logs in $logs)"
if [ $fail -eq 0 ]; then echo "CREW_TEST: ALL PASS"; else echo "CREW_TEST: FAIL"; fi
exit $fail
