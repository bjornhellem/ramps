#!/bin/bash
# Do all the cars have a chance? Eighteen matches between bots, one of each car. Prints wins and mean rank.
cd "$(dirname "$0")/.." || exit 1
O=$(mktemp)
for s in ${*:-7 8 9}; do tests/drive.sh "0 1 2 3 4 5" --skill=2 --minutes=9 --seed=$s >>"$O"; done
python3 - "$O" <<'P'
import collections, re, sys
rank, n = collections.defaultdict(list), 0
for l in open(sys.argv[1]):
    x = re.match(r"  (\w+)\s+score\s+(\d+)\s+place", l)
    if x:
        rank[x[1]].append(n % 6 + 1); n += 1
for k, v in sorted(rank.items(), key=lambda a: sum(a[1])): print(f"{k:10} wins {v.count(1):2}  mean rank {sum(v)/len(v):.1f}")
bad = [k for k, v in rank.items() if sum(v)/len(v) > 5.2 or v.count(1) > len(v) * 0.6]
print("BALANCED" if not bad else "unfair: " + ", ".join(bad)); sys.exit(bool(bad))
P
