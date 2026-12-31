#!/bin/bash
# Bots climb several maps at the same time. Usage: tests/drive.sh "0 1 2" [more options]
cd "$(dirname "$0")/.." || exit 1
G=${GODOT:-godot}; L=$(mktemp -d); m=$1; shift; bad=0; j=()
for i in $m; do "$G" --headless --fixed-fps 60 --quit-after ${FRAMES:-24000} --path . tests/drive.tscn -- --fresh --maps=$i "$@" >"$L/$i" 2>&1 & j+=($!); done
for p in "${j[@]}"; do wait $p || bad=1; done
for i in $m; do
	grep -qE "SCRIPT ERROR|Parse Error" "$L/$i" && { grep -E "SCRIPT ERROR|Parse Error" -A2 "$L/$i" | head -8; bad=1; }
	grep -vE "ERROR|^ +(at|GDScript|\[)|^$|^Godot" "$L/$i" | grep -E "^  |platforms"
	grep -q "score" "$L/$i" || { echo "map $i did not finish"; bad=1; }
done
exit $bad
