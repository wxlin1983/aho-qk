#!/usr/bin/env bash
# Real ENet team scoring, remote split identities and both friendly-fire settings.
set -uo pipefail
cd "$(dirname "$0")/../.." || exit 1
. tests/lock.sh
acquire_lock "${TMPDIR:-/tmp}/aho-qk-net-${UID}.lock" 8 || { echo "Another aho-qk network test is running."; exit 1; }
. tests/net/processes.sh
trap 'stop_children; release_lock' EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
GODOT_BIN=${GODOT_BIN:-godot}
LOG=${AHOQK_TEAM_LOG_DIR:-$(mktemp -d)}
mkdir -p "$LOG"
. tests/with_test_data.sh
isolate_test_data "$LOG" || exit 1
printf 'Team LAN subprocess output: %s\n' "$LOG"
fail=0
check() { if [ "$2" = 1 ]; then echo "PASS $1 ($3)"; else echo "FAIL $1 ($3)"; fail=1; fi; }
for friendly in no yes; do
    for listen in no yes; do
        label="$friendly-$listen"
        start_child "$LOG/$label.S" 50 -s tests/net/net_team.gd -- --role server --port 27990 --friendly "$friendly" --listen "$listen"
        server_pid=$child_pid
        wait_for_log "$server_pid" 'Server started:' 15
        start_child "$LOG/$label.C" 60 -s tests/net/net_team.gd -- --role client --port 27990
        client_pid=$child_pid
        wait_for_log "$server_pid" TEAM_LATE_READY 30
        start_child "$LOG/$label.L" 40 -s tests/net/net_team.gd -- --role late --port 27990
        late_pid=$child_pid
        wait_children "$server_pid"
        stop_process "$client_pid"
        stop_process "$late_pid"
        sed -n '/^PASS TEAM_NET\|^FAIL TEAM_NET\|^ALL PASS TEAM_NET\|^FAILURES TEAM_NET/p' "$LOG/$label.S"
        check "$label completed" "$(grep -q '^ALL PASS TEAM_NET' "$LOG/$label.S" && echo 1)" ""
    done
done
errors=$(grep -d skip -hE 'SCRIPT ERROR|^ERROR|^FAIL' "$LOG"/* || true)
check 'team subprocesses have no errors' "$([ -z "$errors" ] && echo 1)" "$errors"
if [ "$fail" = 0 ]; then echo 'ALL PASS'; else echo 'FAILURES'; fi
exit "$fail"
