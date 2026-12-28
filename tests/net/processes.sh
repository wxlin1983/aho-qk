# Lifecycle helpers for the Bash multiplayer suite. Each child retains its own log.
declare -A net_children=()

start_child() {   # $1 log path, $2 timeout in seconds, remaining args go to Godot.
	local log=$1 limit=$2
	shift 2
	timeout -k 3 "$limit" "$GODOT_BIN" --headless "$@" > "$log" 2>&1 &
	child_pid=$!
	net_children[$child_pid]=$log
}

wait_children() {
	local pid status
	for pid in "$@"; do
		wait "$pid"
		status=$?
		if (( status != 0 )); then
			check "network child completed: ${net_children[$pid]}" "0" "exit=$status"
		fi
		unset 'net_children[$pid]'
	done
}

stop_process() {
	local pid=$1 dir
	if kill -0 "$pid" 2>/dev/null; then
		case "$(uname -s)" in
		MINGW*|MSYS*)
			# Stop the actual Godot child before the Git Bash timeout wrapper.
			for dir in /proc/[0-9]*; do
				if [ "$(cat "$dir/ppid" 2>/dev/null)" = "$pid" ]; then
					taskkill //F //PID "$(cat "$dir/winpid")" >/dev/null 2>&1 || true
				fi
			done
			;;
		esac
		kill "$pid" 2>/dev/null || true
	fi
	wait "$pid" 2>/dev/null || true
	unset 'net_children[$pid]'
}

stop_children() {
	local pid
	for pid in "${!net_children[@]}"; do
		stop_process "$pid"
	done
}

wait_for_log() {   # $1 PID, $2 fixed readiness or progress marker, $3 deadline in seconds.
	local pid=$1 marker=$2 deadline=$((SECONDS + $3))
	local log=${net_children[$pid]}
	while (( SECONDS < deadline )); do
		grep -Fq -- "$marker" "$log" && return 0
		kill -0 "$pid" 2>/dev/null || break
		sleep 0.05
	done
	grep -Fq -- "$marker" "$log" && return 0
	check "network child reached marker: $marker" "0" "$log"
	echo "FAILURES"
	exit 1
}
