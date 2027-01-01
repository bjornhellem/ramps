#!/bin/bash
# Makes and tests the Mac builds on this Mac. With "publish" it also checks what GitHub Actions built for this version,
# signs the list of all the files with the update key, and publishes the draft release.
#
# Needed once, on this Mac only:
#   - an update key with a password, and a copy of it somewhere safe. Never in this folder, in GitHub or in a chat:
#       mkdir -p ~/.config/ramps && openssl genpkey -algorithm RSA -pkeyopt rsa_keygen_bits:3072 -aes256 -out ~/.config/ramps/update-key.pem
#   - its public half in the game:   tools/release-mac.sh public-key
#   - a login for Apple's check:     xcrun notarytool store-credentials ramps --team-id T2CZ3GSEG5
set -euo pipefail
cd "$(dirname "$0")/.."
R=bjornhellem/ramps; KEY=${RAMPS_KEY:-$HOME/.config/ramps/update-key.pem}
V=$(sed -n 's/^const VERSION := "\(.*\)"/\1/p' scripts/defs.gd)
if [ "${1:-}" = public-key ]; then   # [spare]: puts the public half of the key, or of a spare one, in the game
	[ -f "$KEY" ] || { echo "There is no update key at $KEY yet. Make it first, see the top of this file."; exit 1; }
	pub=$(openssl rsa -in "$KEY" -pubout) || { echo "Could not open the key. Wrong password? Nothing was changed."; exit 1; }
	printf '%s\n' "$pub" | python3 -c 'import json,sys
f="data/update_keys.json"; d=json.load(open(f)); d["keys"][int(sys.argv[1])]=sys.stdin.read(); json.dump(d,open(f,"w"),indent=1)' "$([ "${2:-}" = spare ] && echo 1 || echo 0)"
	echo "data/update_keys.json now has it"; exit 0
fi
if [ "${1:-}" = publish ]; then
	[ -z "$(git status --porcelain)" ] || { echo "there are changes that are not committed"; exit 1; }
	[ "$(git rev-parse HEAD)" = "$(git rev-parse "v$V^{commit}")" ] || { echo "this is not v$V"; exit 1; }
	[ -f "$KEY" ] || { echo "no update key at $KEY, see the top of this file"; exit 1; }
	grep -q "BEGIN PUBLIC KEY" data/update_keys.json || { echo "the game has no public key yet, see the top of this file"; exit 1; }
	export NOTARIZE=yes
fi
tests/run.sh
tools/export.sh mac
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
for f in dist/*-macos.zip; do ditto -x -k "$f" "$T"; done
for a in "$T"/*/*.app; do
	codesign --verify --deep --strict "$a"
	spctl -a -t exec -vv "$a" && xcrun stapler validate "$a" && continue
	echo "macOS would warn about $a"; [ "${1:-}" != publish ] || exit 1
done
tests/smoke.sh "$T/RampsServer-$V-macos/start-server.command" "$T/Ramps-$V-macos/Ramps.app/Contents/MacOS/Ramps"
mv dist "$T/dist"; NOTARIZE='' tools/export.sh test-mac
tests/update.sh "dist/test/Ramps-$V-macos" macos dist/test
rm -rf dist; mv "$T/dist" dist
[ "${1:-}" = publish ] || exit 0
[ "$(gh release view "v$V" -R $R --json isDraft --jq .isDraft)" = true ] || { echo "there is no draft release v$V: has GitHub finished?"; exit 1; }
mkdir "$T/all"; gh release download "v$V" -R $R -D "$T/all"; cd "$T/all"; rm -f SHA256SUMS.txt release.json release.json.sig ./*-macos.zip
for f in "Ramps-$V-windows-x64.zip" "Ramps-$V-linux-x64.tar.gz" "RampsServer-$V-windows-x64.zip" "RampsServer-$V-linux-x64.tar.gz" "RampsServer-$V-linux-arm64.tar.gz"; do
	[ -f "$f" ] || { echo "$f is missing"; exit 1; }
	# Only what this repo's own workflow built from this very tag gets our signature.
	gh attestation verify "$f" -R $R --signer-workflow "$R/.github/workflows/build.yml" --source-ref "refs/tags/v$V"
done
[ "$(ls | wc -l)" -eq 5 ] || { echo "the draft has files that nobody expected:"; ls; exit 1; }
cp "$OLDPWD"/dist/*-macos.zip .
shasum -a 256 -- * >"$T/SHA256SUMS.txt"
python3 "$OLDPWD/tools/manifest.py" io.github.bjornhellem.ramps "$V" "$T/release.json" ./*
openssl dgst -sha256 -sign "$KEY" -out "$T/release.json.sig" "$T/release.json"
python3 -c 'import json,sys; open(sys.argv[2],"w").write(json.load(open(sys.argv[1]))["keys"][0])' "$OLDPWD/data/update_keys.json" "$T/public.pem"
openssl dgst -sha256 -verify "$T/public.pem" -signature "$T/release.json.sig" "$T/release.json" || { echo "the game would not accept this key"; exit 1; }
gh release upload "v$V" -R $R --clobber ./*-macos.zip "$T/SHA256SUMS.txt" "$T/release.json" "$T/release.json.sig"
gh release edit "v$V" -R $R --draft=false --latest
