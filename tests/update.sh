#!/bin/bash
# Lets a finished game update itself from a server on this computer, and makes sure it says no to everything that is
# not exactly right. The build must have been made with TEST_KEYS (see tools/export.sh): this makes keys of its own.
# Usage: tests/update.sh <unpacked game folder> <macos|windows-x64|linux-x64> <folder with good.pem and evil.pem>
set -e
K=$(cd "$3" && pwd); D=$(mktemp -d); [ "$2" = windows-x64 ] && D=$(cygpath -m "$D") && K=$(cygpath -m "$K")
PY=$(command -v python3 || command -v python); HERE=$(cd "$(dirname "$0")/.." && pwd); PORT=${PORT:-27977}
# A home of its own: never the settings and saves of whoever runs this.
export HOME="$D/user" APPDATA="$D/user/AppData"; unset XDG_DATA_HOME XDG_CONFIG_HOME XDG_CACHE_HOME
mkdir -p "$APPDATA" "$HOME/Library/Application Support" "$HOME/.local/share" "$D/web" "$D/home"
N=Ramps-99.0.0-$2; V=99.0.0
cp -R "$1" "$D/web/$N"; cp -R "$1" "$D/home/game"; cd "$D/web"
case $2 in
	linux*) F=$N.tar.gz; tar czf "$F" "$N"; G=$D/home/game/Ramps; U="$HOME/.local/share/godot/app_userdata/Ramps" ;;
	windows*) F=$N.zip; 7z a "$F" "$N" >/dev/null; G=$D/home/game/Ramps.exe; U="$APPDATA/Godot/app_userdata/Ramps" ;;
	macos) F=$N.zip; zip -qry "$F" "$N"; G=$D/home/game/Ramps.app/Contents/MacOS/Ramps; U="$HOME/Library/Application Support/Godot/app_userdata/Ramps" ;;
esac
if [ "$2" = macos ] && codesign -dvv "$1/Ramps.app" 2>&1 | grep -q "^Authority=Developer ID Application"; then   # the same, signed by nobody
	mkdir fake; cp -R "$N" fake/; codesign --force --sign - "fake/$N/Ramps.app" 2>/dev/null
	(cd fake && zip -qry ../fake.zip "$N"); rm -rf fake
fi
rm -rf "$N"; cp "$F" real
list() { "$PY" "$HERE/tools/manifest.py" "${GAME:-io.github.bjornhellem.ramps}" "${1:-$V}" release.json "$F"; }
sign() { openssl dgst -sha256 -sign "$K/${1:-good}.pem" -out release.json.sig release.json; }
latest() { echo "{\"tag_name\":\"v${1:-$V}\",\"body\":\"Test\"}" >latest.json; }
"$PY" -m http.server $PORT --bind 127.0.0.1 >/dev/null 2>&1 & W=$!
trap 'kill $W 2>/dev/null' EXIT
sleep 1.5
id() { ls -i "$G" | awk '{print $1}'; }
was=$(id)
refuse() {   # what, words it must say
	if "$G" --headless --rehearse-update=http://127.0.0.1:$PORT >"$D/log" 2>&1; then echo "ACCEPTED $1"; exit 1; fi
	grep -q "$2" "$D/log" || { echo "wrong reason for $1:"; cat "$D/log"; exit 1; }
	[ "$(id)" = "$was" ] && [ "$(ls -A "$D/home")" = game ] && [ "$(ls -A "$D/home/game" | grep -cE "ramps-update|\.old$")" = 0 ] || { echo "$1 changed something"; exit 1; }
	echo "refused: $1"
}
latest
list; rm -f release.json.sig; refuse "no signature" "is not signed"
sign evil; refuse "a list signed with another key" "not signed by the maker"
sign; sed -i.bak 's/99.0.0/99.0.1/' release.json; rm -f release.json.bak; refuse "a list changed afterwards" "not signed by the maker"
GAME=io.github.bjornhellem.bloodknuckle list; sign; refuse "a list for another game" "another game"
list 98.0.0; sign; refuse "a list for another version" "another version"
latest 0.0.1; refuse "an older version" "latest version"
latest; list; sign; printf x >>"$F"; refuse "a longer file" "download"
"$PY" - "$F" <<'P'
import sys
d=bytearray(open('real','rb').read()); d[len(d)//2]^=1; open(sys.argv[1],'wb').write(d)
P
refuse "a file with one bit changed" "does not match"
if [ -f fake.zip ]; then mv fake.zip "$F"; list; sign; refuse "an app signed by somebody else" "not signed by the maker"; fi
mv real "$F"; list; sign
"$G" --headless --rehearse-update=http://127.0.0.1:$PORT >"$D/good.log" 2>&1 || true
grep -q "installed 99.0.0" "$D/good.log" || { cat "$D/good.log"; exit 1; }
for i in $(seq 60); do [ -s "$U/updated.txt" ] && break; sleep 0.5; done
[ -s "$U/updated.txt" ] || { echo "did not start again"; exit 1; }
echo "restarted as: $(cat "$U/updated.txt")"
if grep -q "\.old" "$U/updated.txt"; then echo "started the old version again"; exit 1; fi
[ "$(id)" != "$was" ] || { echo "the program was not replaced"; exit 1; }
"$G" --headless --quit-after 400 >/dev/null 2>&1 || true
[ -z "$(ls -A "$D/home/game" | grep -E "ramps-update|\.old$")" ] || { echo "left something behind"; ls -A "$D/home/game"; exit 1; }
echo "UPDATE TEST PASSED"
