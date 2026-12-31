#!/bin/bash
# Does every script load? Prints only what is wrong.
cd "$(dirname "$0")/.." || exit 1
"${GODOT:-godot}" --headless --path . --import 2>&1 | grep -E "SCRIPT ERROR|^ERROR|Parse Error" -A1 | grep -vE "^--" | sort -u | head -${1:-30}
