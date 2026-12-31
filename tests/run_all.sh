#!/usr/bin/env bash
# Run functional tests sequentially, retain output, and reject silent engine errors.
#   bash tests/run_all.sh               Everything.
#   bash tests/run_all.sh map bot net   Only the named tests.
#   "layout" runs the deathmatch layout checks of tools/make_maps.py (Python 3, no Godot).
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
export GODOT_BIN="${GODOT_BIN:-godot}"
command -v "$GODOT_BIN" >/dev/null || { echo "Godot executable not found: $GODOT_BIN" >&2; exit 1; }
# Serialize suites to avoid contention in timing-sensitive tests.
. tests/lock.sh
acquire_lock "${TMPDIR:-/tmp}/aho-qk-suite-${UID}.lock" 9 || { echo "Another aho-qk test suite is running." >&2; exit 1; }
trap release_lock EXIT
log_dir=$(mktemp -d "${TMPDIR:-/tmp}/aho-qk-tests.XXXXXX") || exit 1
. tests/with_test_data.sh
isolate_test_data "$log_dir" || exit 1
trap 'exit 130' INT
trap 'exit 143' TERM
printf 'Full output: %s\n' "$log_dir"
failed=0
run_test() {
    local name=$1 status
    shift
    printf '\n== %s\n' "$name"
    "$@" 2>&1 | tee "$log_dir/$name.log"
    status=${PIPESTATUS[0]}
    if (( status != 0 )) || ! grep -q 'ALL PASS' "$log_dir/$name.log" ||
        grep -Eq 'SCRIPT ERROR|(^|[[:space:]])ERROR:|FAILURES|FAILED|^FAIL[[:space:]]' "$log_dir/$name.log"; then
        printf 'FAILED: %s (exit=%d)\n' "$name" "$status"
        failed=1
    fi
}
(( $# )) || set -- warnings bake_workflow layout map_source map_material movement stair weapons fx beam damage practice items powerup session team spawn sound interp settings lang log map edge bot bot_air bot_routes trigger character menu pad net lan_split team_net
# Simulated time instead of real time for tests that only walk around.
declare -A FIXED=([fx]="--fixed-fps 120" [stair]="--fixed-fps 120" [bot_air]="--fixed-fps 120" [bot_routes]="--fixed-fps 120")
for test_name in "$@"; do
    if [[ $test_name == bake_workflow ]]; then
        run_test bake_workflow python3 tests/bake_workflow_test.py
    elif [[ $test_name == layout ]]; then
        run_test layout python3 tools/make_maps.py --check
    elif [[ $test_name == map_source ]]; then
        run_test map_source python3 tests/map_source_test.py
    elif [[ $test_name == map_material ]]; then
        run_test map_material python3 tests/map_material_test.py
    elif [[ $test_name == lan_split ]]; then
        AHOQK_SPLIT_LOG_DIR="$log_dir/lan_split" run_test lan_split bash tests/net/lan_split_cases.sh
    elif [[ $test_name == team_net ]]; then
        AHOQK_TEAM_LOG_DIR="$log_dir/team_net" run_test team_net bash tests/net/team_cases.sh
    elif [[ $test_name == net ]]; then
        # net_test retains the raw output of every subprocess alongside its summary.
        AHOQK_NET_LOG_DIR="$log_dir/net" run_test net bash tests/net_test.sh
    else
        run_test "$test_name" "$GODOT_BIN" --headless ${FIXED[$test_name]:-} -s "tests/${test_name}_test.gd"
    fi
done
printf '\n%s\n' "$([[ $failed == 0 ]] && echo 'ALL PASS' || echo 'FAILURES')"
printf 'Full output: %s\n' "$log_dir"
exit "$failed"
