#!/bin/bash
# Pictures from several maps, two at a time. Usage: tests/shots.sh <folder> "0 1" [options]
cd "$(dirname "$0")/.." || exit 1
G=${GODOT:-godot}; D=$1; M=$2; shift 2; mkdir -p "$D"; L=$(mktemp -d)
echo $M | tr ' ' '\n' | xargs -P 2 -I{} sh -c '"$0" --path . --position 40,40 --quit-after 5000 tests/shots.tscn -- --fresh --shots="$1" --map={} "${@:3}" >"$2/{}" 2>&1' "$G" "$D" "$L" "$@"
cat "$L"/* | grep -E "ERROR|Parse|WARNING: [0-9]+ Obj" -A3 | sort | uniq -c | sort -rn | head -20
