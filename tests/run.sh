#!/bin/bash
# Every test without a screen, side by side. Usage: tests/run.sh [suite course solve maps modes lan server]
cd "$(dirname "$0")/.." || exit 1
export GODOT=${GODOT:-godot}; G=$GODOT; O=$(mktemp -d); W=${*:-suite course solve maps modes lan server}
[ -d .godot ] || "$G" --headless --path . --import >/dev/null 2>&1
g() { timeout 75 "$G" --headless --path . "$@"; }
want() { [[ " $W " == *" $1 "* ]]; }
jobs_=(); start() { n=$1; shift; ( "$@" >"$O/$n.log" 2>&1; echo $? >"$O/$n.code" ) & jobs_+=($!); }
lan() {   # a host that plays, a guest, and one more who comes late; two matches. The host leaves last, also on a slow computer
	g -- --fresh --host --go=2 --port=27990 --name=Host --map=0 --size=4 --check=host --seconds=34 >"$O/lan-host.txt" 2>&1 & a=$!
	sleep 2; g -- --fresh --join=127.0.0.1:27990 --name=Anna --car=2 --check=guest --seconds=25 >"$O/lan-anna.txt" 2>&1 & b=$!
	sleep 8; g -- --fresh --join=127.0.0.1:27990 --name=Late --car=4 --check=guest --seconds=17 >"$O/lan-late.txt" 2>&1 & c=$!
	bad=0; for p in $a $b $c; do wait $p || bad=1; done
	cat "$O"/lan-*.txt; return $bad
}
server() {   # options, messages, joining, leaving, and a clean stop
	bad=0; no() { echo "FAIL $*"; bad=1; }
	for o in --map=nowhere --mode=chess --port=99999 --bots=x --skill=9 --colour=red --time=7; do g -- --server $o >/dev/null 2>"$O/e" && no "accepted $o"; grep -q "Try --help" "$O/e" || no "no reason given for $o"; done
	g -- --server --help | grep -q -- "--max-players" || no "no help"
	perl -e '$SIG{INT}="DEFAULT"; exec @ARGV' "$G" --headless --path . -- --fresh --server --port=27992 --bots=3 --time=6 --name=Test >"$O/srv.txt" 2>&1 & s=$!
	for i in $(seq 60); do grep -q "server ready" "$O/srv.txt" && break; sleep 0.25; done
	g -- --server --port=27992 >"$O/busy.txt" 2>&1 && no "started twice on one port"; grep -q "Is another server running" "$O/busy.txt" || no "unclear about a busy port"
	g -- --fresh --join=127.0.0.1:27992 --name=Visitor --check=guest --seconds=14 --worlds=1 || no "visitor"
	sleep 1; grep -q "Visitor joined" "$O/srv.txt" && grep -q "Visitor left" "$O/srv.txt" || no "did not say who came and went"
	kill -0 $s 2>/dev/null || no "stopped by itself"
	kill -INT $s; for i in $(seq 20); do kill -0 $s 2>/dev/null || break; sleep 0.25; done
	kill -0 $s 2>/dev/null && { no "did not stop"; kill -9 $s; }
	cat "$O/srv.txt"; [ $bad = 0 ] && echo "PASS server"; return $bad
}
want suite && start suite g --fixed-fps 60 tests/suite.tscn -- --fresh
want course && start course g tests/course.tscn -- --fresh
want lan && start lan lan
want server && start server server
want modes && start modes bash -c 'tests/drive.sh "1" --mode=1 --skill=1 && tests/drive.sh "4" --mode=2 --skill=1'
want maps && start maps tests/drive.sh "0 1 2 3 4 5" --skill=1 --minutes=6
wait "${jobs_[@]}"
want solve && start solve env LIMIT=75 tests/solve.sh && wait "${jobs_[@]}"      # this one uses the whole computer
bad=0
for c in "$O"/*.code; do
	n=$(basename "$c" .code); l="$O/$n.log"
	if [ "$(cat "$c")" != 0 ] || grep -qE "SCRIPT ERROR|Parse Error" "$l"; then bad=1; echo "FAILED $n"; grep -E "^FAIL|SCRIPT ERROR|Parse Error|did not|way" -A2 "$l" | head -20; else echo "ok     $n   $(grep -E '^PASS' "$l" | grep -c .) checks"; fi
done
echo "logs: $O"; [ $bad = 0 ] && echo "ALL TESTS PASSED" || { echo "SOME TESTS FAILED"; exit 1; }
