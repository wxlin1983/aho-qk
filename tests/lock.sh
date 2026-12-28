# Non-blocking test locks; sourced by run_all.sh and net_test.sh.
# Linux uses flock. Git Bash on Windows has no flock, so an atomic mkdir plus the owner's PID stands in.

acquire_lock() {   # $1 lock path, $2 file descriptor for flock.
	if command -v flock >/dev/null; then
		eval "exec $2>\"\$1\""
		flock -n "$2"
		return
	fi
	local dir="$1.d" owner
	if ! mkdir -- "$dir" 2>/dev/null; then
		owner=$(cat -- "$dir/pid" 2>/dev/null)
		# A missing PID means another run is between mkdir and writing it, so treat the lock as held.
		if [ -z "$owner" ] || kill -0 "$owner" 2>/dev/null; then
			echo "Lock is held: $dir (pid ${owner:-unknown})" >&2
			return 1
		fi
		# The owner was killed before its EXIT trap could run.
		rm -f -- "$dir/pid"; rmdir -- "$dir" 2>/dev/null
		mkdir -- "$dir" 2>/dev/null || return 1
	fi
	echo "$$" > "$dir/pid"
	LOCK_DIR=$dir
}

release_lock() {
	[ -n "${LOCK_DIR:-}" ] || return 0
	rm -f -- "$LOCK_DIR/pid"; rmdir -- "$LOCK_DIR" 2>/dev/null
	LOCK_DIR=
}
