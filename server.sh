#!/bin/sh
# Dedicated server from source, no graphics needed. Example: ./server.sh --bots=5 --mode=race --map=frostfang
cd "$(dirname "$0")" || exit 1
G=${GODOT:-godot}
[ -d .godot ] || "$G" --headless --path . --import >/dev/null 2>&1
exec "$G" --headless --path . -- --server "$@"
