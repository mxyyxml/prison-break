#!/usr/bin/env bash
# Multiplayer integration test: dedicated server + two clients on this machine (headless). Prints a summary.
set -u
cd "$(dirname "$0")/../game"
GODOT=${GODOT:-godot}
OUT=${OUT:-/tmp/deadlock_mp_test}; mkdir -p "$OUT"
$GODOT --headless --path . -- --server --mp-test=server > "$OUT/server.log" 2>&1 & S=$!
sleep 4
$GODOT --headless --path . -- --join=127.0.0.1 --name=Alice --char=player_1 --mp-test=a > "$OUT/a.log" 2>&1 & A=$!
sleep 2
$GODOT --headless --path . -- --join=127.0.0.1 --name=Bob --char=player_2 --mp-test=b > "$OUT/b.log" 2>&1 & B=$!
( sleep ${TIMEOUT:-600}; kill $S $A $B 2>/dev/null ) & W=$!
wait $A; wait $B; wait $S; kill $W 2>/dev/null
grep -h "^MPTEST" "$OUT"/server.log "$OUT"/a.log "$OUT"/b.log
FAILS=$(grep -h "^MPTEST" "$OUT"/*.log | grep -c " FAIL")
DONE=$(grep -h "^MPTEST .* DONE" "$OUT"/*.log | wc -l)
echo "== $DONE/3 processes finished, $FAILS failing checks (logs in $OUT)"
[ "$FAILS" = 0 ] && [ "$DONE" = 3 ]
