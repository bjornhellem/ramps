#!/bin/bash
# Can every car pass every obstacle? All maps at the same time. Usage: tests/solve.sh ["0 1 2"] [options]
cd "$(dirname "$0")/.." || exit 1
G=${GODOT:-godot}; L=$(mktemp -d); m=${1:-0 1 2 3 4 5}; shift; bad=0; j=()
for i in $m; do timeout ${LIMIT:-70} "$G" --headless --fixed-fps 60 --path . tests/solve.tscn -- --fresh --maps=$i "$@" >"$L/$i" 2>&1 & j+=($!); done
for p in "${j[@]}"; do wait $p || bad=1; done
for i in $m; do
	grep -qE "SCRIPT ERROR|Parse Error" "$L/$i" && { grep -E "SCRIPT ERROR|Parse Error" -A2 "$L/$i" | head -8; bad=1; }
	grep -E "falls" "$L/$i" || { echo "map $i did not finish"; bad=1; }
done
exit $bad
