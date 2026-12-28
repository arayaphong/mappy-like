#!/usr/bin/env bash
# Prepare only the game's media and Defold resources, without building a release.
set -euo pipefail
cd -- "$(dirname -- "$0")"

usage() {
    cat <<'HELP'
Usage: ./rebuild-assets.sh [--force-rip]
Place mappy.zip next to this script for the first run.
Reuse verified game media, install missing Node dependencies and regenerate
defold/generated/. Use --force-rip to extract the logo and 21 sounds again.
HELP
}

fail() { echo "rebuild-assets: $*" >&2; exit 1; }

if (( $# > 1 )); then usage >&2; exit 2; fi
case ${1:-} in
    -h|--help) usage; exit 0 ;;
    ''|--force-rip) ;;
    *) usage >&2; exit 2 ;;
esac

[[ -f tools/defold/sync-assets.py ]] || fail "Save this script next to rebuild.sh in the repository root."
for tool in make python3 node; do
    command -v "$tool" >/dev/null || fail "Missing $tool. See docs/setup.md."
done
python3 -c 'from PIL import Image' || fail "Python 3 needs Pillow. See docs/setup.md."

# Check before any downloads. A prepared checkout can run offline without the ZIP.
rip=false
if [[ ${1:-} == --force-rip ]] || ! report=$(make -s check-assets 2>&1); then
    if [[ ! -f mappy.zip || ! -r mappy.zip ]]; then
        if [[ -n ${report:-} ]]; then echo "${report%%$'\n'*}" >&2; fi
        fail "Place your mappy.zip at $PWD/mappy.zip and rerun ./rebuild-assets.sh."
    fi
    rip=true
else
    echo "$report"
fi

source tools/defold/common.sh
if ! command -v luajit >/dev/null || [[ ! -r "$(defold_default_dir)/bob.jar" ]]; then
    fail "LuaJIT and Defold bob.jar are required. Run bash tools/defold/setup-defold.sh or activate your SDK."
fi

# Check the native resvg binding as well as the locked versions before reusing node_modules.
if ! node -e '
    const lock = require("./package-lock.json").packages;
    for (const name of Object.keys(require("./package.json").dependencies)) {
        const dir = "node_modules/" + name;
        if (require("./" + dir + "/package.json").version !== lock[dir].version) process.exit(1);
        require(name);
    }
' 2>/dev/null; then
    command -v npm >/dev/null || fail "Install npm to prepare the Node dependencies."
    npm ci --include=optional --prefer-offline --no-audit --no-fund
fi

if "$rip"; then
    echo "Preparing the NAMCO logo and 21 sounds from mappy.zip..."
    make -s rip-assets
fi
python3 tools/defold/sync-assets.py
echo "Game assets ready in assets/local/game/ and defold/generated/."
