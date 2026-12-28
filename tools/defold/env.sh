# Source this file: sets DEFOLD_DIR and DEFOLD_JAVA, and defines `bob`.
_HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
source "$_HERE/common.sh"
DEFOLD_DIR=$(defold_default_dir)
DEFOLD_JAVA=$(find_java25 || true)
unset _HERE
export DEFOLD_DIR DEFOLD_JAVA
bob() { "$DEFOLD_JAVA" -jar "$DEFOLD_DIR/bob.jar" "$@"; }

# Use one runtime file list for isolated builds and profiling. Only the
# normal density builds also need the window and headless test entries.
stage_defold_project() {
    local root=$1 project=$2 scale=$3 part
    local parts=(android doors game.project icon input main mappy render touch vendor)
    if [[ ${4:-} == with-tests ]]; then parts+=(headless.settings test window-test.settings); fi
    if [[ "$project" != "$root"/build/* ]]; then
        echo "Expected an isolated project under $root/build" >&2
        return 2
    fi
    mkdir -p "$project"
    for part in "${parts[@]}"; do
        rm -rf "$project/$part"
        cp -R "$root/defold/$part" "$project/"
    done
    python3 "$root/tools/defold/sync-assets.py" --render-scale "$scale" --output-dir "$project/generated"
}

# Each render density has its own source copy, generated atlas and Bob output.
# A regular build (including the editor and reference tests) stays at 1x.
prepare_defold_project() {
    local root=$1
    DEFOLD_PROJECT="$root/defold"
    DEFOLD_BUNDLES="$root/build/defold-bundle"
    if [[ ${2:-} == --[24]x ]]; then
        local scale=${2:2:1}
        DEFOLD_BUNDLES="$root/build/defold-${scale}x"
        DEFOLD_PROJECT="$DEFOLD_BUNDLES/project"
        stage_defold_project "$root" "$DEFOLD_PROJECT" "$scale" with-tests
    elif [[ ${2:-} == --boot-sprites ]]; then
        python3 "$root/tools/defold/sync-assets.py" --boot-sprites
    else
        python3 "$root/tools/defold/sync-assets.py" --quiet
    fi
}
