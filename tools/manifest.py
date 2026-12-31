"""Writes the list of files in a release: manifest.py <game id> <version> <out> <files...>"""
import hashlib, json, os, sys
game, version, out, files = sys.argv[1], sys.argv[2], sys.argv[3], sys.argv[4:]
rows = [{"name": os.path.basename(f), "size": os.path.getsize(f), "sha256": hashlib.sha256(open(f, "rb").read()).hexdigest()} for f in sorted(files)]
with open(out, "w", newline="\n") as f:
    json.dump({"game": game, "version": version, "files": rows}, f, indent=1)
    f.write("\n")
