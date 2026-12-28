#!/usr/bin/env bash
# Run tools/map_stats.gd on several maps at once (one Godot per map, ports 27991+), then write the comparison table:
#   bash tools/map_stats.sh [seconds=300] [bots=8] [skill=3] [out=art/map_stats] [map id ...]   (default: every deathmatch map)
# Each match runs in real time, so the whole batch takes about as long as one match.
# Do not run it while tests/net_test.sh runs.
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
GODOT_BIN="${GODOT_BIN:-godot}"
opts=()
maps=()
out=art/map_stats
for a in "$@"; do
	case $a in
		out=*) out=${a#out=}; opts+=("$a") ;;
		*=*) opts+=("$a") ;;
		*) maps+=("$a") ;;
	esac
done
(( ${#maps[@]} )) || mapfile -t maps < <(python3 tools/make_maps.py --list | tr -d '\r')
(( ${#maps[@]} )) || { echo "No map list from tools/make_maps.py --list" >&2; exit 1; }
mkdir -p "$out"
pids=()
port=27991
for id in "${maps[@]}"; do
	"$GODOT_BIN" --headless -s tools/map_stats.gd -- "$id" "port=$port" "${opts[@]}" > "$out/$id.log" 2>&1 &
	pids+=($!)
	port=$((port + 1))
done
failed=0
for i in "${!pids[@]}"; do
	if ! wait "${pids[$i]}" || grep -Eq 'SCRIPT ERROR|(^|[[:space:]])ERROR:' "$out/${maps[$i]}.log"; then
		echo "FAILED: ${maps[$i]} (see $out/${maps[$i]}.log)"
		failed=1
	fi
	grep '^MAP_STATS done' "$out/${maps[$i]}.log"
done
python3 tools/map_stats_table.py "$out" "${maps[@]}" > "$out/README.md" && echo "Table: $out/README.md"
exit $failed
