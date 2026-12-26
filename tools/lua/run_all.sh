#!/usr/bin/env bash
# Runs independent simulations side by side, output in order.
#   tools/lua/run_all.sh balance [fights]   win rate on every stage, normal and heroic
#   tools/lua/run_all.sh tune               new BOSS_TUNE line for campaign.lua
#   tools/lua/run_all.sh economy [days]     all player types
#   tools/lua/run_all.sh test               unit tests
cd "$(dirname "$0")/../.." || exit 1
LJ="${LUAJIT:-../_tools/luajit/luajit-64.exe}"
T=$(mktemp -d); n=0; fail=0; pids=()
job() { n=$((n + 1)); "$LJ" "$@" > "$T/$(printf %02d $n).txt" 2>&1 & pids+=($!); }
case "$1" in
	balance) N="${2:-40}"
		for r in "1 15" "16 30" "31 45" "46 60"; do job tools/lua/balance.lua "$N" $r; done
		for r in "1 30" "31 60"; do job tools/lua/balance.lua "$((N / 2))" $r heroic; done ;;
	tune) for r in "1 3" "4 6" "7 8" "9 10"; do job tools/lua/balance.lua tune normal $r; job tools/lua/balance.lua tune heroic $r; done ;;
	economy) for a in casual regular grinder payer; do job tools/lua/economy.lua "${2:-40}" $a; done ;;
	test) for f in tools/lua/test_*.lua; do job "$f"; done ;;
	*) sed -n 2,6p "$0"; exit 1 ;;
esac
for p in "${pids[@]}"; do wait "$p" || fail=1; done
cat "$T"/*.txt; rm -r "$T"
exit $fail
