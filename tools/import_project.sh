#!/usr/bin/env bash
# Import the project and undo the damage an import can do to texture settings:
#   bash tests/with_test_data.sh bash tools/import_project.sh
# After switching branches Godot may not recognize a texture and writes default settings (no mipmaps, no normal-map
# compression) into its .import file. Every setting that was in the file must survive; new ones may be added.
# Repeats until an import changes nothing and reports no errors. Close other Godot processes first.
set -euo pipefail
cd "$(dirname "$0")/.."
GODOT_BIN="${GODOT_BIN:-godot}"
snap=$(mktemp -d)
trap 'rm -rf -- "$snap"' EXIT
settings=()
while IFS= read -r file; do settings+=("$file"); done < <(find . \( -path ./.godot -o -path ./art -o -path ./.git \) -prune -o \
    \( -name '*.png.import' -o -name '*.webp.import' -o -name '*.jpg.import' \) -print)
for file in ${settings[@]+"${settings[@]}"}; do
    mkdir -p "$snap/files/$(dirname "$file")"
    cp -p "$file" "$snap/files/$file"
done

# True when every line of the old [params] section is still there.
params_kept() {
    sed -n '/^\[params\]/,$p' "$1" | grep . > "$snap/old" || true
    [ -z "$(grep -vxFf "$2" "$snap/old" || true)" ]
}

for attempt in 1 2 3; do
    status=0
    "$GODOT_BIN" --headless --import > "$snap/log" 2>&1 || status=$?
    if (( status != 0 )); then cat "$snap/log"; exit "$status"; fi
    reset=0
    for file in ${settings[@]+"${settings[@]}"}; do
        if [ -f "$file" ] && ! cmp -s "$snap/files/$file" "$file" && ! params_kept "$snap/files/$file" "$file"; then
            echo "Import reset the settings of $file; restored."
            cp -p "$snap/files/$file" "$file"
            reset=1
        fi
    done
    if (( reset == 0 )) && ! grep -q 'ERROR' "$snap/log"; then
        echo "IMPORT: clean after $attempt run(s)"
        exit 0
    fi
done
cat "$snap/log"
echo "IMPORT FAILED: still changing settings or reporting errors after 3 runs" >&2
exit 1
