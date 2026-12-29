#!/usr/bin/env bash
# Rebuild maps after changing tools/layouts/<id>.py or tools/blender/maps/build_<id>.py, and check the result:
#   bash tools/map_build.sh <id> ...            Model, scene, import, every geometry check. Lightmaps are left stale.
#   bash tools/map_build.sh --bake <id> ...     The same, then bake, take the tour screenshots and refresh thumbnails.
#   bash tools/map_build.sh --check <id> ...    Only the checks, on what is there now.
# Stops at the first stage that fails; logs stay in art/map_build/. Baking needs a window and a real GPU.
# Look at the shape before baking: every bake adds 20-30 MB to the repository (docs/MAP_PIPELINE.md).
# Accepted findings of the checks: tools/map_exceptions.json.
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
bake=0 build=1
ids=()
for arg in "$@"; do
    case $arg in
        --bake) bake=1 ;;
        --check) build=0 ;;
        -*) echo "Unknown option: $arg" >&2; exit 2 ;;
        *) ids+=("$arg") ;;
    esac
done
if (( ${#ids[@]} == 0 )); then sed -n '2,8s/^# \{0,1\}//p' "$0"; exit 2; fi
if (( bake && ! build )); then echo "--check does not bake; use --bake alone" >&2; exit 2; fi
export GODOT_BIN="${GODOT_BIN:-godot}"
for id in "${ids[@]}"; do
    [[ $id =~ ^[a-z0-9_]+$ && -f tools/blender/maps/build_$id.py ]] || { echo "Unknown map: $id" >&2; exit 2; }
done
tools=("$GODOT_BIN" python3)
(( build )) && tools+=(blender)
for tool in "${tools[@]}"; do command -v "$tool" >/dev/null || { echo "Not found: $tool" >&2; exit 1; }; done

# The checks share the CPU with timing-sensitive tests, so use the test suite's lock.
. tests/lock.sh
acquire_lock "${TMPDIR:-/tmp}/aho-qk-suite-${UID}.lock" 9 || { echo "Tests or another map build are running." >&2; exit 1; }
trap 'kill $(jobs -p) 2>/dev/null; release_lock' EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
mkdir -p art/map_build
logs=$(mktemp -d "$PWD/art/map_build/$(date +%m%d-%H%M).XXXX")
printf 'Logs: %s\n' "$logs"

fail() { printf '\nSTOPPED: %s\nLogs: %s\n' "$1" "$logs" >&2; exit 1; }

# job <name> <command...>: run in the background with its own log; at most six at a time.
job() {
    local name=$1; shift
    while (( $(jobs -rp | wc -l) >= 6 )); do wait -n || true; done
    ( "$@" > "$logs/$name.log" 2>&1; echo $? > "$logs/$name.status" ) &
}
isolated() { bash tests/with_test_data.sh "$@"; }

if (( build )); then
    echo "1. Models"
    for id in "${ids[@]}"; do
        job "model_$id" blender -b --factory-startup -P "tools/blender/maps/build_$id.py" -- --glb "models/maps/$id.glb"
    done
    wait
    for id in "${ids[@]}"; do
        log=$logs/model_$id.log
        grep -hE '^BUILD ' "$log"
        if [ "$(cat "$logs/model_$id.status")" != 0 ] || grep -qE 'BUDGET_FAIL|LAYOUT_FAIL|^Traceback|^Error' "$log"; then
            grep -E 'BUDGET_FAIL|LAYOUT_FAIL|Error' "$log"
            fail "model of $id"
        fi
    done
    echo "2. Scenes"
    python3 tools/make_maps.py "${ids[@]}" > "$logs/scenes.log" 2>&1 || { grep -E 'WARN|FAIL|Error' "$logs/scenes.log"; fail "scene or layout check"; }
    echo "3. Import"
    isolated bash tools/import_project.sh > "$logs/import.log" 2>&1 || { tail -5 "$logs/import.log"; fail "import"; }
    grep -E '^IMPORT|restored' "$logs/import.log"
fi

echo "4. Checks"
port=28600
for id in "${ids[@]}"; do
    port=$((port + 1))
    # Long ones first, so they do not start last.
    job "passage_$id" isolated "$GODOT_BIN" --headless -s tools/passage_check.gd -- "$id"
    job "leaks_$id" isolated "$GODOT_BIN" --headless -s tools/map_leaks.gd -- "$id"
    job "wedge_$id" isolated "$GODOT_BIN" --headless --fixed-fps 120 -s tools/map_wedge.gd -- "$id"
done
port=28600
for id in "${ids[@]}"; do
    port=$((port + 1))
    job "perch_$id" isolated "$GODOT_BIN" --headless --fixed-fps 120 -s tools/map_perch.gd -- "$id"
    job "toes_$id" isolated "$GODOT_BIN" --headless --fixed-fps 120 -s tools/map_toes.gd -- "$id"
    job "clip_$id" isolated "$GODOT_BIN" --headless -s tools/map_clip.gd -- "$id"
    job "headroom_$id" isolated "$GODOT_BIN" --headless -s tools/map_headroom.gd -- "$id"
    job "routes_$id" isolated "$GODOT_BIN" --headless --fixed-fps 120 -s tools/bot_route_audit.gd -- "map=$id" "port=$port"
    job "map_$id" isolated "$GODOT_BIN" --headless -s tests/map_test.gd -- "$id"
done
wait
failed=0
for id in "${ids[@]}"; do
    for check in clip leaks wedge toes headroom passage perch routes map; do
        log=$logs/${check}_$id.log
        bad=$(grep -E '^ +(CLIP|LEAK|WEDGE|PERCH|TOE|HEAD|ROUTE|GAP|STAIR|DOOR|LOW|SNAG) |^FAIL|SCRIPT ERROR|(^|[[:space:]])ERROR:' "$log" | grep -v '\[')
        status=$(cat "$logs/${check}_$id.status")
        if [[ $check == map ]]; then
            # Until the bake the lightmap cannot match a changed model; anything else counts.
            bad=$(grep -E '^FAIL |SCRIPT ERROR|(^|[[:space:]])ERROR:' "$log" | grep -v 'lightmap matches the model')
            if [ -z "$bad" ] && grep -q 'lightmap matches the model\|lightmap is older' <(grep -E '^FAIL|^NOTE' "$log"); then
                printf '  %-9s %-10s ok, lightmap is stale\n' "$check" "$id"
                continue
            fi
        fi
        if [ "$status" != 0 ] || [ -n "$bad" ]; then
            printf '  %-9s %-10s FAILED\n%s\n' "$check" "$id" "$(printf '%s' "${bad:-exit $status, see the log}" | head -12 | sed 's/^ */      /')"
            failed=1
        else
            printf '  %-9s %-10s ok%s\n' "$check" "$id" "$(grep -c 'LATER:' "$log" | sed 's/^0$//; s/^\(..*\)$/, \1 defect(s) to fix later/')"
            grep -E '^ +NOTE' "$log"
        fi
    done
done
(( failed == 0 )) || fail "checks"

if (( ! bake )); then
    if (( build )); then printf '\nCHECKS PASSED. Look at the shape, then: bash tools/map_build.sh --bake %s\n' "${ids[*]}"
    else printf '\nCHECKS PASSED\n'; fi
    exit 0
fi

echo "5. Bake"
for id in "${ids[@]}"; do
    bash tools/bake_lightmap.sh "$id" > "$logs/bake_$id.log" 2>&1 || { tail -8 "$logs/bake_$id.log"; fail "bake of $id"; }
    echo "  $id baked"
done
echo "6. Screenshots and thumbnails"
isolated "$GODOT_BIN" --headless -s tests/map_test.gd -- "${ids[@]}" > "$logs/map_baked.log" 2>&1 || { grep '^FAIL' "$logs/map_baked.log"; fail "map test after the bake"; }
if grep -q '^NOTE' "$logs/map_baked.log"; then grep '^NOTE' "$logs/map_baked.log"; fail "lightmap still stale"; fi
deathmatch=" $(python3 tools/make_maps.py --list | tr -d '\r' | tr '\n' ' ') "
for id in "${ids[@]}"; do
    [[ $deathmatch == *" $id "* ]] || continue        # The tour has no views of practice levels.
    isolated "$GODOT_BIN" --disable-vsync --resolution 1280x720 -s tools/map_tour.gd -- "$id" > "$logs/tour_$id.log" 2>&1 || fail "screenshots of $id"
done
isolated "$GODOT_BIN" --disable-vsync -s tools/map_thumbs.gd -- "${ids[@]}" > "$logs/thumbs.log" 2>&1 || fail "thumbnails"
if [[ " ${ids[*]} " == *" dock2 "* ]]; then
    isolated "$GODOT_BIN" --disable-vsync --resolution 2560x1440 -s tools/menu_background.gd > "$logs/menu.log" 2>&1 || fail "menu backdrop"
fi
grep -hE 'SCRIPT ERROR|ERROR:' "$logs"/tour_*.log "$logs"/thumbs.log && fail "errors while taking screenshots"
printf '\nDONE. Look at art/maps/shots/<id>_*.png, then run: bash tests/run_all.sh\n'
printf 'Commit model, unwrap cache, scene, lightmap files and thumbnails together.\n'
