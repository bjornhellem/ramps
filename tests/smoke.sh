#!/bin/bash
# Do the finished builds start? Usage: tests/smoke.sh <server program> [game program]
D=$(mktemp -d); command -v cygpath >/dev/null && D=$(cygpath -m "$D")
# A home of its own: never the settings and saves of whoever runs this.
export HOME="$D/user" APPDATA="$D/user/AppData"; unset XDG_DATA_HOME XDG_CONFIG_HOME XDG_CACHE_HOME
mkdir -p "$APPDATA" "$HOME/Library/Application Support" "$HOME/.local/share"
"$1" --port=27988 --bots=3 >"$D/server.log" 2>&1 & S=$!
for i in $(seq 40); do grep -q "server ready" "$D/server.log" && break; sleep 0.5; done
if [ -n "$2" ]; then
	"$2" --headless --port=27988 --connect=127.0.0.1 --name=Smoke >"$D/game.log" 2>&1 & C=$!
	for i in $(seq 40); do grep -q "Smoke joined" "$D/server.log" && break; sleep 0.5; done
	sleep 5
	kill -0 $C 2>/dev/null || { echo "the game stopped by itself"; bad=1; }
	kill $C 2>/dev/null
	grep -q "Smoke joined" "$D/server.log" || { echo "the game could not join"; bad=1; }
	echo "--- game"; cat "$D/game.log"
fi
kill -0 $S 2>/dev/null || { echo "the server stopped by itself"; bad=1; }
kill $S 2>/dev/null
echo "--- server"; cat "$D/server.log"
grep -q "server ready" "$D/server.log" || { echo "the server never got ready"; bad=1; }
grep -hE "SCRIPT ERROR|Parse Error|Failed loading" "$D"/*.log && bad=1
[ -z "$bad" ] && echo "SMOKE TEST PASSED" || { echo "SMOKE TEST FAILED"; exit 1; }
