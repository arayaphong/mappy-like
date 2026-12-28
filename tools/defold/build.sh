#!/bin/bash
# Build the window test entry in defold/build/default/ and the headless
# runner (bootstrap from defold/headless.settings) in defold/build/headless/. bob builds only what
# the bootstrap collection reaches, so each entry needs its own build.
# Runs sync-assets first, so defold/generated/ always matches assets/.
set -euo pipefail
if (( $# > 1 )) || [[ $# == 1 && $1 != --boot-sprites ]]; then
    echo "Usage: $0 [--boot-sprites]" >&2
    exit 2
fi
ROOT=$(cd "$(dirname "$0")/../.." && pwd)
. "$ROOT/tools/defold/env.sh"
if [ -z "$DEFOLD_JAVA" ] || [ ! -f "$DEFOLD_DIR/bob.jar" ]; then
    echo "Defold toolchain missing: run bash tools/defold/setup.sh" >&2
    exit 2
fi
python3 "$ROOT/tools/defold/sync-assets.py" --quiet "$@"
cd "$ROOT/defold"
log=$(mktemp)
trap 'rm -f "$log"' EXIT
run_bob() {
    if ! bob --platform x86_64-linux "$@" build >"$log" 2>&1; then
        grep -E "ERROR|WARNING" "$log" >&2 || cat "$log" >&2
        exit 1
    fi
    grep -E "WARNING" "$log" >&2 || true
}
# Derive the window test entry from the real collection so all component IDs,
# meshes, audio and GUI resources stay in sync with the shipped game.
sed -e 's@/main/game.script@/test/window.script@' -e 's@/touch/touch.gui@/generated/test_touch.gui@' \
    main/main.collection > generated/test_window.collection
sed 's@/touch/touch.gui_script@/generated/test_touch.gui_script@' touch/touch.gui > generated/test_touch.gui
cat touch/touch.gui_script test/touch_input.lua > generated/test_touch.gui_script
run_bob --settings window-test.settings
run_bob --settings headless.settings --output build/headless
