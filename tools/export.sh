#!/bin/bash
# Makes the finished builds in dist/. Needs Godot with its export templates installed.
# Usage: tools/export.sh [mac|others|test-mac|test-linux|test-windows]
# GitHub Actions makes the others, tools/release-mac.sh the Mac ones. NOTARIZE=yes also sends the Mac ones to Apple.
# A test build is made in dist/test from a copy of the project, with throwaway keys, for tests/update.sh.
set -euo pipefail
cd "$(dirname "$0")/.."
G=${GODOT:-godot}; W=${1:-all}; ROOT=$PWD; D=$ROOT/dist
case $W in all|mac|others|test-*) ;; *) echo "mac, others or test-<system>?"; exit 1;; esac
V=$(sed -n 's/^const VERSION := "\(.*\)"/\1/p' scripts/defs.gd)
grep -q "config/version=\"$V\"" project.godot || { echo "defs.gd and project.godot disagree about the version"; exit 1; }
"$G" --headless --path . --import >/dev/null 2>&1 || true
if [[ $W == test-* ]]; then
	D=$ROOT/dist/test; rm -rf "$D"; mkdir -p "$D/src" "$D/work"
	tar cf - --exclude ./dist --exclude ./.git --exclude ./shots . | tar xf - -C "$D/src"; touch "$ROOT/dist/.gdignore"
	for k in good evil; do openssl genrsa -out "$D/$k.pem" 3072 2>/dev/null; done
	openssl rsa -in "$D/good.pem" -pubout 2>/dev/null | python3 -c 'import json,sys; json.dump({"keys": [sys.stdin.read(), ""]}, open(sys.argv[1], "w"))' "$D/src/data/update_keys.json"
	cd "$D/src"
else rm -rf "$D"; mkdir -p "$D/work"; touch "$D/.gdignore"; fi
"$G" --headless --path . -s tools/licenses.gd | sed '1,/^$/d' >"$D/work/THIRD_PARTY.txt"
grep -q "Permission is hereby granted" "$D/work/THIRD_PARTY.txt"
one() {   # preset, folder, file
	mkdir -p "$D/work/$2"
	"$G" --headless --path . --export-release "$1" "$D/work/$2/$3" >"$D/work/$2.log" 2>&1 || true
	[ -s "$D/work/$2/$3" ] || { cat "$D/work/$2.log"; echo "no output for $1"; exit 1; }
	if grep -E "SCRIPT ERROR|Parse Error|^ERROR: .*(export|template)" "$D/work/$2.log"; then exit 1; fi
	cp LICENSE CREDITS.md "$D/work/THIRD_PARTY.txt" "$D/work/$2/"
}
pack() { (cd "$D/work" && if [[ $1 == *linux* ]]; then tar czf "$D/$1.tar.gz" "$1"; else zip -qry "$D/$1.zip" "$1"; fi); }
ID=$(security find-identity -v -p codesigning 2>/dev/null | sed -n 's/.*) \([0-9A-F]\{40\}\) "Developer ID Application.*(T2CZ3GSEG5)".*/\1/p' | head -1) || true
sign() {   # app: signed by the developer and, for a release, approved by Apple
	[ -n "$ID" ] || { echo "NOT SIGNED: no Developer ID Application certificate on this computer"; return 0; }
	codesign --force --options runtime --timestamp --sign "$ID" "$1"
	[ "${NOTARIZE:-}" = yes ] || return 0
	ditto -c -k --keepParent "$1" "$1.zip"
	xcrun notarytool submit "$1.zip" --keychain-profile ramps --wait
	rm "$1.zip"; xcrun stapler staple "$1"
}
mac() {   # preset, folder
	one "$1" "$2" app.zip
	(cd "$D/work/$2" && unzip -q app.zip && rm app.zip)
	sign "$(echo "$D/work/$2/"*.app)"
}
N=Ramps-$V; S=RampsServer-$V
case $W in
	test-mac) mac "Game macOS" "$N-macos" ;;
	test-linux) one "Game Linux" "$N-linux-x64" Ramps ;;
	test-windows) one "Game Windows" "$N-windows-x64" Ramps.exe ;;
esac
if [[ $W == test-* ]]; then mv "$D/work/$N"-*[!g] "$D/"; rm -rf "$D/src" "$D/work"; ls "$D"; exit 0; fi
if [ "$W" != mac ]; then
	one "Game Windows" "$N-windows-x64" Ramps.exe; pack "$N-windows-x64"
	one "Game Linux" "$N-linux-x64" Ramps; pack "$N-linux-x64"
	one "Server Linux x64" "$S-linux-x64" RampsServer; pack "$S-linux-x64"
	one "Server Linux arm64" "$S-linux-arm64" RampsServer; pack "$S-linux-arm64"
	one "Server Windows" "$S-windows-x64" RampsServer.exe; pack "$S-windows-x64"
fi
if [ "$W" != others ]; then
	mac "Game macOS" "$N-macos"; pack "$N-macos"
	mac "Server macOS" "$S-macos"
	cat >"$D/work/$S-macos/start-server.command" <<'X'
#!/bin/sh
# Example: ./start-server.command --bots=6 --map=frostfang
cd "$(dirname "$0")" || exit 1
exec ./*.app/Contents/MacOS/* "$@"
X
	chmod +x "$D/work/$S-macos/start-server.command"; pack "$S-macos"
fi
rm -rf "$D/work"; ls -l "$D"
