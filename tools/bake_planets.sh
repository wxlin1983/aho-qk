#!/usr/bin/env bash
# Draw the planet picture of each map (maps/planets/<id>.webp) from the settings in tools/make_maps.py.
#   bash tools/bake_planets.sh [id ...]     (default: every deathmatch map)
# Needs a window, but any graphics card will do; on a machine without one, start it with xvfb-run -a.
# Run it after changing how a planet looks (size, face, roll, storm, marks); moving one only needs tools/make_maps.py.
set -euo pipefail
cd "$(dirname "$0")/.."
settings=$(mktemp "${TMPDIR:-/tmp}/planets.XXXXXX")
trap 'rm -f "$settings"' EXIT
python3 tools/make_maps.py --planets "$@" > "$settings"
command -v cygpath > /dev/null && settings_path=$(cygpath -m "$settings") || settings_path=$settings
godot --disable-vsync -s tools/bake_planets.gd -- "$settings_path"
echo "Now import them: godot --headless --import"
