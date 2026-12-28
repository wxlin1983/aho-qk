#!/usr/bin/env bash
# Sequential ENet integration cases for remote split seats; preserve each process log.
set -uo pipefail
cd "$(dirname "$0")/../.." || exit 1
. tests/lock.sh
acquire_lock "${TMPDIR:-/tmp}/aho-qk-net-${UID}.lock" 8 || { echo "Another aho-qk network test is running."; exit 1; }
. tests/net/processes.sh
trap 'stop_children; release_lock' EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
GODOT_BIN=${GODOT_BIN:-godot}
LOG=${AHOQK_SPLIT_LOG_DIR:-$(mktemp -d)}
mkdir -p "$LOG"
. tests/with_test_data.sh
isolate_test_data "$LOG" || exit 1
printf 'Split LAN subprocess output: %s\n' "$LOG"
fail=0
check() { if [ "$2" = 1 ]; then echo "PASS $1 ($3)"; else echo "FAIL $1 ($3)"; fail=1; fi; }
if (( $# == 0 )); then set -- dedicated listen capacity bots; fi
for kind in "$@"; do
        port=27990
        start_child "$LOG/$kind.S" 60 -s tests/net/net_lan_split.gd -- --role server --mode "$kind" --port "$port"
        server_pid=$child_pid
        wait_for_log "$server_pid" "Server started:" 15
        client_pids=()
        count=4
        [ "$kind" = listen ] && count=3
        [ "$kind" = capacity ] && count=7
        for ((i=1;i<=count;i++)); do
            split=yes
            [ "$kind" = capacity ] && split=no
            start_child "$LOG/$kind.C$i" 70 -s tests/net/net_lan_split.gd -- --role client --name "Single$i" --split "$split" --port "$port"
            client_pids+=("$child_pid")
            wait_for_log "$server_pid" "name=Single$i bot=false" 15
        done
        if [ "$kind" = capacity ]; then
            start_child "$LOG/$kind.Old" 30 -s tests/net/net_lan_split.gd -- --role client --name Old --split no --expect version --port "$port"
            wait_children "$child_pid"
            check "another version is sent back to the menu" "$(grep -q '^REFUSED 伺服器的遊戲版本不同' "$LOG/$kind.Old" && echo 1)" "$(grep '^REFUSED' "$LOG/$kind.Old")"
            start_child "$LOG/$kind.Last" 70 -s tests/net/net_lan_split.gd -- --role client --name Last --split yes --port "$port"
            client_pids+=("$child_pid")
        fi
        if [ "$kind" = bots ]; then
            start_child "$LOG/$kind.Late" 70 -s tests/net/net_lan_split.gd -- --role client --name Late --split yes --expect full --port "$port"
            late_pid=$child_pid
        fi
        wait_children "$server_pid"
        [ "$kind" = bots ] && wait_children "$late_pid"
        for pid in "${client_pids[@]}"; do stop_process "$pid"; done
        [ "$kind" = bots ] && check "refused client returns to the menu" "$(grep -q '^REFUSED 房間已滿' "$LOG/$kind.Late" && echo 1)" ""
        sed -n '/^PASS LAN_SPLIT\|^FAIL LAN_SPLIT\|^ALL PASS LAN_SPLIT\|^FAILURES LAN_SPLIT/p' "$LOG/$kind.S"
        check "$kind completed" "$(grep -q '^ALL PASS LAN_SPLIT' "$LOG/$kind.S" && echo 1)" ""
done
start_child "$LOG/silent" 30 -s tests/net/net_lan_split.gd -- --role silent --port 27990
wait_children "$child_pid"
check "a server that never answers is given up" "$(grep -q '^REFUSED 伺服器沒有回應' "$LOG/silent" && echo 1)" "$(grep '^REFUSED' "$LOG/silent")"
errors=$(grep -d skip -hE 'SCRIPT ERROR|^ERROR|^FAIL' "$LOG"/* || true)
check "all split subprocesses have no errors" "$([ -z "$errors" ] && echo 1)" "$errors"
if [ "$fail" = 0 ]; then echo 'ALL PASS'; else echo 'FAILURES'; fi
exit "$fail"
