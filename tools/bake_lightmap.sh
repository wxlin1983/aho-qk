#!/usr/bin/env bash
# Bake maps/lightmaps/<id>.* for a Blender-built map (needs a window and a real GPU, about 1-2 minutes):
#   bash tools/bake_lightmap.sh foundry2 [key=value ...]     # keys: see MAPS in tools/bake/plugin.gd
# Run it after changing the model, its .import settings, the theme lights, or the bake settings.
# The result is automatically imported into the real project.
# List the maps whose lightmap is older than the model: godot --headless -s tools/lightmap_stamp.gd -- list
#
# Baking happens in a temporary copy of the project: Godot can only bake from inside the editor, and
# this keeps the helper plugin and editor settings out of the real project and user folders.
set -euo pipefail
cd "$(dirname "$0")/.."
if [[ $# == 0 || ${1:-} == --help || ${1:-} == -h ]]; then
    echo 'Usage: bash tools/bake_lightmap.sh <map id> [key=value ...]'
    echo 'Bakes in an isolated project, retains logs in art/bake_logs/, then imports the result.'
    echo 'Requires a window and a real GPU. Close other Godot processes before running.'
    exit 0
fi
id=$1
[[ $id =~ ^[a-z0-9][a-z0-9_-]*$ ]] || { echo "Invalid map id: $id" >&2; exit 1; }
export GODOT_BIN="${GODOT_BIN:-godot}"
for tool in "$GODOT_BIN" git timeout tar; do
    command -v "$tool" >/dev/null || { echo "Required executable not found: $tool" >&2; exit 1; }
done
[ -f "models/maps/$id.glb" ] || { echo "Model not found: models/maps/$id.glb" >&2; exit 1; }
for arg in "${@:2}"; do
    [[ $arg =~ ^[a-z_]+=-?[0-9]+([.][0-9]+)?$ ]] || { echo "Invalid numeric override: $arg" >&2; exit 1; }
done
# Serialize bakes across worktrees; each run publishes matching image and UV2 data.
. tests/lock.sh
[ -f "maps/$id.tscn" ] || { echo "Map not found: maps/$id.tscn" >&2; exit 1; }
work=$(mktemp -d)
trap 'rm -rf -- "$work"; release_lock' EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
acquire_lock "${TMPDIR:-/tmp}/aho-qk-bake-${UID}.lock" 9 || { echo 'Another lightmap bake is running.' >&2; exit 1; }
mkdir -p art/bake_logs
log_dir=$(mktemp -d "$PWD/art/bake_logs/$id.XXXXXX")
project_root=$PWD
printf 'Bake logs: %s\n' "$log_dir"
run_stage() {
    local stage=$1 status
    shift
    printf 'BAKE %s: %s\n' "$id" "$stage"
    if "$@" > "$log_dir/$stage.log" 2>&1; then
        status=0
    else
        status=$?
    fi
    if (( status != 0 )) || grep -Eq 'SCRIPT ERROR|(^|[[:space:]])ERROR:' "$log_dir/$stage.log"; then
        cat "$log_dir/$stage.log" >&2
        echo "Stage failed: $stage (exit=$status). Logs: $log_dir" >&2
        return 1
    fi
}
mkdir -p "$work/p/addons" "$work/user"
git ls-files -co --exclude-standard -z | grep -zvE '^(art|docs|tests|addons)/' \
	| while IFS= read -r -d '' f; do [ -f "$f" ] && printf '%s\0' "$f"; done \
	| tar --null -T - -cf - | tar -xf - -C "$work/p"
[ -d .godot ] && cp -r .godot "$work/p/.godot"
cp -r tools/bake "$work/p/addons/bake"
if command -v cygpath >/dev/null; then
	export APPDATA="$(cygpath -w "$work/user")"
else
	export XDG_CONFIG_HOME="$work/user" XDG_DATA_HOME="$work/user"
fi
cd "$work/p"
mkdir -p maps/lightmaps
rm -f "maps/lightmaps/$id".*
# Placeholder that tells the editor where to save, so it does not open a file dialog.
cat > placeholder.gd <<'GD'
extends SceneTree
func _init() -> void:
	quit(ResourceSaver.save(LightmapGIData.new(), "res://maps/lightmaps/%s.lmbake" % OS.get_cmdline_user_args()[0]))
GD
run_stage placeholder "$GODOT_BIN" --headless -s placeholder.gd -- "$id"
run_stage prepare-import "$GODOT_BIN" --headless --import
# Smaller GPU jobs: with ~200 lights the default size runs into the Windows GPU timeout (device lost).
printf '\n[rendering]\n\nlightmapping/bake_performance/region_size=256\nlightmapping/bake_performance/max_rays_per_pass=4\n' >> project.godot
printf '\n[editor_plugins]\n\nenabled=PackedStringArray("res://addons/bake/plugin.cfg")\n' >> project.godot
run_stage bake timeout 900 "$GODOT_BIN" -e --path . -- "$@"
grep '^BAKE' "$log_dir/bake.log" || true
grep -Fxq "BAKE $id: SUCCESS" "$log_dir/bake.log" || { echo 'Bake failed: no success marker' >&2; exit 1; }
for output in "maps/lightmaps/$id.exr" "maps/lightmaps/$id.lmbake" "models/maps/$id.glb.unwrap_cache"; do
    [ -s "$output" ] || { echo "Bake failed: missing output $output" >&2; exit 1; }
done
# Record which model this lightmap was baked for (tests/map_test.gd reports stale lightmaps).
run_stage stamp "$GODOT_BIN" --headless -s tools/lightmap_stamp.gd -- write "$id"
[ -s "maps/lightmaps/$id.stamp" ] || { echo "Stamp failed: no stamp written" >&2; exit 1; }
cd "$project_root"
mkdir -p maps/lightmaps
cp "$work/p/maps/lightmaps/$id".* maps/lightmaps/
# The baked image only fits the UV2 layout of this import; keep both together.
cp "$work/p/models/maps/$id.glb.unwrap_cache" models/maps/
# Import with isolated user settings, just like the temporary editor.
run_stage final-import bash tools/import_project.sh
printf 'BAKE %s: complete. Review with: godot -s tools/map_tour.gd -- %s\n' "$id" "$id"
printf 'Commit the matching lightmap files, model, and unwrap cache together.\nEvery committed bake stays in Git history (20-30 MB per map): commit only final bakes.\n'
printf 'Bake logs: %s\n' "$log_dir"
