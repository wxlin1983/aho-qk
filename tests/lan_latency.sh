#!/usr/bin/env bash
# Exercise LAN combat under controlled loopback UDP latency.
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
. tests/lock.sh
acquire_lock "${TMPDIR:-/tmp}/aho-qk-suite-${UID}.lock" 9 || { echo "Another aho-qk test suite is running." >&2; exit 1; }
trap release_lock EXIT
(
    acquire_lock "${TMPDIR:-/tmp}/aho-qk-net-${UID}.lock" 8 || { echo "Another aho-qk network test is running." >&2; exit 1; }
    trap release_lock EXIT
    logs=$(mktemp -d "${TMPDIR:-/tmp}/aho-qk-lan.XXXXXX") || exit 1
    python3 tests/net/lan_latency.py "$logs" "$@"
)
