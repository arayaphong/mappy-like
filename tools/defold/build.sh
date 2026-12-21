#!/bin/bash
# Build the Defold project in defold/ with bob: the game in defold/build/default/ and the test
# runner (bootstrap from defold/headless.settings) in defold/build/headless/. bob builds only what
# the bootstrap collection reaches, so each entry needs its own build.
# Runs sync-assets first when it exists, so defold/generated/ always matches assets/.
set -euo pipefail
ROOT=$(cd "$(dirname "$0")/../.." && pwd)
. "$ROOT/tools/defold/env.sh"
if [ -z "$DEFOLD_JAVA" ] || [ ! -f "$DEFOLD_DIR/bob.jar" ]; then
    echo "Defold toolchain missing: run sudo bash tools/defold/setup.sh" >&2
    exit 2
fi
if [ -f "$ROOT/tools/defold/sync-assets.py" ]; then
    python3 "$ROOT/tools/defold/sync-assets.py" --quiet
fi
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
run_bob
run_bob --settings headless.settings --output build/headless
