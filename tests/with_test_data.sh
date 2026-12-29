#!/usr/bin/env bash
# Redirect Godot user:// before launching any engine process, including its autoloads.
# Source this helper from test runners, or use: bash tests/with_test_data.sh godot ...
isolate_test_data() {
    local parent root native
    parent=$(cd -- "$1" && pwd -P) || return 1
    root=$(mktemp -d "$parent/user-data.XXXXXX") || return 1
    case "$(uname -s)" in
        MINGW*|MSYS*|CYGWIN*)
            native=$(cygpath -aw "$root") || return 1
            export APPDATA="$native"
            ;;
        Linux*) export XDG_DATA_HOME="$root" ;;
        *) echo "Unsupported test data platform: $(uname -s)" >&2; return 1 ;;
    esac
    export AHOQK_LANG="${AHOQK_LANG:-zh_TW}"   # The tests read the interface text; do not depend on the system language.
    export AHOQK_SETUP="${AHOQK_SETUP:-skip}"  # The empty directory is no first start: open the home page.
    printf 'Test data: %s\n' "$root"
}

if [[ ${BASH_SOURCE[0]} == "$0" ]]; then
    (( $# )) || { echo "Usage: bash tests/with_test_data.sh COMMAND [ARGS...]" >&2; exit 2; }
    isolate_test_data "${TMPDIR:-/tmp}" || exit 1
    exec "$@"
fi
